# Bazaar coupons

1. Run `1_coupons.sql` in the Supabase SQL editor. Copy the access key it shows.
2. Open `coupon-check.html`, fill in the project URL and the **public** key near the bottom, and upload it to the website.
3. Give Service Geni the page's link and the access key, separately.

All coupons are in the `bazaar_coupons` table, which can be exported to a spreadsheet from Supabase.

New access key (the old one stops working):

```sql
update public.bazaar_partners
set key_hash = encode(sha256(convert_to('NEWLONGKEY', 'UTF8')), 'hex')   -- capital letters and digits only
where id = 'partner_service_geni';
```

The full discounts, the Ellars needed and the 30 days are columns in `bazaar_partners`.
If the first three change, change `bazaar_partners.dart` in the app too.
`1_undo.sql` removes everything, including coupons people have bought.

Still open: users may be able to edit their own Ellar balance (see the to-do list). Fix that before launch.
