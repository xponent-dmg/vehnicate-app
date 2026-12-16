-- Removes everything 1_coupons.sql added, INCLUDING ALL COUPONS people bought.
-- Ellars already spent are not given back.
begin;
drop function if exists public.partner_coupon(text, text, text);
drop function if exists public.partner_coupons(text);
drop function if exists public.bazaar_partner_by_key(text);
drop function if exists public.buy_bazaar_coupon(uuid, text, numeric);
drop function if exists public.bazaar_random_code(int);
drop table if exists public.bazaar_coupons;
drop table if exists public.bazaar_partners;
commit;
notify pgrst, 'reload schema';
