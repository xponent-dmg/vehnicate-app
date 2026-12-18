-- Crews, phase 1. Run the whole file once in the Supabase SQL editor,
-- on the TEST project first.
--
-- * crews, crew_members (new, private): who is in which crew.
-- * crew_requests (new, private): people asking to join; the owner accepts
--   or declines.
-- * crew_invites (new, private): the owner invites someone by username; they
--   accept or decline. Nobody is added without saying yes.
-- * trip_scores (new, private): one safety score per finished trip, worked
--   out here from the trip's GPS with the same rules as the app. The app can
--   never send a score. Your friend's server may later overwrite score with a
--   better one (set source to 'server').
-- * Functions the app calls: create_crew, join_crew (sends a request),
--   cancel_crew_request, answer_crew_request, invite_to_crew,
--   cancel_crew_invite, answer_crew_invite, leave_crew, remove_from_crew,
--   rename_crew, new_invite_code, my_crew, crew_week (any week's board and
--   the crew's numbers).
--
-- Nothing that exists is changed. Before saving, it makes a pretend crew,
-- scores pretend trips, checks the board, and undoes all of that. If anything
-- is off you get a red error and NOTHING is saved.

drop table if exists pg_temp.crews_result;
create temp table crews_result (item text, value text);

begin;
set local lock_timeout = '5s';

create table public.crews (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 30),
  invite_code text not null unique,
  created_by text not null,
  created_at timestamptz not null default now()
);

create table public.crew_members (
  user_id text primary key references public.user_details (firebaseuid) on delete cascade,  -- one crew each
  crew_id uuid not null references public.crews (id) on delete cascade,
  role text not null check (role in ('owner', 'member')),
  joined_at timestamptz not null default now()
);
create index crew_members_crew on public.crew_members (crew_id);

create table public.crew_requests (
  user_id text primary key references public.user_details (firebaseuid) on delete cascade,  -- one request at a time
  crew_id uuid not null references public.crews (id) on delete cascade,
  requested_at timestamptz not null default now()
);
create index crew_requests_crew on public.crew_requests (crew_id);

create table public.crew_invites (
  user_id text not null references public.user_details (firebaseuid) on delete cascade,
  crew_id uuid not null references public.crews (id) on delete cascade,
  invited_by text not null,
  invited_at timestamptz not null default now(),
  primary key (user_id, crew_id)
);
create index crew_invites_crew on public.crew_invites (crew_id);

create table public.trip_scores (
  session_id varchar primary key references public.sessions (session_id) on delete cascade,
  user_id text not null,
  ended_at timestamptz not null,
  km numeric not null,
  score int check (score between 0 and 100),  -- null: too short or too little GPS; doesn't count
  harsh_brakes int,
  harsh_starts int,
  sharp_turns int,
  source text not null default 'db',
  scored_at timestamptz not null default now()
);
create index trip_scores_user_week on public.trip_scores (user_id, ended_at);

-- Closed to the app: it only uses the functions below.
alter table public.crews enable row level security;
alter table public.crew_members enable row level security;
alter table public.trip_scores enable row level security;
alter table public.crew_requests enable row level security;
alter table public.crew_invites enable row level security;
revoke all on public.crews, public.crew_members, public.trip_scores, public.crew_requests,
  public.crew_invites from public, anon, authenticated;

-- 6 letters and digits, without the look-alikes I, O, 0 and 1.
create function public.crew_random_code() returns text
language sql volatile set search_path = '' as $$
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '')
  from generate_series(1, 6)
$$;

create function public.crew_uid() returns text
language plpgsql stable set search_path = '' as $$
declare uid text := auth.jwt() ->> 'sub';
begin
  if uid is null then raise exception 'NOT_AUTHENTICATED'; end if;
  return uid;
end $$;

