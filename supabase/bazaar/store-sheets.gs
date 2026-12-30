/**
 * Google Sheets for the Bazaar stores, one per store.
 *
 * Paste this into a new project at script.google.com, fill in the settings
 * and run "setup". Keep the project itself private: it holds the access keys.
 * Share only the sheets it makes.
 *
 * The database stays in charge. The sheets show its coupons, refreshed every 5
 * minutes. Typing a code in "Check a code" refreshes at once and says where the
 * coupon is. Picking a service under "Used for" marks it used in the database.
 */

const SUPABASE_URL = 'https://YOUR-PROJECT.supabase.co';
const PUBLIC_KEY = 'YOUR PUBLIC (ANON) KEY'; // never the service_role key

const STORES = [
  { id: 'partner_service_geni', name: 'Service Geni', accessKey: 'KEY SHOWN BY 1_coupons.sql' },
];

const HEADERS = ['Coupon', 'Customer', 'Inspection discount', 'Service discount',
  'Used for', 'Status', 'Used on', 'Bought on', 'Valid till', 'Ellars spent'];
const HEADER_ROW = 3;
const FIRST_ROW = HEADER_ROW + 1;
const USED_FOR_COLUMN = 5;
const CHECK_BOX = 'B1';
const CHECK_ANSWER = 'C1';
const SERVICES = { 'Vehicle inspection': 'inspection', 'General service': 'service' };
const STATUS = { valid: 'Valid', used: 'Used', expired: 'Expired' };

/** Run once, and again after adding a store. Safe to repeat. */
function setup() {
  const saved = PropertiesService.getScriptProperties();
  STORES.forEach(fetchCoupons_); // stops here if a key is wrong
  ScriptApp.getProjectTriggers().forEach((t) => ScriptApp.deleteTrigger(t));
  STORES.forEach((store) => {
    let sheetId = saved.getProperty(store.id);
    if (!sheetId) {
      sheetId = SpreadsheetApp.create(store.name + ' coupons (Vehnway)').getId();
      saved.setProperty(store.id, sheetId);
    }
    const file = SpreadsheetApp.openById(sheetId);
    prepare_(file);
    ScriptApp.newTrigger('onSheetEdit').forSpreadsheet(file).onEdit().create();
    call_('store_save_sheet', { p_key: store.accessKey, p_url: file.getUrl() });
    console.log(store.name + ': ' + file.getUrl());
  });
  ScriptApp.newTrigger('updateAll').timeBased().everyMinutes(5).create();
  updateAll();
}

/** Every 5 minutes. One store's problem doesn't stop the others. */
function updateAll() {
  const failed = [];
  STORES.forEach((store) => {
    try {
      withLock_(() => update_(store));
    } catch (e) {
      failed.push(store.name + ': ' + e.message);
    }
  });
  if (failed.length) throw new Error(failed.join('; '));
}

/** Staff typed a code to check, or picked a service for a coupon. */
function onSheetEdit(e) {
  const range = e.range;
  const file = e.source;
  const sheet = range.getSheet();
  const saved = PropertiesService.getScriptProperties();
  const store = STORES.find((s) => saved.getProperty(s.id) === file.getId());
  if (!store || sheet.getSheetId() !== file.getSheets()[0].getSheetId()) return;

  const oneCell = range.getNumRows() === 1 && range.getNumColumns() === 1;
  if (oneCell && range.getA1Notation() === CHECK_BOX) return check_(store, sheet, e.value);
  if (range.getColumn() !== USED_FOR_COLUMN || range.getRow() < FIRST_ROW) return;

  withLock_(() => {
    const service = SERVICES[e.value];
    const code = String(sheet.getRange(range.getRow(), 1).getValue());
    // Clearing or pasting several cells does nothing: the update puts them back.
    try {
      if (oneCell && service && code) {
        call_('store_use_coupon', { p_key: store.accessKey, p_code: code, p_use_for: service });
      }
      update_(store); // Status turns to "Used"
    } catch (error) {
      range.clearContent(); // so it doesn't look used when it may not be
      throw error;
    }
  });
}

