-- Crews, phase 1 extras. For a database that already ran 1_crews.sql: run
-- this whole file once in the Supabase SQL editor, on the TEST project first.
-- Your crew, its members and trip scores stay as they are.
--
-- Adds crew_week: the week's board plus what the crew drove together, for
-- the new Stats part of the crew page. Scoring now takes a week.
--
-- (A fresh database only needs the new 1_crews.sql, which has all of this.)
-- If anything is off you get a red error and NOTHING is saved.

begin;
set local lock_timeout = '5s';



-- The old scorer only did this week and last; the new one takes a week.
drop function if exists public.crew_score_trips(uuid);

-- Scores a crew's finished trips in the week starting p_week (a Monday, India
-- time) that have no score yet, 40 at a time. Trips that ended in the last 10
-- minutes wait: their readings may still be uploading.
create or replace function public.crew_score_trips(p_crew uuid, p_week date) returns void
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

create or replace function public.create_crew(p_name text) returns jsonb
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
  return jsonb_build_object('id', c.id, 'invite_code', c.invite_code);
end $$;

-- Owner only. Accepting checks the 8-person limit with the crew locked, so
-- two answers at once can't make 9.
create or replace function public.answer_crew_request(p_user text, p_accept boolean) returns void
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
end $$;

-- Your crew and this week's board, or null if you're in none. Only usernames,
-- pictures, scores and trip counts: never routes, places or times.
create or replace function public.my_crew() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  uid text := public.crew_uid();
  me public.crew_members; c public.crews;
  week date := date_trunc('week', now() at time zone 'Asia/Kolkata')::date;
  crowned text;
begin
  select * into me from public.crew_members where user_id = uid;
  if not found then
    -- Not in a crew: show a request that is waiting, if there is one.
    return (select jsonb_build_object('pending', jsonb_build_object('crew_name', c2.name, 'requested_at', r.requested_at))
            from public.crew_requests r join public.crews c2 on c2.id = r.crew_id where r.user_id = uid);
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
    'invite_code', case when me.role = 'owner' then c.invite_code end,  -- only the owner shares it
    'my_role', me.role,
    'week_start', week,
    'resets_at', ((week + 7)::timestamp at time zone 'Asia/Kolkata'),
    'created_week', date_trunc('week', c.created_at at time zone 'Asia/Kolkata')::date,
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
create or replace function public.crew_week(p_week date) returns jsonb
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
    -- Every trip the members have ever driven, scored or not.
    'all_time', (
      select jsonb_build_object(
        'km', round(coalesce(sum(coalesce(ts.km, se.distance::numeric, 0)), 0), 1),
        'trips', count(*))
      from public.sessions se
      join public.crew_members m on m.user_id = se.user_id and m.crew_id = c.id
      left join public.trip_scores ts on ts.session_id = se.session_id
      where se.end_time is not null
    )
  );
end $$;

revoke execute on function public.crew_score_trips(uuid, date),
  public.crew_week(date)
  from public, anon, authenticated;
grant execute on function public.crew_week(date)
  to anon, authenticated;

commit;
select 'crew extras ready' as result;
