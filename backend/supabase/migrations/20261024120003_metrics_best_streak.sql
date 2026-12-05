-- BEP1 M3 (RFC-0007 §C.3, P-02; accepted as D-049, Q-3 and Q-8): public.metrics_best_streak().
--
-- The run rule of public.metrics_current_streak() (M2, 20261021180001 §9) applied to the caller's whole
-- history. Over the days from the caller's first scheduled or trained day to yesterday, a *break day* is
--   (a) a scheduled training day of a live enrolment with no completed session (RPT-01), or
--   (b) a day that ends three consecutive untrained days outside every live enrolment's schedule span (M2).
-- A run is the set of trained days between two break days; its length is the number of distinct
-- `finished_local_date` values in it (rest days neither count nor break). `best_streak_days` is the longest
-- run, `best_ended_on` its last trained day (the latest run on a tie), `current_streak_days` the run after
-- the latest break, which equals metrics_current_streak().streak_days (asserted by pgTAP T-230/T-231).
-- No history: (0, null, 0, today). Computed on read (Q-3), never stored.
--
-- metrics_current_streak() is not changed; the two functions share their predicates by copy and the pgTAP
-- vectors run each case through both. `security invoker`, no `private.*` reference (S17), so P-005 is
-- unchanged and P-002 gains one executable function.
--
-- Rollback/forward fix: `drop function public.metrics_best_streak()` is safe; the client falls back to
-- RP4-D03's local figure (kept until BEP1c lands). Seed/fixture impact: none.

create or replace function public.metrics_best_streak()
returns table (best_streak_days integer, best_ended_on date, current_streak_days integer, as_of_date date)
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
  v_best integer;
  v_best_end date;
  v_current integer;
begin
  if v_user is null then
    raise exception using errcode = 'PT401', message = 'AUTH_REQUIRED';
  end if;

  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  v_timezone := coalesce(v_timezone, 'Asia/Riyadh');
  v_today := (now() at time zone v_timezone)::date;

  -- The floor of the walk, exactly as metrics_current_streak().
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
    return query select 0, null::date, 0, v_today;
    return;
  end if;

  with
  -- (a) RPT-01: a scheduled day of a live enrolment, before today, with no completed session.
  scheduled_miss as (
    select g.day::date as d
    from pg_catalog.generate_series(v_start::timestamp, (v_today - 1)::timestamp, interval '1 day') g(day)
    where exists (
        select 1
        from public.program_enrollments e
        join public.program_days pd on pd.program_release_id = e.program_release_id
        where e.user_id = v_user
          and (e.started_on + ((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1))) = g.day::date
          and g.day::date <= coalesce(
                ((coalesce(e.abandoned_at, e.completed_at)) at time zone v_timezone)::date,
                'infinity'::date))
      and not exists (
        select 1 from public.workout_sessions s
        where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = g.day::date)
  ),
  -- (b) M2: g, g-1 and g-2 all outside every live enrolment's schedule span and untrained.
  gap_break as (
    select g.day::date as d
    from pg_catalog.generate_series((v_start + 2)::timestamp, (v_today - 1)::timestamp, interval '1 day') g(day)
    where not exists (
      select 1
      from pg_catalog.generate_series(0, 2) k(n)
      where exists (
          select 1 from public.workout_sessions s
          where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = g.day::date - k.n)
        or exists (
          select 1
          from public.program_enrollments e
          where e.user_id = v_user
            and e.started_on <= g.day::date - k.n
            and g.day::date - k.n <= least(
                  coalesce(((coalesce(e.abandoned_at, e.completed_at)) at time zone v_timezone)::date, 'infinity'::date),
                  e.started_on + coalesce((
                    select max((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1))
                    from public.program_days pd where pd.program_release_id = e.program_release_id), 0))))
  ),
  breaks as (
    select d from scheduled_miss
    union
    select d from gap_break
  ),
  trained as (
    select distinct s.finished_local_date as d
    from public.workout_sessions s
    where s.user_id = v_user and s.status = 'completed' and s.finished_local_date <= v_today
  ),
  -- A break day is never a trained day (both kinds require no completed session), so ordering the two
  -- sets on one timeline and counting the breaks seen so far numbers the runs.
  timeline as (
    select d, true as is_break from breaks
    union all
    select d, false as is_break from trained
  ),
  numbered as (
    select d, is_break, count(*) filter (where is_break) over (order by d) as run_no
    from timeline
  ),
  runs as (
    select run_no, count(*)::int as days, max(d) as ended_on
    from numbered
    where not is_break
    group by run_no
  )
  select
    (select r.days from runs r order by r.days desc, r.ended_on desc limit 1),
    (select r.ended_on from runs r order by r.days desc, r.ended_on desc limit 1),
    (select r.days from runs r where r.run_no = (select count(*) from breaks))
  into v_best, v_best_end, v_current;

  return query select coalesce(v_best, 0), v_best_end, coalesce(v_current, 0), v_today;
end $$;

revoke all on function public.metrics_best_streak() from public, anon;
grant execute on function public.metrics_best_streak() to authenticated;
