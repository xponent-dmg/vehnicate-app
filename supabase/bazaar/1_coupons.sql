-- Bazaar coupons. Run the whole file once in the Supabase SQL editor.
--
-- Adds two new tables and five functions. Existing tables aren't altered, and
-- no existing data changes. Before saving, it buys and uses a pretend coupon,
-- checks the numbers, and undoes that purchase. If anything is off you get a
-- red error and NOTHING is saved.
--
-- The result shows Service Geni's access key. It is shown ONCE: copy it.

drop table if exists pg_temp.bazaar_result;
create temp table bazaar_result (item text, value text);

begin;
set local lock_timeout = '5s';

create table public.bazaar_partners (
  id text primary key,
  name text not null,
  key_hash text not null,                 -- the key itself is never stored
  max_ellars numeric not null,            -- spend this for the full discount
  inspection_pct numeric not null,        -- full discount on an inspection
  service_pct numeric not null,           -- full discount on a general service
  valid_days int not null,
  active boolean not null default true
);

create table public.bazaar_coupons (
  id uuid primary key,                    -- made by the app, so a retry can't charge twice
  code text not null unique,
  partner_id text not null references public.bazaar_partners,
  user_id text not null,
  ellars numeric not null,
  inspection_pct numeric not null,
  service_pct numeric not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  used_at timestamptz,
  used_for text check (used_for in ('inspection', 'service'))
);
create index bazaar_coupons_user on public.bazaar_coupons (user_id, created_at desc);

-- Nobody can write to these directly. Users can only read their own coupons.
alter table public.bazaar_partners enable row level security;
alter table public.bazaar_coupons enable row level security;
revoke all on public.bazaar_partners, public.bazaar_coupons from public, anon, authenticated;
grant select on public.bazaar_coupons to anon, authenticated;
create policy bazaar_own_coupons on public.bazaar_coupons for select
  using (user_id = (select auth.jwt() ->> 'sub'));

-- Random letters and digits, without the look-alikes I, O, 0 and 1.
create function public.bazaar_random_code(n int) returns text
language sql volatile set search_path = '' as $$
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
           1 + get_byte(sha256(uuid_send(gen_random_uuid())), 0) % 32, 1), '')
  from generate_series(1, n)
$$;

-- App: spend Ellars, get a coupon.
create function public.buy_bazaar_coupon(p_request_id uuid, p_partner_id text, p_ellars numeric)
returns public.bazaar_coupons
language plpgsql security definer set search_path = '' as $$
declare
  uid text := auth.jwt() ->> 'sub';
  balance numeric;
  p public.bazaar_partners;
  c public.bazaar_coupons;
begin
  if uid is null then raise exception 'NOT_AUTHENTICATED'; end if;

  -- Locks this wallet, so two purchases at once can't overspend it.
  select liquid_ellar into balance from public.user_details
    where firebaseuid = uid for update;
  if not found then raise exception 'BUYER_NOT_FOUND'; end if;

  select * into c from public.bazaar_coupons where id = p_request_id and user_id = uid;
  if found then return c; end if;

  select * into p from public.bazaar_partners where id = p_partner_id and active;
  if not found then raise exception 'PARTNER_NOT_FOUND'; end if;

  if p_ellars is null or p_ellars not between 1 and p.max_ellars
     or p_ellars * 2 <> trunc(p_ellars * 2) then
    raise exception 'BAD_AMOUNT';
  end if;
  if coalesce(balance, 0) < p_ellars then raise exception 'INSUFFICIENT_ELLARS'; end if;

  update public.user_details set liquid_ellar = liquid_ellar - p_ellars
    where firebaseuid = uid;

  insert into public.bazaar_coupons
    (id, code, partner_id, user_id, ellars, inspection_pct, service_pct, expires_at)
  values (p_request_id, public.bazaar_random_code(8), p.id, uid, p_ellars,
          round(p.inspection_pct * p_ellars / p.max_ellars, 2),
          round(p.service_pct * p_ellars / p.max_ellars, 2),
          now() + make_interval(days => p.valid_days))
  returning * into c;

  -- The ledger can be read publicly, so the code must not go in it.
  insert into public.ledger (sender_id, receiver_id, amount, type, comment)
  values (uid, (select firebaseuid from public.user_details where firebaseuid = p.id),
          p_ellars, 'bazaar_purchase', 'bazaar:' || p.id);
  return c;
end $$;

-- Finds the company an access key belongs to. Only used by the two below.
create function public.bazaar_partner_by_key(p_key text) returns public.bazaar_partners
language plpgsql security definer set search_path = '' as $$
declare p public.bazaar_partners;
begin
  select * into p from public.bazaar_partners
    where key_hash = encode(sha256(convert_to(upper(trim(coalesce(p_key, ''))), 'UTF8')), 'hex');
  if not found then
    perform pg_sleep(1);
    raise exception 'WRONG_KEY';
  end if;
  return p;
end $$;

