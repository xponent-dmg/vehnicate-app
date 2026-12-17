-- Bazaar coupons. Run the whole file once in the Supabase SQL editor.
--
-- * partner_stores: gets one new column, google_sheet_url. Service Geni is
--   added if it isn't there. Other rows aren't touched.
-- * bazaar_coupons (new): every store's coupons, each with its store_id.
-- * bazaar_store_settings (new, private): each store's discounts and the
--   password its sheet uses. Kept apart because the app can read partner_stores.
--
-- Before saving, it buys and uses a pretend coupon, checks the numbers, and
-- undoes that. If anything is off you get a red error and NOTHING is saved.
--
-- The result shows Service Geni's access key. It is shown ONCE: copy it.

drop table if exists pg_temp.bazaar_result;
create temp table bazaar_result (item text, value text);

begin;
set local lock_timeout = '5s';

alter table public.partner_stores add column if not exists google_sheet_url text;

create table public.bazaar_store_settings (
  store_id uuid primary key references public.partner_stores (id),
  slug text not null unique,              -- matches the logo inside the app
  key_hash text not null unique,          -- the key itself is never stored
  website text check (website like 'https://%'),
  max_ellars numeric not null check (max_ellars > 1),  -- for the full discount
  inspection_pct numeric not null check (inspection_pct between 0 and 100),
  service_pct numeric not null check (service_pct between 0 and 100),
  valid_days int not null check (valid_days > 0)
);

create table public.bazaar_coupons (
  id uuid primary key,                    -- made by the app, so a retry can't charge twice
  code text not null unique,
  store_id uuid not null references public.bazaar_store_settings,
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
create index bazaar_coupons_store on public.bazaar_coupons (store_id, created_at);

-- Nobody can write to these directly. Users can only read their own coupons.
alter table public.bazaar_store_settings enable row level security;
alter table public.bazaar_coupons enable row level security;
revoke all on public.bazaar_store_settings, public.bazaar_coupons from public, anon, authenticated;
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

-- App: the stores in the Bazaar. Closed ones are included so that coupons
-- already bought there still show.
create function public.bazaar_stores() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', s.id, 'slug', b.slug, 'name', s.name, 'description', s.description,
    'address', s.address, 'contact_number', s.contact_number,
    'store_image', s.store_image, 'website', b.website,
    'is_active', coalesce(s.is_active, false), 'max_ellars', b.max_ellars,
    'inspection_pct', b.inspection_pct, 'service_pct', b.service_pct,
    'valid_days', b.valid_days) order by s.name, s.id), '[]')
  from public.bazaar_store_settings b join public.partner_stores s on s.id = b.store_id
$$;

-- App: spend Ellars, get a coupon.
create function public.buy_bazaar_coupon(p_request_id uuid, p_store_id uuid, p_ellars numeric)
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

  -- The ledger can be read publicly, so the code must not go in it. A ledger
  -- row needs a receiver account, so it is only written when the store has
  -- one (firebaseuid = its slug); bazaar_coupons holds every purchase anyway.
  insert into public.ledger (sender_id, receiver_id, amount, type, comment)
  select uid, s.firebaseuid, p_ellars, 'bazaar_purchase', 'bazaar:' || p.slug
  from public.user_details s where s.firebaseuid = p.slug;
  return c;
end $$;

