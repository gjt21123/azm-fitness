-- S17 coordinator correction, owner-confirmed 2026-09-07 (S17-D06 accepted, S17-D09 added).
--
-- Migrations 20260906090001..3 are already applied on development, so per AGENTS.md none is edited;
-- this is a forward redefinition of public.metrics_current_streak() alone.
--
-- Defect (carried, not fixed, by S17 and by the S17R review pass): the streak's "scheduled day"
-- universe was every `program_days` row of every enrollment the caller had **ever** held, with no
-- bound on that enrollment's status or its `abandoned_at`/`completed_at` instant. A programme the
-- caller left therefore kept scheduling training days for the rest of its span, and every one of
-- those phantom days that the caller's *current* programme did not also schedule was scored as a
-- missed day and broke the run.
--
-- Measured against the real launch catalogue before the fix: enrol in `Bodyweight foundations` on
-- D-20, abandon it two days later, enrol in `Dumbbell strength` and complete all nine of its
-- scheduled days on time — `metrics_current_streak()` answered 3, broken by a day the abandoned
-- programme had scheduled. Launch releases span at most 26 days (offsets 0..25), so the window is
-- bounded and self-heals, but it covers exactly the weeks after a programme switch.
--
-- S17-D09: a scheduled day is missable only while the caller was actually enrolled — up to and
-- including the local date on which the enrollment ended. A day the caller was enrolled for the
-- whole of and did not train still breaks the run (the accountability S17 intended); a day after
-- they left does not. The end instant is read in the same profile timezone the rest of the function
-- uses, so the boundary can move by at most one day under TM-27's documented residual, and only for
-- the single day on which the enrollment ended.
--
-- Nothing else changes: RPT-01 holds (an unscheduled day still neither counts nor breaks), today is
-- still excluded from the break check, `as_of_date` is still never null, and the returned shape is
-- unchanged. No grant, policy, RLS rule or RPC signature is touched, and P-005 still holds —
-- nothing here is `security definer`.

create or replace function public.metrics_current_streak()
returns table (streak_days integer, as_of_date date, completed_today boolean)
language plpgsql
security invoker
stable
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_timezone text;
  v_today date;
  v_start date;
  v_break date;
  v_streak integer;
  v_completed_today boolean;
begin
  if v_user is null then
    raise exception using errcode = 'PT401', message = 'AUTH_REQUIRED';
  end if;

  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  v_timezone := coalesce(v_timezone, 'Asia/Riyadh');
  v_today := (now() at time zone v_timezone)::date;

  v_completed_today := exists (
    select 1 from public.workout_sessions s
    where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = v_today);

  -- The floor of the walk: the earliest day the caller was ever scheduled to train or did train.
  -- Deliberately unbounded by enrollment lifetime — it is only a lower bound, and bounding it could
  -- discard a completed day that belongs in the run.
  select min(d) into v_start
  from (
    select (e.started_on + ((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1)))::date as d
    from public.program_enrollments e
    join public.program_days pd on pd.program_release_id = e.program_release_id
    where e.user_id = v_user
    union all
    select s.finished_local_date as d
    from public.workout_sessions s
    where s.user_id = v_user and s.status = 'completed'
  ) all_dates;

  if v_start is null or v_start > v_today then
    return query select 0, v_today, v_completed_today;
    return;
  end if;

  -- The most recent day before today that the caller was enrolled to train on and did not.
  select max(g.day::date) into v_break
  from pg_catalog.generate_series(v_start::timestamp, (v_today - 1)::timestamp, interval '1 day') g(day)
  where exists (
      select 1
      from public.program_enrollments e
      join public.program_days pd on pd.program_release_id = e.program_release_id
      where e.user_id = v_user
        and (e.started_on + ((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1))) = g.day::date
        -- S17-D09: only while the enrollment was live. `active` has no end instant; the status
        -- check constraint in 20260902190008_execution.sql guarantees exactly one of
        -- `abandoned_at`/`completed_at` is set for a terminal enrollment.
        and g.day::date <= coalesce(
              ((coalesce(e.abandoned_at, e.completed_at)) at time zone v_timezone)::date,
              'infinity'::date))
    and not exists (
      select 1 from public.workout_sessions s
      where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = g.day::date);

  select count(distinct s.finished_local_date)::int into v_streak
  from public.workout_sessions s
  where s.user_id = v_user
    and s.status = 'completed'
    and s.finished_local_date > coalesce(v_break, v_start - 1)
    and s.finished_local_date <= v_today;

  return query select coalesce(v_streak, 0), v_today, v_completed_today;
end $$;

revoke all on function public.metrics_current_streak() from public, anon;
grant execute on function public.metrics_current_streak() to authenticated;
