/**
 * Google Sheets for the Bazaar companies, one per company.
 *
 * Paste this into a new project at script.google.com, fill in the settings
 * and run "setup". Keep the project itself private: it holds the access keys.
 * Share only the sheets it makes.
 *
 * The database stays in charge. The sheets show its coupons, and picking a
 * service in the "Used for" column marks that coupon used in the database.
 */

const SUPABASE_URL = 'https://YOUR-PROJECT.supabase.co';
const PUBLIC_KEY = 'YOUR PUBLIC (ANON) KEY'; // never the service_role key

const COMPANIES = [
  { id: 'partner_service_geni', name: 'Service Geni', accessKey: 'KEY SHOWN BY 1_coupons.sql' },
];

const HEADERS = ['Coupon', 'Customer', 'Inspection discount', 'Service discount',
  'Used for', 'Status', 'Used on', 'Bought on', 'Valid till', 'Ellars spent'];
const USED_FOR_COLUMN = 5;
const SERVICES = { 'Vehicle inspection': 'inspection', 'General service': 'service' };
const STATUS = { valid: 'Valid', used: 'Used', expired: 'Expired' };

/** Run once, and again after adding a company. Safe to repeat. */
function setup() {
  const store = PropertiesService.getScriptProperties();
  COMPANIES.forEach(fetchCoupons_); // stops here if a key is wrong
  ScriptApp.getProjectTriggers().forEach((t) => ScriptApp.deleteTrigger(t));
  COMPANIES.forEach((company) => {
    let sheetId = store.getProperty(company.id);
    if (!sheetId) {
      sheetId = SpreadsheetApp.create(company.name + ' coupons (Vehnway)').getId();
      store.setProperty(company.id, sheetId);
    }
    const file = SpreadsheetApp.openById(sheetId);
    prepare_(file);
    ScriptApp.newTrigger('onSheetEdit').forSpreadsheet(file).onEdit().create();
    console.log(company.name + ': ' + file.getUrl());
  });
  ScriptApp.newTrigger('updateAll').timeBased().everyMinutes(5).create();
  updateAll();
}

/** Every 5 minutes. One company's problem doesn't stop the others. */
function updateAll() {
  const failed = [];
  COMPANIES.forEach((company) => {
    try {
      withLock_(() => update_(company));
    } catch (e) {
      failed.push(company.name + ': ' + e.message);
    }
  });
  if (failed.length) throw new Error(failed.join('; '));
}

/** Staff picked a service for a coupon. */
function onSheetEdit(e) {
  const range = e.range;
  const row = range.getRow();
  if (range.getColumn() !== USED_FOR_COLUMN || row < 2) return;
  const file = e.source;
  const store = PropertiesService.getScriptProperties();
  const company = COMPANIES.find((c) => store.getProperty(c.id) === file.getId());
  if (!company || range.getSheet().getSheetId() !== file.getSheets()[0].getSheetId()) return;

  withLock_(() => {
    const service = SERVICES[e.value];
    const oneCell = range.getNumRows() === 1 && range.getNumColumns() === 1;
    const code = String(range.getSheet().getRange(row, 1).getValue());
    // Clearing or pasting several cells does nothing: the update puts them back.
    try {
      if (oneCell && service && code) {
        call_('partner_coupon', { p_key: company.accessKey, p_code: code, p_use_for: service });
      }
      update_(company); // Status turns to "Used"
    } catch (error) {
      range.clearContent(); // so it doesn't look used when it may not be
      throw error;
    }
  });
}

function update_(company) {
  const sheet = SpreadsheetApp.openById(
    PropertiesService.getScriptProperties().getProperty(company.id)).getSheets()[0];
  const rows = fetchCoupons_(company).map(toRow_);
  if (!rows.length) return;
  const missing = rows.length + 1 - sheet.getMaxRows();
  if (missing > 0) sheet.insertRowsAfter(sheet.getMaxRows(), missing + 200);
  sheet.getRange(2, 1, rows.length, HEADERS.length).setValues(rows);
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
  const below = sheet.getMaxRows() - 1;
  sheet.setName('Coupons').setFrozenRows(1);
  sheet.getRange(1, 1, 1, HEADERS.length).setValues([HEADERS])
    .setFontWeight('bold').setFontColor('#ffffff').setBackground('#5b36d9');
  sheet.getRange(2, 3, below, 2).setNumberFormat('0.##%');
  sheet.getRange(2, 7, below, 3).setNumberFormat('d mmm yyyy, h:mm am/pm');
  const usedFor = sheet.getRange(2, USED_FOR_COLUMN, below, 1);
  usedFor.setBackground('#f3e8ff').setDataValidation(SpreadsheetApp.newDataValidation()
    .requireValueInList(Object.keys(SERVICES), true).setAllowInvalid(false).build());
  sheet.setColumnWidths(1, HEADERS.length, 150);

  // Staff can only change the "Used for" column.
  sheet.getProtections(SpreadsheetApp.ProtectionType.SHEET).forEach((p) => p.remove());
  const protection = sheet.protect().setDescription('Filled in by Vehnway');
  protection.addEditor(Session.getEffectiveUser());
  protection.removeEditors(protection.getEditors());
  if (protection.canDomainEdit()) protection.setDomainEdit(false);
  protection.setUnprotectedRanges([sheet.getRange('E2:E')]);
}

function fetchCoupons_(company) {
  return call_('partner_coupons', { p_key: company.accessKey });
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
