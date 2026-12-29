-- Lets the ledger show Ellars paid to a STORE, so stores never need a row in
-- user_details. Run the whole file once, after 1_coupons.sql.
--
-- * ledger: gets a new column store_id (empty for every existing row).
--   receiver_id may now be empty, but each row must have exactly ONE receiver:
--   a user (receiver_id) or a store (store_id). Existing rows already do.
-- * Coupon purchases now write "buyer -> store" with store_id.
-- * If a store was given a pretend user account earlier (the test project has
--   one for Service Geni), its coupon rows move to store_id and that account
--   is removed. Wallets of real users are not touched.
--
-- Before saving, it buys a pretend coupon, checks the ledger row, and undoes
-- that. If anything is off you get a red error and NOTHING is saved.
-- Safe to run twice.

drop table if exists pg_temp.ledger_result;
create temp table ledger_result (item text, value text);

begin;
set local lock_timeout = '5s';

do $$ begin
  if to_regprocedure('public.buy_bazaar_coupon(uuid,uuid,numeric)') is null then
    raise exception 'Run 1_coupons.sql first.';
  end if;
end $$;

alter table public.ledger add column if not exists store_id uuid references public.partner_stores (id);
alter table public.ledger alter column receiver_id drop not null;

-- Coupon rows that were paid to a store's pretend user account.
with moved as (
  update public.ledger l set store_id = b.store_id, receiver_id = null
  from public.bazaar_store_settings b
  where l.receiver_id = b.slug and l.type = 'bazaar_purchase'
  returning 1)
insert into ledger_result select 'Old coupon rows moved to store_id', count(*)::text from moved;

alter table public.ledger drop constraint if exists ledger_one_receiver;
alter table public.ledger add constraint ledger_one_receiver
  check (num_nonnulls(receiver_id, store_id) = 1);

create or replace function public.buy_bazaar_coupon(p_request_id uuid, p_store_id uuid, p_ellars numeric)
returns public.bazaar_coupons
language plpgsql security definer set search_path = '' as $$
declare
  uid text := auth.jwt() ->> 'sub';
  balance numeric;
  p public.bazaar_store_settings;
  c public.bazaar_coupons;
begin
  if uid is null then raise exception 'NOT_AUTHENTICATED'; end if;

  -- Locks this wallet, so two purchases at once can't overspend it.
  select liquid_ellar into balance from public.user_details
    where firebaseuid = uid for update;
  if not found then raise exception 'BUYER_NOT_FOUND'; end if;

  select * into c from public.bazaar_coupons where id = p_request_id and user_id = uid;
  if found then return c; end if;

  select b.* into p from public.bazaar_store_settings b
    join public.partner_stores s on s.id = b.store_id
    where b.store_id = p_store_id and s.is_active;
  if not found then raise exception 'STORE_NOT_FOUND'; end if;

  if p_ellars is null or p_ellars not between 1 and p.max_ellars
     or p_ellars * 2 <> trunc(p_ellars * 2) then
    raise exception 'BAD_AMOUNT';
  end if;
  if coalesce(balance, 0) < p_ellars then raise exception 'INSUFFICIENT_ELLARS'; end if;

  update public.user_details set liquid_ellar = liquid_ellar - p_ellars
    where firebaseuid = uid;

  insert into public.bazaar_coupons
    (id, code, store_id, user_id, ellars, inspection_pct, service_pct, expires_at)
  values (p_request_id, public.bazaar_random_code(8), p.store_id, uid, p_ellars,
          round(p.inspection_pct * p_ellars / p.max_ellars, 2),
          round(p.service_pct * p_ellars / p.max_ellars, 2),
          now() + make_interval(days => p.valid_days))
  returning * into c;

  -- The ledger can be read publicly, so the code must not go in it.
  -- The receiver is the store (store_id), not a user.
  insert into public.ledger (sender_id, receiver_id, store_id, amount, type, comment)
  values (uid, null, p.store_id, p_ellars, 'bazaar_purchase', 'bazaar:' || p.slug);
  return c;
end $$;

-- Remove the pretend store accounts, unless something else still uses them.
do $$
declare a record;
begin
  for a in select u.firebaseuid from public.user_details u
           join public.bazaar_store_settings b on b.slug = u.firebaseuid loop
    begin
      delete from public.user_details where firebaseuid = a.firebaseuid;
      insert into ledger_result values ('Pretend user account ' || a.firebaseuid, 'removed');
    exception when foreign_key_violation then
      insert into ledger_result values ('Pretend user account ' || a.firebaseuid,
        'KEPT: still used in ' || coalesce(substring(sqlerrm from 'constraint "[^"]+" on table "([^"]+)"'), 'another table'));
    end;
  end loop;
end $$;

-- Pretend purchase: the ledger row must name the store and no user.
do $$
declare
  uid text; sid uuid; before numeric; c public.bazaar_coupons; l public.ledger;
begin
  select store_id into sid from public.bazaar_store_settings order by slug limit 1;
  select firebaseuid, liquid_ellar into uid, before from public.user_details
    where firebaseuid is not null order by firebaseuid limit 1;
  if uid is null or sid is null then raise exception 'Nothing to test with.'; end if;
  begin
    update public.user_details set liquid_ellar = 20 where firebaseuid = uid;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', uid)::text, true);
    c := public.buy_bazaar_coupon(gen_random_uuid(), sid, 3.5);
    select * into l from public.ledger where sender_id = uid order by ledger_id desc limit 1;
    if l.store_id is distinct from sid or l.receiver_id is not null or l.amount <> 3.5 then
      raise exception 'TEST FAILED: the ledger row was %', row_to_json(l);
    end if;
    raise exception 'UNDO_PRETEND_PURCHASE';
  exception when others then
    if sqlerrm <> 'UNDO_PRETEND_PURCHASE' then raise; end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  if (select liquid_ellar from public.user_details where firebaseuid = uid) is distinct from before then
    raise exception 'TEST FAILED: the pretend purchase was not undone';
  end if;
  insert into ledger_result values ('Ledger', 'stores can receive Ellars, all checks passed');
end $$;

commit;
notify pgrst, 'reload schema';
select * from ledger_result;
