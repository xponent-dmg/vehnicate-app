-- Removes what 1_coupons.sql added, INCLUDING ALL COUPONS people bought.
-- Ellars already spent are not given back. The stores in partner_stores stay,
-- and so does the google_sheet_url column.
begin;
drop function if exists public.store_save_sheet(text, text);
drop function if exists public.store_use_coupon(text, text, text);
drop function if exists public.store_coupons(text);
drop function if exists public.bazaar_store_by_key(text);
drop function if exists public.buy_bazaar_coupon(uuid, uuid, numeric);
drop function if exists public.bazaar_stores();
drop function if exists public.bazaar_random_code(int);
drop table if exists public.bazaar_coupons;
drop table if exists public.bazaar_store_settings;
commit;
notify pgrst, 'reload schema';
