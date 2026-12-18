-- Stops people changing their own Ellars, score or distance.
-- Run the whole file in the Supabase SQL editor, on the TEST project first.
--
-- People can edit their own profile row, and these numbers are in it. This
-- refuses a change to them when it comes straight from an app or website.
-- Names, photos and so on can still be edited, and database functions that
-- run as their owner can still give and take Ellars.
--
-- It changes no data. It tries itself out first and undoes that. If anything
-- is off, or an existing function would stop working, you get a red error and
-- NOTHING is saved. To remove it later, run 0_undo.sql.

drop table if exists pg_temp.protect_result;
create temp table protect_result (item text, value text);

begin;
set local lock_timeout = '5s';

-- Functions that change these numbers with the caller's own rights would break.
do $$
declare names text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into names
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and not p.prosecdef
    and p.prokind in ('f', 'p')
    and p.prosrc ~* 'user_details' and p.prosrc ~* '(liquid_ellar|frozen_ellar|rpsscore|distance)'
    and p.prosrc ~* '\m(update|insert)\M'
    -- Checked, and fine: it adds a trip's distance to the totals when the
    -- server saves it. The apps only ever save 0 there, which it skips. Only
    -- this code is let through (comments, spacing and "public." aside), so a
    -- changed version stops here again.
    and not (p.proname = 'update_total_distances' and
      regexp_replace(regexp_replace(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), '\s', '', 'g'), 'public\.', '', 'g') =
      'DECLAREdistance_deltaNUMERIC;BEGINdistance_delta:=COALESCE(NEW.distance,0)-COALESCE(OLD.distance,0);'
      'IFdistance_delta=0THENRETURNNEW;ENDIF;'
      'UPDATEuser_detailsSETdistance=COALESCE(distance,0)+distance_deltaWHEREuser_id=NEW.user_id;'
      'UPDATEvehiclesSETdistance=COALESCE(distance,0)+distance_deltaWHEREvehicle_id=NEW.vehicle_id;'
      'RETURNNEW;END;')
    and (p.prorettype = 'trigger'::regtype
         or has_function_privilege('anon', p.oid, 'execute')
         or has_function_privilege('authenticated', p.oid, 'execute'));
  if names is not null then
    raise exception 'These functions may need changing first. Send this to Claude: %', names;
  end if;
end $$;

-- A new profile must start with the normal starting values, so those are
-- written into the check below.
do $$
declare
  c text; start_value text; on_insert text := ''; on_update text := '';
begin
  foreach c in array array['liquid_ellar', 'frozen_ellar', 'rpsscore', 'distance'] loop
    select pg_get_expr(d.adbin, d.adrelid) into start_value
    from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
    where a.attrelid = 'public.user_details'::regclass and a.attname = c and not a.attisdropped;
    if not found then raise exception 'user_details has no column %', c; end if;
    on_insert := on_insert || format(' or (new.%1$I is distinct from (%2$s) and coalesce(new.%1$I, 0) <> 0)', c, coalesce(start_value, 'null'));
    on_update := on_update || format(' or new.%1$I is distinct from old.%1$I', c);
  end loop;

  execute format($f$
    create function public.protect_ellars() returns trigger
    language plpgsql set search_path = '' as $body$
    begin
      -- Inside a function that runs as its owner, current_user is the owner.
      if current_user not in ('anon', 'authenticated') then return new; end if;
      if tg_op = 'INSERT' then
        if false%s then raise exception 'ELLARS_PROTECTED'; end if;
      elsif false%s then
        raise exception 'ELLARS_PROTECTED';
      end if;
      return new;
    end $body$ $f$, on_insert, on_update);
end $$;

-- "aa" makes it run before other triggers, so it only sees what the caller sent.
create trigger aa_protect_ellars before insert or update on public.user_details
  for each row execute function public.protect_ellars();

-- Try it as a real person would, then undo.
do $$
declare
  uid text; c text; r text; before numeric; after numeric; was text := 'not possible before either';
begin
  select firebaseuid, liquid_ellar into uid, before from public.user_details order by firebaseuid limit 1;
  if uid is null then raise exception 'There are no profiles to test with'; end if;

  foreach r in array array['anon', 'authenticated'] loop
    foreach c in array array['liquid_ellar', 'frozen_ellar', 'rpsscore', 'distance'] loop
      begin
        perform set_config('request.jwt.claims', jsonb_build_object('sub', uid)::text, true);
        execute format('set local role %I', r);
        execute format('update public.user_details set %1$I = coalesce(%1$I, 0) + 1 where firebaseuid = $1', c) using uid;
        raise exception 'NOT_STOPPED';
      exception when others then
        if sqlerrm = 'ELLARS_PROTECTED' then was := 'YES, people could do this until now';
        elsif sqlerrm = 'NOT_STOPPED' then
          -- Fine only if their own row couldn't be touched at all.
          null;
        elsif sqlstate <> '42501' then raise;
        end if;
      end;
    end loop;

    -- Editing the profile must still give the same result as without the check.
    begin
      perform set_config('request.jwt.claims', jsonb_build_object('sub', uid)::text, true);
      execute format('set local role %I', r);
      update public.user_details set name = name where firebaseuid = uid;
      raise exception 'UNDO';
    exception when others then
      if sqlerrm = 'ELLARS_PROTECTED' then raise exception 'TEST FAILED: names can no longer be edited'; end if;
      if sqlerrm <> 'UNDO' and sqlstate <> '42501' then raise; end if;
    end;
  end loop;

  -- The database itself can still move Ellars.
  begin
    update public.user_details set liquid_ellar = coalesce(liquid_ellar, 0) + 1 where firebaseuid = uid;
    raise exception 'UNDO';
  exception when others then
    if sqlerrm <> 'UNDO' then raise; end if;
  end;

  select liquid_ellar into after from public.user_details where firebaseuid = uid;
  if after is distinct from before then raise exception 'TEST FAILED: a balance changed'; end if;

  insert into protect_result values
    ('Ellar balances', 'protected, all checks passed'),
    ('Could people edit their own Ellars before?', was);
end $$;

insert into protect_result
select 'Trip distance totals are added by', coalesce(string_agg(format('%s on %s', t.tgname, t.tgrelid::regclass), ', '), 'nothing, no trigger uses update_total_distances')
from pg_trigger t join pg_proc p on p.oid = t.tgfoid
where p.pronamespace = 'public'::regnamespace and p.proname = 'update_total_distances';

-- Other ways in, for Claude to look at. This only lists them.
insert into protect_result
select 'Can write to ledger', format('%s for %s: %s', policyname, cmd, coalesce(with_check, qual))
from pg_policies where schemaname = 'public' and tablename = 'ledger' and cmd <> 'SELECT';
insert into protect_result
select 'Function people can call that mentions Ellars', p.oid::regprocedure::text
from pg_proc p
where p.pronamespace = 'public'::regnamespace and p.prosrc ~* '(liquid|frozen)_ellar'
  and p.prorettype <> 'trigger'::regtype and p.prosrc ~* '\m(update|insert)\M'
  and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'));

commit;
select * from protect_result;
