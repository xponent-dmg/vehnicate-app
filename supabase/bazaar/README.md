# Bazaar coupons

| Where | What it holds |
| --- | --- |
| `partner_stores` | Store name, address, phone, photo, open or closed, `google_sheet_url` |
| `bazaar_coupons` | Every store's coupons, each with its `store_id` |
| `bazaar_store_settings` | Private: each store's discounts and its sheet's password |
| Google Sheet, one per store | A copy of that store's coupons, where staff check codes and mark them used |

Coupons are made by the database when someone spends Ellars in the app. They work straight away and last 30 days. Sheets refresh every 5 minutes, or at once when staff check a code.

Do all of this on the test project first.

## Set up

1. Run `1_coupons.sql` in the Supabase SQL editor. Copy the access key it shows.
2. At script.google.com, make a new project and paste in `store-sheets.gs`.
3. At the top, fill in the Supabase project URL, the **public** (anon) key and the access key. Never use the service_role key.
4. Choose `setup` next to Run, press Run, and allow the access it asks for. It makes the sheet and saves its link in `partner_stores`.
5. Share the sheet with the store's staff by email, as Editors. Don't use "anyone with the link", and don't share the script project.

`0_protect_ellars.sql` is separate. It stops people changing their own Ellars, and should be run before coupons go live on the real project.

## For staff

1. Type the customer's code next to "Check a code". Within a few seconds it says if the coupon is valid, with a link to its row.
2. Pick the service under "Used for" in that row.
3. Wait for Status to turn to "Used" before giving the discount. This can't be undone from the sheet.

## Later

Another store: add it to `partner_stores`, then run this with its own discounts and key. Add it to `STORES` in the script with the same key, and run `setup` again. The app shows it without an update.

```sql
insert into public.bazaar_store_settings
  (store_id, slug, key_hash, website, max_ellars, inspection_pct, service_pct, valid_days)
values ('ID FROM partner_stores', 'short_name',
  encode(sha256(convert_to('LONGRANDOMKEY', 'UTF8')), 'hex'),  -- capital letters and digits only
  null, 14, 10, 5, 30);
```

To close a store, set `is_active` to false in `partner_stores`. People can still use coupons they already have.
`1_undo.sql` removes the coupons and settings, including coupons people have bought.
