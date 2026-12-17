-- Gives Service Geni an account in user_details, so every coupon purchase
-- also writes a line in the ledger (buyer -> partner_service_geni).
-- Adds one row only. Changes nothing else. Safe to run twice.
-- The store's own wallet stays at 0: the ledger line is a record, not a payment.

insert into public.user_details (firebaseuid, name, liquid_ellar, frozen_ellar, distance)
values ('partner_service_geni', 'Service Geni', 0, 0, 0)
on conflict (firebaseuid) do nothing;

select firebaseuid, name, liquid_ellar, frozen_ellar, distance
from public.user_details where firebaseuid = 'partner_service_geni';