function check_(store, sheet, typed) {
  const answer = sheet.getRange(CHECK_ANSWER);
  const code = String(typed || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (!code) return answer.setValue('');
  answer.setValue('Checking...');
  try {
    withLock_(() => {
      const coupons = update_(store);
      const i = coupons.findIndex((c) => c.code === code);
      if (i < 0) return answer.setValue('No coupon with this code');
      const row = FIRST_ROW + i;
      // Only our own words go in this formula, never the customer's name.
      answer.setFormula('=HYPERLINK("#gid=' + sheet.getSheetId() + '&range=E' + row + '","'
        + STATUS[coupons[i].status] + '. Click to go to row ' + row + '")');
    });
  } catch (error) {
    answer.setValue("Couldn't check. Type it again.");
    throw error;
  }
}

function update_(store) {
  const sheet = SpreadsheetApp.openById(
    PropertiesService.getScriptProperties().getProperty(store.id)).getSheets()[0];
  const coupons = fetchCoupons_(store);
  const rows = coupons.map(toRow_);
  if (!rows.length) return coupons;
  const missing = rows.length + HEADER_ROW - sheet.getMaxRows();
  if (missing > 0) sheet.insertRowsAfter(sheet.getMaxRows(), missing + 200);
  sheet.getRange(FIRST_ROW, 1, rows.length, HEADERS.length).setValues(rows);
  return coupons;
}

/** Oldest first, so a coupon never moves to another row. */
function toRow_(c) {
  const service = Object.keys(SERVICES).find((label) => SERVICES[label] === c.used_for);
  return [
    c.code.slice(0, 4) + '-' + c.code.slice(4),
    // People choose their own names. The quote stops one like "=IMPORTXML(...)"
    // from running as a formula.
    "'" + c.name,
    c.inspection_pct / 100,
    c.service_pct / 100,
    service || '',
    STATUS[c.status],
    c.used_at ? new Date(c.used_at) : '',
    new Date(c.created_at),
    new Date(c.expires_at),
    c.ellars,
  ];
}

function prepare_(file) {
  file.setSpreadsheetTimeZone('Asia/Kolkata');
  const sheet = file.getSheets()[0];
  const below = sheet.getMaxRows() - HEADER_ROW;
  sheet.setName('Coupons').setFrozenRows(HEADER_ROW);
  sheet.getRange('A1').setValue('Check a code').setFontWeight('bold');
  // Plain text, so a code like 2345-6789 isn't turned into a number or date.
  sheet.getRange(CHECK_BOX).setNumberFormat('@').setBackground('#f3e8ff');
  sheet.getRange(HEADER_ROW, 1, 1, HEADERS.length).setValues([HEADERS])
    .setFontWeight('bold').setFontColor('#ffffff').setBackground('#5b36d9');
  sheet.getRange(FIRST_ROW, 3, below, 2).setNumberFormat('0.##%');
  sheet.getRange(FIRST_ROW, 7, below, 3).setNumberFormat('d mmm yyyy, h:mm am/pm');
  const usedFor = sheet.getRange(FIRST_ROW, USED_FOR_COLUMN, below, 1);
  usedFor.setBackground('#f3e8ff').setDataValidation(SpreadsheetApp.newDataValidation()
    .requireValueInList(Object.keys(SERVICES), true).setAllowInvalid(false).build());
  sheet.setColumnWidths(1, HEADERS.length, 150);

  // Staff can only change the check box and the "Used for" column.
  sheet.getProtections(SpreadsheetApp.ProtectionType.SHEET).forEach((p) => p.remove());
  const protection = sheet.protect().setDescription('Filled in by Vehnway');
  protection.addEditor(Session.getEffectiveUser());
  protection.removeEditors(protection.getEditors());
  if (protection.canDomainEdit()) protection.setDomainEdit(false);
  protection.setUnprotectedRanges([sheet.getRange(CHECK_BOX), sheet.getRange('E' + FIRST_ROW + ':E')]);
}

function fetchCoupons_(store) {
  return call_('store_coupons', { p_key: store.accessKey });
}

function call_(name, body) {
  const response = UrlFetchApp.fetch(SUPABASE_URL + '/rest/v1/rpc/' + name, {
    method: 'post',
    contentType: 'application/json',
    headers: { apikey: PUBLIC_KEY },
    payload: JSON.stringify(body),
    muteHttpExceptions: true,
  });
  const text = response.getContentText();
  if (response.getResponseCode() !== 200) {
    throw new Error(text.includes('WRONG_KEY') ? 'The access key is wrong' : text.slice(0, 200));
  }
  return JSON.parse(text);
}

function withLock_(work) {
  const lock = LockService.getScriptLock();
  lock.waitLock(25000);
  try {
    work();
    SpreadsheetApp.flush();
  } finally {
    lock.releaseLock();
  }
}