-- A trip's score, with the app's rules (trip_summary_builder.dart):
-- a harsh brake or start is a speed change of 3 m/s per second or more, a
-- sharp turn 4 m/s² sideways above 15 km/h, each measured over about two
-- seconds and counted once per 3 seconds. Each costs 8 points per 10 km
-- (at least 5 km). Under 1 km, or GPS for less than half the trip: no score.
create function public.score_trip(p_session text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  s record;
  ms bigint[]; lat float8[]; lon float8[]; spd float8[]; brg float8[];
  n int; i int; j int := 1; dt float8; f float8; t float8;
  last_b bigint; last_a bigint; last_t bigint;
  brakes int := 0; starts int := 0; turns int := 0;
  km float8; metres float8 := 0; d float8; seconds float8; result int;
begin
  select session_id, user_id, start_time, end_time, coalesce(distance, 0) as distance
    into s from public.sessions where session_id = p_session and end_time is not null;
  if not found or s.user_id is null then return; end if;

  select array_agg(timestamp_ms order by timestamp_ms), array_agg(latitude order by timestamp_ms),
         array_agg(longitude order by timestamp_ms), array_agg(greatest(speed, 0) order by timestamp_ms),
         array_agg(bearing order by timestamp_ms)
    into ms, lat, lon, spd, brg
  from public.gps_data
  where session_id = p_session and speed is not null
    and latitude is not null and longitude is not null and (latitude <> 0 or longitude <> 0);
  n := coalesce(array_length(ms, 1), 0);
  seconds := extract(epoch from s.end_time - s.start_time);

  if n >= 30 and seconds > 0 and (ms[n] - ms[1]) / 1000.0 >= seconds * 0.5 then
    for i in 1..n loop
      if j < i then j := i; end if;
      while j <= n and ms[j] - ms[i] < 1800 loop j := j + 1; end loop;
      exit when j > n;
      continue when ms[j] - ms[i] > 3500;           -- a gap in the recording
      continue when spd[i] > 70 or spd[j] > 70;     -- about 250 km/h: a bad reading
      dt := (ms[j] - ms[i]) / 1000.0;
      if (spd[i] - spd[j]) / dt >= 3 then
        if last_b is null or ms[i] - last_b > 3000 then brakes := brakes + 1; end if;
        last_b := ms[i];
      end if;
      if (spd[j] - spd[i]) / dt >= 3 then
        if last_a is null or ms[i] - last_a > 3000 then starts := starts + 1; end if;
        last_a := ms[i];
      end if;
      if brg[i] is not null and brg[j] is not null and least(spd[i], spd[j]) >= 15 / 3.6 then
        t := abs(brg[j] - brg[i])::numeric % 360;
        if t > 180 then t := 360 - t; end if;
        f := (spd[i] + spd[j]) / 2 * t * pi() / 180 / dt;
        if f >= 4 then
          if last_t is null or ms[i] - last_t > 3000 then turns := turns + 1; end if;
          last_t := ms[i];
        end if;
      end if;
    end loop;
    if s.distance > 0 then
      km := s.distance;
    else
      for i in 2..n loop
        d := 111320 * sqrt(power(lat[i] - lat[i - 1], 2)
             + power((lon[i] - lon[i - 1]) * cos(radians(lat[i - 1])), 2));
        if d / greatest((ms[i] - ms[i - 1]) / 1000.0, 1) <= 70 then metres := metres + d; end if;
      end loop;
      km := metres / 1000;
    end if;
    if km >= 1 then
      result := greatest(0, least(100, round(100 - 8.0 * (brakes + starts + turns) * 10 / greatest(km, 5))));
    end if;
  else
    km := s.distance;
  end if;

  insert into public.trip_scores (session_id, user_id, ended_at, km, score, harsh_brakes, harsh_starts, sharp_turns)
  values (s.session_id, s.user_id, s.end_time at time zone 'UTC', round(coalesce(km, 0)::numeric, 2), result,
          case when result is null then null else brakes end,
          case when result is null then null else starts end,
          case when result is null then null else turns end)
  on conflict (session_id) do nothing;
end $$;

-- Scores a crew's finished trips in the week starting p_week (a Monday, India
-- time) that have no score yet, 40 at a time. Trips that ended in the last 10
-- minutes wait: their readings may still be uploading.
create function public.crew_score_trips(p_crew uuid, p_week date) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare sid text;
begin
  for sid in
    select se.session_id from public.sessions se
    join public.crew_members m on m.user_id = se.user_id and m.crew_id = p_crew
    where se.end_time is not null
      and se.end_time < (now() at time zone 'UTC') - interval '10 minutes'
      and se.end_time >= (p_week::timestamp at time zone 'Asia/Kolkata') at time zone 'UTC'
      and se.end_time < ((p_week + 7)::timestamp at time zone 'Asia/Kolkata') at time zone 'UTC'
      and not exists (select 1 from public.trip_scores ts where ts.session_id = se.session_id)
    order by se.end_time
    limit 40
  loop
    perform public.score_trip(sid);
  end loop;
