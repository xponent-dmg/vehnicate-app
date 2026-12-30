-- Removes the first Bazaar's two functions, agreed with the other devs on
-- 2026-12-17. The coupon Bazaar (1_coupons.sql) replaces them.
--   purchase_bazaar_offer: trusted the price the app sent.
--   debug_refund_bazaar_offer: any signed-in person could call it and get
--   Ellars back, also for coupons bought in the new Bazaar.
--
-- No data is touched: wallets, the ledger and coupons stay as they are.
-- Their code is saved first in removed_functions (private), so 2_undo.sql
-- can put them back exactly. If anything is off you get a red error and
-- NOTHING is changed.

drop table if exists pg_temp.remove_result;
create temp table remove_result (item text, value text);

begin;
set local lock_timeout = '5s';

create table if not exists public.removed_functions (
  signature text primary key,
  definition text not null,
  removed_at timestamptz not null default now()
);
alter table public.removed_functions enable row level security;
revoke all on public.removed_functions from public, anon, authenticated;

insert into public.removed_functions (signature, definition)
select p.oid::regprocedure::text, pg_get_functiondef(p.oid)
from pg_proc p
where p.pronamespace = 'public'::regnamespace
  and p.proname in ('purchase_bazaar_offer', 'debug_refund_bazaar_offer')
on conflict (signature) do update
  set definition = excluded.definition, removed_at = now();

insert into remove_result
select 'removed', signature from public.removed_functions
where removed_at = now();

do $$
declare f regprocedure;
begin
  for f in select oid::regprocedure from pg_proc
           where pronamespace = 'public'::regnamespace
             and proname in ('purchase_bazaar_offer', 'debug_refund_bazaar_offer') loop
    -- No "cascade": if anything else is built on them, this stops with an error.
    execute format('drop function %s', f);
  end loop;

  if exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace
             and proname in ('purchase_bazaar_offer', 'debug_refund_bazaar_offer')) then
    raise exception 'NOTHING CHANGED: a function is still there';
  end if;
  if to_regprocedure('public.buy_bazaar_coupon(uuid, uuid, numeric)') is null then
    raise exception 'NOTHING CHANGED: the coupon Bazaar is missing. Run 1_coupons.sql first.';
  end if;
end $$;

insert into remove_result
select 'nothing to remove', 'the old functions were already gone'
where not exists (select 1 from remove_result);
insert into remove_result values ('coupon Bazaar', 'still there, all checks passed');
commit;
notify pgrst, 'reload schema';
select * from remove_result;