-- Company sheet: all of that company's coupons, oldest first.
-- The buyer's name is the only personal detail it gives out.
create function public.partner_coupons(p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p public.bazaar_partners := public.bazaar_partner_by_key(p_key);
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'code', c.code, 'name', left(coalesce(u.name, ''), 80), 'ellars', c.ellars,
      'inspection_pct', c.inspection_pct, 'service_pct', c.service_pct,
      'status', case when c.used_at is not null then 'used'
                     when c.expires_at <= now() then 'expired' else 'valid' end,
      'created_at', c.created_at, 'expires_at', c.expires_at,
      'used_at', c.used_at, 'used_for', c.used_for) order by c.created_at, c.id), '[]')
    from public.bazaar_coupons c
    left join public.user_details u on u.firebaseuid = c.user_id
    where c.partner_id = p.id);
end $$;

-- Company sheet: look a coupon up, and mark it used when p_use_for is given.
create function public.partner_coupon(p_key text, p_code text, p_use_for text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  p public.bazaar_partners := public.bazaar_partner_by_key(p_key);
  c public.bazaar_coupons;
  just_used boolean := false;
begin
  select * into c from public.bazaar_coupons
    where partner_id = p.id
      and code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'))
    for update;
  if not found then return jsonb_build_object('status', 'not_found'); end if;

  if p_use_for is not null and c.used_at is null and c.expires_at > now() then
    update public.bazaar_coupons set used_at = now(), used_for = p_use_for
      where id = c.id returning * into c;
    just_used := true;
  end if;

  return jsonb_build_object(
    'status', case when just_used then 'just_used' when c.used_at is not null then 'used'
                   when c.expires_at <= now() then 'expired' else 'valid' end,
    'code', c.code, 'inspection_pct', c.inspection_pct, 'service_pct', c.service_pct,
    'created_at', c.created_at, 'expires_at', c.expires_at,
    'used_at', c.used_at, 'used_for', c.used_for);
end $$;

revoke execute on function public.bazaar_random_code(int),
  public.bazaar_partner_by_key(text),
  public.partner_coupons(text),
  public.buy_bazaar_coupon(uuid, text, numeric),
  public.partner_coupon(text, text, text) from public, anon, authenticated;
grant execute on function public.buy_bazaar_coupon(uuid, text, numeric),
  public.partner_coupons(text),
  public.partner_coupon(text, text, text) to anon, authenticated;

-- Add Service Geni, then try everything with a pretend purchase.
do $$
declare
  k text := public.bazaar_random_code(12);
  uid text; before numeric; after numeric;
  c public.bazaar_coupons; r uuid := gen_random_uuid(); s text;
begin
  insert into public.bazaar_partners
    (id, name, key_hash, max_ellars, inspection_pct, service_pct, valid_days)
  values ('partner_service_geni', 'Service Geni',
          encode(sha256(convert_to(k, 'UTF8')), 'hex'), 14, 10, 5, 30);

  select firebaseuid, liquid_ellar into uid, before from public.user_details
    where liquid_ellar >= 7 order by firebaseuid limit 1;
  if uid is null then raise exception 'Nobody has 7 Ellars to test with'; end if;

  begin
    perform set_config('request.jwt.claims', jsonb_build_object('sub', uid)::text, true);
    c := public.buy_bazaar_coupon(r, 'partner_service_geni', 3.5);
    c := public.buy_bazaar_coupon(r, 'partner_service_geni', 3.5);  -- retry: no second charge
    select liquid_ellar into after from public.user_details where firebaseuid = uid;
    if after is distinct from before - 3.5 then
      raise exception 'TEST FAILED: the wallet went from % to %, expected %', before, after, before - 3.5;
    end if;
    if c.inspection_pct <> 2.5 or c.service_pct <> 1.25 then
      raise exception 'TEST FAILED: wrong discount % / %', c.inspection_pct, c.service_pct;
    end if;
    s := public.partner_coupon(k, c.code) ->> 'status';
    if s is distinct from 'valid' then raise exception 'TEST FAILED: new coupon is %', s; end if;
    s := public.partner_coupon(k, c.code, 'service') ->> 'status';
    if s is distinct from 'just_used' then raise exception 'TEST FAILED: using it gave %', s; end if;
    s := public.partner_coupon(k, c.code, 'service') ->> 'status';
    if s is distinct from 'used' then raise exception 'TEST FAILED: it could be used twice (%)', s; end if;
    if jsonb_array_length(public.partner_coupons(k)) <> 1
       or public.partner_coupons(k) -> 0 ->> 'code' <> c.code
       or public.partner_coupons(k) -> 0 ->> 'status' <> 'used' then
      raise exception 'TEST FAILED: the sheet would show %', public.partner_coupons(k);
    end if;
    raise exception 'UNDO_PRETEND_PURCHASE';
  exception when others then
    if sqlerrm <> 'UNDO_PRETEND_PURCHASE' then raise; end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  select liquid_ellar into after from public.user_details where firebaseuid = uid;
  if after is distinct from before or exists (select 1 from public.bazaar_coupons) then
    raise exception 'TEST FAILED: the pretend purchase was not undone';
  end if;
  insert into bazaar_result values
    ('Coupons', 'ready, all checks passed'),
    ('Service Geni access key (copy it now, shown once)', k);
end $$;

commit;
notify pgrst, 'reload schema';
select * from bazaar_result;