end $$;

create function public.create_crew(p_name text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare uid text := public.crew_uid(); c public.crews;
begin
  if char_length(btrim(coalesce(p_name, ''))) not between 1 and 30 then raise exception 'BAD_NAME'; end if;
  if exists (select 1 from public.crew_members where user_id = uid) then raise exception 'ALREADY_IN_CREW'; end if;
  if not exists (select 1 from public.user_details where firebaseuid = uid) then raise exception 'NO_PROFILE'; end if;
  loop
    begin
      insert into public.crews (name, invite_code, created_by)
      values (btrim(p_name), public.crew_random_code(), uid) returning * into c;
      exit;
    exception when unique_violation then null;  -- code taken, try another
    end;
  end loop;
  insert into public.crew_members (user_id, crew_id, role) values (uid, c.id, 'owner');
  delete from public.crew_requests where user_id = uid;
  delete from public.crew_invites where user_id = uid;
  return jsonb_build_object('id', c.id, 'invite_code', c.invite_code);
end $$;

-- Asks to join. The owner sees the request and accepts or declines it. A new
-- request replaces an older one.
create function public.join_crew(p_code text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare uid text := public.crew_uid(); c public.crews;
begin
  if exists (select 1 from public.crew_members where user_id = uid) then raise exception 'ALREADY_IN_CREW'; end if;
  if not exists (select 1 from public.user_details where firebaseuid = uid) then raise exception 'NO_PROFILE'; end if;
  select * into c from public.crews where invite_code = upper(btrim(p_code));
  if not found then raise exception 'NO_SUCH_CODE'; end if;
  if (select count(*) from public.crew_members where crew_id = c.id) >= 8 then raise exception 'CREW_FULL'; end if;
  insert into public.crew_requests (user_id, crew_id) values (uid, c.id)
  on conflict (user_id) do update set crew_id = excluded.crew_id, requested_at = now();
  return jsonb_build_object('id', c.id, 'name', c.name);
end $$;

create function public.cancel_crew_request() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  delete from public.crew_requests where user_id = public.crew_uid();
end $$;

create function public.leave_crew() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare uid text := public.crew_uid(); m public.crew_members; heir text;
begin
  select * into m from public.crew_members where user_id = uid;
  if not found then return; end if;
  perform 1 from public.crews where id = m.crew_id for update;
  delete from public.crew_members where user_id = uid;
  if not exists (select 1 from public.crew_members where crew_id = m.crew_id) then
    delete from public.crews where id = m.crew_id;
  elsif m.role = 'owner' then
    select user_id into heir from public.crew_members where crew_id = m.crew_id
    order by joined_at, user_id limit 1;
    update public.crew_members set role = 'owner' where user_id = heir;
  end if;
end $$;

create function public.crew_owned() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare cid uuid;
begin
  select crew_id into cid from public.crew_members where user_id = public.crew_uid() and role = 'owner';
  if cid is null then raise exception 'NOT_OWNER'; end if;
  return cid;
end $$;

-- Owner only. Accepting checks the 8-person limit with the crew locked, so
-- two answers at once can't make 9.
create function public.answer_crew_request(p_user text, p_accept boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare cid uuid := public.crew_owned();
begin
  perform 1 from public.crews where id = cid for update;
  if not exists (select 1 from public.crew_requests where user_id = p_user and crew_id = cid) then
    raise exception 'NO_SUCH_REQUEST';
  end if;
  delete from public.crew_requests where user_id = p_user;
  if not p_accept then return; end if;
  if exists (select 1 from public.crew_members where user_id = p_user) then raise exception 'ALREADY_IN_CREW'; end if;
  if (select count(*) from public.crew_members where crew_id = cid) >= 8 then raise exception 'CREW_FULL'; end if;
  insert into public.crew_members (user_id, crew_id, role) values (p_user, cid, 'member');
  delete from public.crew_invites where user_id = p_user;
end $$;

-- Owner only: invites someone by their username. They see it on their Crews
-- page and accept or decline. The answer never says whether that person is
-- in another crew.
create function public.invite_to_crew(p_username text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare cid uuid := public.crew_owned(); who public.user_details;
begin
  select * into who from public.user_details
  where lower(btrim(username)) = lower(btrim(coalesce(p_username, ''))) limit 1;
  if not found then raise exception 'NO_SUCH_USER'; end if;
  if who.firebaseuid = public.crew_uid() then raise exception 'NO_SUCH_USER'; end if;
  if exists (select 1 from public.crew_members where user_id = who.firebaseuid and crew_id = cid) then
    raise exception 'ALREADY_MEMBER';
  end if;
  if (select count(*) from public.crew_members where crew_id = cid) >= 8 then raise exception 'CREW_FULL'; end if;
  insert into public.crew_invites (user_id, crew_id, invited_by)
  values (who.firebaseuid, cid, public.crew_uid())
  on conflict (user_id, crew_id) do update set invited_at = now(), invited_by = excluded.invited_by;
  return jsonb_build_object('username', who.username);
end $$;

create function public.cancel_crew_invite(p_user text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare cid uuid := public.crew_owned();
begin
  delete from public.crew_invites where crew_id = cid and user_id = p_user;
end $$;

-- The invited person answers. Saying yes puts them in the crew (if there's
-- room) and clears their other invites and any request.
create function public.answer_crew_invite(p_crew uuid, p_accept boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare uid text := public.crew_uid();
begin
  perform 1 from public.crews where id = p_crew for update;
  if not exists (select 1 from public.crew_invites where user_id = uid and crew_id = p_crew) then
    raise exception 'NO_SUCH_INVITE';
  end if;
  if not p_accept then
    delete from public.crew_invites where user_id = uid and crew_id = p_crew;
    return;
  end if;
  if exists (select 1 from public.crew_members where user_id = uid) then raise exception 'ALREADY_IN_CREW'; end if;
  if (select count(*) from public.crew_members where crew_id = p_crew) >= 8 then raise exception 'CREW_FULL'; end if;
  insert into public.crew_members (user_id, crew_id, role) values (uid, p_crew, 'member');
  delete from public.crew_invites where user_id = uid;
  delete from public.crew_requests where user_id = uid;
end $$;

create function public.remove_from_crew(p_user text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare cid uuid := public.crew_owned();
begin
  if p_user = public.crew_uid() then raise exception 'USE_LEAVE'; end if;
  delete from public.crew_members where crew_id = cid and user_id = p_user;
end $$;

create function public.rename_crew(p_name text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare cid uuid := public.crew_owned();
begin
  if char_length(btrim(coalesce(p_name, ''))) not between 1 and 30 then raise exception 'BAD_NAME'; end if;
  update public.crews set name = btrim(p_name) where id = cid;
end $$;

create function public.new_invite_code() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare cid uuid := public.crew_owned(); code text;
begin
  loop
    begin
      update public.crews set invite_code = public.crew_random_code() where id = cid
      returning invite_code into code;
      return code;
    exception when unique_violation then null;
    end;
  end loop;
end $$;

-- Average score of a crew's members for the week starting p_week (a Monday,
-- India time). Only trips with a score count; one is enough to be ranked.
create function public.crew_week_board(p_crew uuid, p_week date)
returns table (user_id text, trips int, score numeric, rank int)
language sql stable security definer set search_path = '' as $$
  with t as (
    select m.user_id, count(ts.score)::int as trips, round(avg(ts.score), 1) as score
    from public.crew_members m
    left join public.trip_scores ts on ts.user_id = m.user_id and ts.score is not null
      and ts.ended_at >= (p_week::timestamp at time zone 'Asia/Kolkata')
      and ts.ended_at < ((p_week + 7)::timestamp at time zone 'Asia/Kolkata')
    where m.crew_id = p_crew
    group by m.user_id
  )
  select t.user_id, t.trips, t.score,
         case when t.trips > 0 then (rank() over (partition by t.trips > 0 order by t.score desc))::int end
  from t
$$;

-- Your crew and this week's board, or null if you're in none. Only usernames,
-- pictures, scores and trip counts: never routes, places or times.
create function public.my_crew() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  uid text := public.crew_uid();
  me public.crew_members; c public.crews;
  week date := date_trunc('week', now() at time zone 'Asia/Kolkata')::date;
  crowned text;
begin
  select * into me from public.crew_members where user_id = uid;
  if not found then
    -- Not in a crew: a request that is waiting, and invites to answer.
    return jsonb_build_object(
      'pending', (select jsonb_build_object('crew_name', c2.name, 'requested_at', r.requested_at)
                  from public.crew_requests r join public.crews c2 on c2.id = r.crew_id
                  where r.user_id = uid),
      'invites', (select coalesce(jsonb_agg(jsonb_build_object(
                    'crew_id', i.crew_id,
                    'crew_name', c2.name,
                    'invited_by', coalesce(nullif(btrim(u.username), ''), 'Driver'),
                    'members', (select count(*) from public.crew_members m2 where m2.crew_id = i.crew_id)
                  ) order by i.invited_at desc), '[]'::jsonb)
                  from public.crew_invites i
                  join public.crews c2 on c2.id = i.crew_id
                  left join public.user_details u on u.firebaseuid = i.invited_by
                  where i.user_id = uid));
  end if;
  select * into c from public.crews where id = me.crew_id;
  perform public.crew_score_trips(c.id, week);
  perform public.crew_score_trips(c.id, week - 7);

  -- Last week's winner wears the crown this week. A tie goes to more trips.
  select b.user_id into crowned from public.crew_week_board(c.id, week - 7) b
  where b.trips > 0 order by b.score desc, b.trips desc limit 1;

  return jsonb_build_object(
    'id', c.id,
    'name', c.name,
    'invite_code', c.invite_code,
    'my_role', me.role,
    'week_start', week,
    'resets_at', ((week + 7)::timestamp at time zone 'Asia/Kolkata'),
    'created_week', date_trunc('week', c.created_at at time zone 'Asia/Kolkata')::date,
    'invites', case when me.role = 'owner' then (
      select coalesce(jsonb_agg(jsonb_build_object(
        'user_id', i.user_id,
        'username', coalesce(nullif(btrim(u.username), ''), 'Driver'),
        'avatar', u.profile_picture_url
      ) order by i.invited_at), '[]'::jsonb)
      from public.crew_invites i join public.user_details u on u.firebaseuid = i.user_id
      where i.crew_id = c.id) else '[]'::jsonb end,
    'requests', case when me.role = 'owner' then (
      select coalesce(jsonb_agg(jsonb_build_object(
        'user_id', r.user_id,
        'username', coalesce(nullif(btrim(u.username), ''), 'Driver'),
        'avatar', u.profile_picture_url
      ) order by r.requested_at), '[]'::jsonb)
      from public.crew_requests r join public.user_details u on u.firebaseuid = r.user_id
      where r.crew_id = c.id) else '[]'::jsonb end,
    'members', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'user_id', m.user_id,
        'username', coalesce(nullif(btrim(u.username), ''), 'Driver'),
        'avatar', u.profile_picture_url,
        'role', m.role,
        'is_me', m.user_id = uid,
        'joined_at', m.joined_at,
        'trips', b.trips,
        'score', b.score,
        'rank', b.rank,
        'crowned', coalesce(m.user_id = crowned, false)
      ) order by b.rank nulls last, b.trips desc, m.joined_at), '[]'::jsonb)
      from public.crew_members m
      join public.user_details u on u.firebaseuid = m.user_id
      join public.crew_week_board(c.id, week) b on b.user_id = m.user_id
      where m.crew_id = c.id
    )
  );
end $$;

-- Any week's board for your crew (p_week: any day of it), plus the crew's
-- numbers: that week's km and trips together, and everything since the crew
-- began. Same privacy as my_crew: no routes, places or times.
create function public.crew_week(p_week date) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  uid text := public.crew_uid();
  me public.crew_members; c public.crews;
  week date := date_trunc('week', p_week)::date;
  this_week date := date_trunc('week', now() at time zone 'Asia/Kolkata')::date;
  crowned text;
begin
  select * into me from public.crew_members where user_id = uid;
  if not found then raise exception 'NOT_IN_CREW'; end if;
  select * into c from public.crews where id = me.crew_id;
  if week > this_week then week := this_week; end if;
  perform public.crew_score_trips(c.id, week);
  perform public.crew_score_trips(c.id, week - 7);

  -- The week before's winner wore the crown that week. A tie goes to more trips.
  select b.user_id into crowned from public.crew_week_board(c.id, week - 7) b
  where b.trips > 0 order by b.score desc, b.trips desc limit 1;

  return jsonb_build_object(
    'week_start', week,
    'created_week', date_trunc('week', c.created_at at time zone 'Asia/Kolkata')::date,
    'this_week', this_week,
    'members', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'user_id', m.user_id,
        'username', coalesce(nullif(btrim(u.username), ''), 'Driver'),
        'avatar', u.profile_picture_url,
        'role', m.role,
        'is_me', m.user_id = uid,
        'trips', b.trips,
        'score', b.score,
        'rank', b.rank,
        'km', (select round(coalesce(sum(ts.km), 0), 1) from public.trip_scores ts
               where ts.user_id = m.user_id
                 and ts.ended_at >= (week::timestamp at time zone 'Asia/Kolkata')
                 and ts.ended_at < ((week + 7)::timestamp at time zone 'Asia/Kolkata')),
        'crowned', coalesce(m.user_id = crowned, false)
      ) order by b.rank nulls last, b.trips desc, m.joined_at), '[]'::jsonb)
      from public.crew_members m
      join public.user_details u on u.firebaseuid = m.user_id
      join public.crew_week_board(c.id, week) b on b.user_id = m.user_id
      where m.crew_id = c.id
    ),
    'totals', (
      select jsonb_build_object(
        'km', round(coalesce(sum(ts.km), 0), 1),
        'trips', count(*),
        'avg_score', round(avg(ts.score), 1))
      from public.trip_scores ts
      join public.crew_members m on m.user_id = ts.user_id and m.crew_id = c.id
      where ts.ended_at >= (week::timestamp at time zone 'Asia/Kolkata')
        and ts.ended_at < ((week + 7)::timestamp at time zone 'Asia/Kolkata')
    ),
    -- Every trip since each person joined, whether or not it was scored.
    'all_time', (
      select jsonb_build_object(
        'km', round(coalesce(sum(se.distance), 0)::numeric, 1),
        'trips', count(*))
      from public.sessions se
      join public.crew_members m on m.user_id = se.user_id and m.crew_id = c.id
      where se.end_time is not null
        and (se.end_time at time zone 'UTC') >= m.joined_at
    )
  );
