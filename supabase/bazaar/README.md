# Bazaar coupons

The app buys coupons from the database. Each company gets its own Google Sheet, filled in from the database every 5 minutes by a private script. Staff pick a service in the "Used for" column, and the coupon is used.

Do all of this on the test project first.

## Set up

0. Run `0_protect_ellars.sql` in the Supabase SQL editor. It stops people changing their own Ellars.
1. Run `1_coupons.sql` in the Supabase SQL editor. Copy the access key it shows.
2. At script.google.com, make a new project and paste in `company-sheets.gs`.
3. At the top, fill in the Supabase project URL, the **public** (anon) key and the access key. Never use the service_role key.
4. Choose `setup` next to Run, press Run, and allow the access it asks for. The log shows each sheet's link.
5. Share the sheet with the company's staff by email, as Editors. Don't use "anyone with the link", and don't share the script project.

## For staff

Find the customer's code in the sheet and check that Status is "Valid". Pick the service under "Used for", and wait for Status to turn to "Used" before giving the discount. This can't be undone from the sheet.
If a coupon was bought in the last few minutes and isn't there yet, wait for the next update.

## Later

Another company: add a row to `bazaar_partners` with its own key, add it to `COMPANIES` in the script and to `bazaar_partners.dart` in the app, then run `setup` again.

New access key (the old one stops working; put the new one in the script too):

```sql
update public.bazaar_partners
set key_hash = encode(sha256(convert_to('NEWLONGKEY', 'UTF8')), 'hex')   -- capital letters and digits only
where id = 'partner_service_geni';
```

The full discounts, the Ellars needed and the 30 days are columns in `bazaar_partners`.
If the first three change, change `bazaar_partners.dart` in the app too.
`1_undo.sql` removes everything, including coupons people have bought.
