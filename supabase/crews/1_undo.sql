-- Removes everything 1_crews.sql added: crews, members and trip scores.
-- Trips and readings are not touched.
begin;
drop function if exists public.crew_week(date), public.invite_to_crew(text), public.cancel_crew_invite(text),
  public.answer_crew_invite(uuid, boolean), public.crew_score_trips(uuid, date), public.my_crew(), public.answer_crew_request(text, boolean), public.cancel_crew_request(), public.crew_week_board(uuid, date), public.new_invite_code(),
  public.rename_crew(text), public.remove_from_crew(text), public.crew_owned(), public.leave_crew(),
  public.join_crew(text), public.create_crew(text), public.crew_score_trips(uuid), public.score_trip(text),
  public.crew_uid(), public.crew_random_code();
drop table if exists public.crew_invites, public.crew_requests, public.crew_members, public.crews, public.trip_scores;
commit;
select 'crews removed' as result;