end $$;

revoke execute on function public.crew_random_code(), public.crew_uid(), public.score_trip(text),
  public.crew_score_trips(uuid, date), public.crew_owned(), public.crew_week_board(uuid, date),
  public.invite_to_crew(text), public.cancel_crew_invite(text), public.answer_crew_invite(uuid, boolean),
  public.crew_week(date),
  public.create_crew(text), public.join_crew(text), public.cancel_crew_request(),
  public.answer_crew_request(text, boolean), public.leave_crew(), public.remove_from_crew(text),
  public.rename_crew(text), public.new_invite_code(), public.my_crew()
  from public, anon, authenticated;
grant execute on function public.create_crew(text), public.join_crew(text), public.cancel_crew_request(),
  public.answer_crew_request(text, boolean), public.leave_crew(),
  public.remove_from_crew(text), public.rename_crew(text), public.new_invite_code(), public.my_crew(),
  public.invite_to_crew(text), public.cancel_crew_invite(text), public.answer_crew_invite(uuid, boolean),
  public.crew_week(date)
  to anon, authenticated;

-- Self-test with pretend people and trips, undone at the end.
do $$
declare
  a text := 'crew_selftest_a'; b text := 'crew_selftest_b'; x text := 'crew_selftest_c';
  code text; board jsonb; i int; k int; base timestamp; week date; cid uuid;
  smooth float8[]; harsh float8[];