-- Finds the store an access key belongs to. Only used by the three below.
create function public.bazaar_store_by_key(p_key text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare found_id uuid;
begin
  select store_id into found_id from public.bazaar_store_settings
    where key_hash = encode(sha256(convert_to(upper(trim(coalesce(p_key, ''))), 'UTF8')), 'hex');
  if not found then
    perform pg_sleep(1);
    raise exception 'WRONG_KEY';
  end if;
  return found_id;
end $$;

-- Store sheet: all of that store's coupons, oldest first.
-- The buyer's name is the only personal detail it gives out.
create function public.store_coupons(p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare sid uuid := public.bazaar_store_by_key(p_key);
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
    where c.store_id = sid);
end $$;

-- Store sheet: mark a coupon used. True only the first time, and only if valid.
create function public.store_use_coupon(p_key text, p_code text, p_use_for text)
returns boolean
language plpgsql security definer set search_path = '' as $$
declare sid uuid := public.bazaar_store_by_key(p_key);
begin
  update public.bazaar_coupons set used_at = now(), used_for = p_use_for
    where store_id = sid and used_at is null and expires_at > now()
      and p_use_for is not null
      and code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  return found;
end $$;

-- Sheet script: save the new sheet's link in partner_stores.
create function public.store_save_sheet(p_key text, p_url text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare sid uuid := public.bazaar_store_by_key(p_key);
begin
  if p_url is null or p_url not like 'https://docs.google.com/spreadsheets/%' then
    raise exception 'BAD_URL';
  end if;
  update public.partner_stores set google_sheet_url = p_url where id = sid;
  return found;
end $$;

revoke execute on function public.bazaar_random_code(int),
  public.bazaar_store_by_key(text),
  public.bazaar_stores(),
  public.store_coupons(text),
  public.store_use_coupon(text, text, text),
  public.store_save_sheet(text, text),
  public.buy_bazaar_coupon(uuid, uuid, numeric) from public, anon, authenticated;
grant execute on function public.bazaar_stores(),
  public.buy_bazaar_coupon(uuid, uuid, numeric),
  public.store_coupons(text),
  public.store_use_coupon(text, text, text),
  public.store_save_sheet(text, text) to anon, authenticated;

-- Add Service Geni, then try everything with a pretend purchase.
do $$
declare
  k text := public.bazaar_random_code(12);
  sid uuid; n int; needs_place boolean;
  uid text; before numeric; after numeric;
  c public.bazaar_coupons; r uuid := gen_random_uuid(); row jsonb;
begin
  select count(*) into n from public.partner_stores where lower(trim(name)) = 'service geni';
  if n > 1 then raise exception 'There are % stores called Service Geni. Keep one.', n; end if;
  if n = 1 then
    select id into sid from public.partner_stores where lower(trim(name)) = 'service geni' and is_active;
    if sid is null then raise exception 'Service Geni is switched off in partner_stores. Set is_active to true first.'; end if;
    insert into bazaar_result values ('Service Geni', 'was already in partner_stores, left as it is');
  else
    -- If a location is required, start with the middle of Chennai.
    select exists (select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'partner_stores'
        and column_name in ('latitude', 'longitude')
        and is_nullable = 'NO' and column_default is null) into needs_place;
    sid := gen_random_uuid();
    if needs_place then
      insert into public.partner_stores (id, name, description, address, latitude, longitude, is_active)
      values (sid, 'Service Geni', 'Car care in Chennai', 'Chennai', 13.0827, 80.2707, true);
    else
      insert into public.partner_stores (id, name, description, address, is_active)
      values (sid, 'Service Geni', 'Car care in Chennai', 'Chennai', true);
    end if;
    insert into bazaar_result values ('Service Geni', 'added to partner_stores. Fill in its real address'
      || case when needs_place then ', location' else '' end || ' and phone there');
  end if;

  insert into public.bazaar_store_settings
    (store_id, slug, key_hash, website, max_ellars, inspection_pct, service_pct, valid_days)
  values (sid, 'partner_service_geni', encode(sha256(convert_to(k, 'UTF8')), 'hex'),
          'https://inspection.servicegeni.in', 14, 10, 5, 30);

  select firebaseuid, liquid_ellar into uid, before from public.user_details
    where firebaseuid is not null order by firebaseuid limit 1;
  if uid is null then raise exception 'There are no users to test with. Sign in to the app once first.'; end if;

  begin
    update public.user_details set liquid_ellar = 20 where firebaseuid = uid;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', uid)::text, true);
    c := public.buy_bazaar_coupon(r, sid, 3.5);
    c := public.buy_bazaar_coupon(r, sid, 3.5);  -- retry: no second charge
    select liquid_ellar into after from public.user_details where firebaseuid = uid;
    if after is distinct from 16.5 then
      raise exception 'TEST FAILED: the wallet went from 20 to %, expected 16.5', after;
    end if;
    if c.inspection_pct <> 2.5 or c.service_pct <> 1.25 then
      raise exception 'TEST FAILED: wrong discount % / %', c.inspection_pct, c.service_pct;
    end if;
    row := public.store_coupons(k) -> 0;
    if row ->> 'code' is distinct from c.code or row ->> 'status' is distinct from 'valid' then
      raise exception 'TEST FAILED: the sheet would show %', row;
    end if;
    if not public.store_use_coupon(k, c.code, 'service') then
      raise exception 'TEST FAILED: the coupon could not be used';
    end if;
    if public.store_use_coupon(k, c.code, 'service') then
      raise exception 'TEST FAILED: it could be used twice';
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