begin
  begin
    insert into public.user_details (firebaseuid, name, username) values
      (a, 'Test A', 'crew_selftest_a'), (b, 'Test B', 'crew_selftest_b'), (x, 'Test C', 'crew_selftest_c');

    -- A: two smooth 6 km trips. B: two trips with harsh braking. C: one trip.
    base := (now() at time zone 'UTC') - interval '3 hours';
    week := date_trunc('week', (base at time zone 'UTC') at time zone 'Asia/Kolkata')::date;
    for k in 1..5 loop
      insert into public.sessions (session_id, user_id, start_time, end_time, distance, status)
      values ('crew_selftest_' || k, case when k <= 2 then a when k <= 4 then b else x end,
              base + make_interval(mins => k * 20), base + make_interval(mins => k * 20, secs => 120), 6, 'completed');
      for i in 0..119 loop
        insert into public.gps_data (session_id, timestamp_ms, latitude, longitude, speed, bearing)
        values ('crew_selftest_' || k,
          (extract(epoch from base + make_interval(mins => k * 20)) * 1000)::bigint + i * 1000,
          13.0 + i * 0.0001, 80.2, 
          case when k in (3, 4) and i % 20 = 10 then 2 else 14 end,  -- B drops 12 m/s in a second, 6 times
          0);
      end loop;
    end loop;

    perform set_config('request.jwt.claims', json_build_object('sub', a)::text, true);
    code := public.create_crew('Self test crew') ->> 'invite_code';
    perform set_config('request.jwt.claims', json_build_object('sub', b)::text, true);
    perform public.join_crew(lower(code));
    if (public.my_crew() -> 'pending' ->> 'crew_name') is distinct from 'Self test crew' then
      raise exception 'TEST FAILED: a request should wait for the owner';
    end if;
    begin
      perform public.answer_crew_request(b, true);
      raise exception 'TEST FAILED: someone answered their own request';
    exception when others then
      if sqlerrm <> 'NOT_OWNER' then raise; end if;
    end;
    perform set_config('request.jwt.claims', json_build_object('sub', x)::text, true);
    perform public.join_crew(code);
    perform set_config('request.jwt.claims', json_build_object('sub', a)::text, true);
    if jsonb_array_length(public.my_crew() -> 'requests') <> 2 then
      raise exception 'TEST FAILED: the owner should see 2 requests';
    end if;
    perform public.answer_crew_request(b, true);
    perform public.answer_crew_request(x, false);
    if exists (select 1 from public.crew_members where user_id = x) then
      raise exception 'TEST FAILED: a declined request got in';
    end if;
    perform set_config('request.jwt.claims', json_build_object('sub', x)::text, true);
    perform public.join_crew(code);
    perform set_config('request.jwt.claims', json_build_object('sub', a)::text, true);
    perform public.answer_crew_request(x, true);
    perform set_config('request.jwt.claims', json_build_object('sub', x)::text, true);
    begin
      perform public.create_crew('Second');
      raise exception 'TEST FAILED: someone could be in two crews';
    exception when others then
      if sqlerrm <> 'ALREADY_IN_CREW' then raise; end if;
    end;

    perform set_config('request.jwt.claims', json_build_object('sub', a)::text, true);
    -- Score as if 10 minutes had passed.
    for k in 1..5 loop perform public.score_trip('crew_selftest_' || k); end loop;
    board := public.my_crew();
    if jsonb_array_length(board -> 'members') <> 3 or board ->> 'my_role' <> 'owner' then
      raise exception 'TEST FAILED: my_crew shows %', board;
    end if;
    cid := (board ->> 'id')::uuid;
    insert into pg_temp.crews_result
    select 'board: ' || u.username, coalesce(bd.score::text, '-') || ' from ' || bd.trips || ' trips, rank ' || coalesce(bd.rank::text, 'not yet')
    from public.crew_week_board(cid, week) bd join public.user_details u on u.firebaseuid = bd.user_id
    order by bd.rank nulls last;

    if (select score from public.crew_week_board(cid, week) where user_id = a) is distinct from 100 then
      raise exception 'TEST FAILED: the smooth driver should score 100';
    end if;
    if (select score from public.crew_week_board(cid, week) where user_id = b) >= 100 then
      raise exception 'TEST FAILED: harsh braking was not counted';
    end if;
    if (select rank from public.crew_week_board(cid, week) where user_id = a) <> 1 then
      raise exception 'TEST FAILED: the smooth driver should be first';
    end if;
    if (select rank from public.crew_week_board(cid, week) where user_id = x) is null then
      raise exception 'TEST FAILED: one trip should be enough to be ranked';
    end if;

    -- Any week's board and the crew's numbers.
    board := public.crew_week(week + 3);
    if (board ->> 'week_start')::date <> week or (board -> 'totals' ->> 'trips')::int <> 5
       or jsonb_array_length(board -> 'members') <> 3 then
      raise exception 'TEST FAILED: crew_week shows %', board;
    end if;

    -- Owner removes C, then invites C back by username; C says yes.
    perform public.remove_from_crew(x);
    begin
      perform public.invite_to_crew('nobody_has_this_name_xyz');
      raise exception 'TEST FAILED: invited a username that does not exist';
    exception when others then
      if sqlerrm <> 'NO_SUCH_USER' then raise; end if;
    end;
    perform public.invite_to_crew('  CREW_SELFTEST_C ');
    perform set_config('request.jwt.claims', json_build_object('sub', x)::text, true);
    if jsonb_array_length(public.my_crew() -> 'invites') <> 1 then
      raise exception 'TEST FAILED: the invite did not show up';
    end if;
    perform public.answer_crew_invite(cid, true);
    if not exists (select 1 from public.crew_members where user_id = x and crew_id = cid) then
      raise exception 'TEST FAILED: accepting an invite did not add them';
    end if;
    perform set_config('request.jwt.claims', json_build_object('sub', a)::text, true);

    -- Owner leaves: the next member takes over; last one out deletes the crew.
    perform public.leave_crew();
    if (select role from public.crew_members where user_id = b) <> 'owner' then
      raise exception 'TEST FAILED: owner was not handed on';
    end if;
    raise exception 'UNDO_SELF_TEST';
  exception when others then
    if sqlerrm <> 'UNDO_SELF_TEST' then raise; end if;
  end;
  if exists (select 1 from public.user_details where firebaseuid = a) then
    raise exception 'TEST FAILED: the pretend data was not undone';
  end if;
  insert into pg_temp.crews_result values ('self-test', 'passed, pretend crew and trips removed');
end $$;

insert into pg_temp.crews_result values ('crews', 'ready');
commit;

select * from pg_temp.crews_result;
