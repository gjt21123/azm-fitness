-- S17: progress-metric read models (contracts/backend/metrics.v1.md).
--
-- Every object here is `security invoker` (views default to it once `security_invoker = true` is
-- set; `public.metrics_current_streak()` states it explicitly) and reachable only through the
-- `public` schema and its own grants, so P-005 stays unchanged: still exactly six `security
-- definer` functions in `public`. None of these objects references `private.*`: an invoker view or
-- function runs with the calling role's own privileges, and `authenticated` has no USAGE on
-- `private` (S04-D01), so any such reference would fail for every real caller. Local-date
-- conversion is inlined with the `at time zone` operator instead of calling
-- `private.current_local_date()` for the same reason.
--
-- Every metric is scoped to `auth.uid()` inside its own definition and is additionally covered by
-- the RLS policies already on `program_enrollments`, `workout_sessions`, `session_exercises` and
-- `set_logs` (S04-D06), because `security_invoker = true` makes a view's underlying reads subject
-- to the calling role's RLS exactly as if it queried the tables directly.

-- 1. Lifetime totals -----------------------------------------------------------------------------
-- sessions_completed / sessions_abandoned: a count of `workout_sessions` rows by terminal status.
-- active_duration_seconds: the sum of `active_duration_seconds` over `completed` sessions only.
--   `abandon_workout` (rpcs migration 9) never sets it — the schema's own status check constraint
--   requires it null for `abandoned` (and for `active`) and non-null only for `completed` — so an
--   abandoned session has no reported active time to add; summing over completed alone matches the
--   data exactly (S17-D01).
-- total_reps / total_volume_kg / sets_completed / sets_skipped: the same per-set formula
--   `private.session_totals()` uses for one session's `complete_workout` response (rpcs migration
--   9), aggregated across every set log the user has ever recorded, over sessions of any status —
--   a set already logged is real work regardless of whether its session later completed or was
--   abandoned. `total_volume_kg` is `sum(load_kg * reps)`, so a set missing either value
--   contributes nothing (a bodyweight set with no recorded load has zero recorded volume, not an
--   unknown one).
-- The view always returns exactly one row (independent scalar subqueries, not a `group by`), so a
-- user with no history yet reads zeros instead of an absent row.
create view public.metrics_totals
  with (security_invoker = true) as
with my_sessions as (
  select *
  from public.workout_sessions
  where user_id = (select auth.uid())
),
my_sets as (
  select sl.*
  from public.set_logs sl
  join my_sessions s on s.id = sl.session_id
)
select
  (select auth.uid()) as user_id,
  (select count(*) from my_sessions where status = 'completed')::bigint as sessions_completed,
  (select count(*) from my_sessions where status = 'abandoned')::bigint as sessions_abandoned,
  (select coalesce(sum(active_duration_seconds), 0)
     from my_sessions where status = 'completed')::bigint as active_duration_seconds,
  (select coalesce(sum(reps), 0) from my_sets where completion_state = 'completed')::bigint as total_reps,
  (select coalesce(sum(load_kg * reps), 0) from my_sets where completion_state = 'completed')::numeric as total_volume_kg,
  (select count(*) from my_sets where completion_state = 'completed')::bigint as sets_completed,
  (select count(*) from my_sets where completion_state = 'skipped')::bigint as sets_skipped;

revoke all on table public.metrics_totals from public, anon, authenticated;
grant select on table public.metrics_totals to authenticated;

-- 2. Weekly goal progress -------------------------------------------------------------------------
-- The current ISO week (Monday..Sunday, `date_trunc('week', ...)`) in the caller's own profile
-- timezone; `completed_days_this_week` counts distinct `finished_local_date` values, not sessions,
-- so two sessions completed on the same local day count once. Returns no row when the caller has
-- no `profiles` row yet (onboarding not started); `weekly_goal_target` is null until onboarding
-- sets `training_days_per_week`, and the client decides how to render a null target.
create view public.metrics_weekly_goal
  with (security_invoker = true) as
with me as (
  select user_id, timezone, training_days_per_week
  from public.profiles
  where user_id = (select auth.uid())
),
today as (
  select user_id, training_days_per_week, ((now() at time zone timezone)::date) as local_today
  from me
),
week as (
  select user_id, training_days_per_week, local_today,
    (date_trunc('week', local_today))::date as week_start
  from today
)
select
  week.user_id,
  week.training_days_per_week as weekly_goal_target,
  week.week_start,
  (week.week_start + 6) as week_end,
  (
    select count(distinct s.finished_local_date)
    from public.workout_sessions s
    where s.user_id = week.user_id
      and s.status = 'completed'
      and s.finished_local_date >= week.week_start
      and s.finished_local_date <= week.week_start + 6
  )::bigint as completed_days_this_week
from week;

revoke all on table public.metrics_weekly_goal from public, anon, authenticated;
grant select on table public.metrics_weekly_goal to authenticated;

-- 3. Per-program progress --------------------------------------------------------------------------
-- One row per enrollment the caller has ever had (any status). `program_total_days` is the pinned
-- release's day count; `completed_days` is the count of *distinct* `program_day_id`s with at least
-- one completed session on that enrollment, so replaying or repeating a day is not double-counted.
create view public.metrics_program_progress
  with (security_invoker = true) as
with mine as (
  select e.id as enrollment_id, e.user_id, e.program_release_id, e.status as enrollment_status,
         e.started_on, e.completed_at, e.abandoned_at
  from public.program_enrollments e
  where e.user_id = (select auth.uid())
)
select
  mine.enrollment_id,
  mine.program_release_id,
  mine.enrollment_status,
  mine.started_on,
  mine.completed_at,
  mine.abandoned_at,
  (select count(*) from public.program_days pd
     where pd.program_release_id = mine.program_release_id)::bigint as program_total_days,
  (select count(distinct ws.program_day_id) from public.workout_sessions ws
     where ws.enrollment_id = mine.enrollment_id and ws.status = 'completed')::bigint as completed_days
from mine;

revoke all on table public.metrics_program_progress from public, anon, authenticated;
grant select on table public.metrics_program_progress to authenticated;

-- 4. Current streak ---------------------------------------------------------------------------------
-- A calendar day (in the caller's own profile timezone) counts toward the streak when either:
--   (a) it is not a scheduled training day of any enrollment the caller has ever had, computed the
--       same way the frontend schedule does (`started_on + (week_number-1)*7 + (day_number-1)`,
--       lib/features/programs/application/program_controller.dart `ScheduleDay.date`) — a planned
--       rest day never breaks the streak (RPT-01); or
--   (b) it is a scheduled training day and at least one session completed with that
--       `finished_local_date`.
-- The streak is the run of such days counted backward from today. Today itself is skipped (not
-- counted, not breaking) while it is a scheduled day still pending; any earlier scheduled day with
-- no completed session ends the run. The walk stops at the caller's very first scheduled day or
-- first completed session, whichever is earlier — a day before either existed is not part of the
-- universe the streak is measured over. A caller with neither is 0. This is the mitigation the
-- threat model names for TM-27 (streak drift on a timezone change): `finished_local_date` is
-- stamped once at completion time (S04-D16) and never recomputed here.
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
  v_cursor date;
  v_streak integer := 0;
  v_is_training boolean;
  v_is_completed boolean;
  v_completed_today boolean := false;
begin
  if v_user is null then
    raise exception using errcode = 'PT401', message = 'AUTH_REQUIRED';
  end if;

  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  if v_timezone is null then
    return query select 0, null::date, false;
    return;
  end if;

  v_today := (now() at time zone v_timezone)::date;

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

  if v_start is null then
    return query select 0, v_today, false;
    return;
  end if;
  if v_start > v_today then
    v_start := v_today;
  end if;

  v_cursor := v_today;
  loop
    exit when v_cursor < v_start;

    v_is_training := exists (
      select 1
      from public.program_enrollments e
      join public.program_days pd on pd.program_release_id = e.program_release_id
      where e.user_id = v_user
        and (e.started_on + ((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1))) = v_cursor
    );
    v_is_completed := exists (
      select 1 from public.workout_sessions s
      where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = v_cursor
    );

    if v_cursor = v_today and v_is_completed then
      v_completed_today := true;
    end if;

    if v_is_training and not v_is_completed then
      if v_cursor = v_today then
        v_cursor := v_cursor - 1;
        continue;
      end if;
      exit;
    end if;

    v_streak := v_streak + 1;
    v_cursor := v_cursor - 1;
  end loop;

  return query select v_streak, v_today, v_completed_today;
end $$;

revoke all on function public.metrics_current_streak() from public, anon;
grant execute on function public.metrics_current_streak() to authenticated;

-- Body-measurement series and BMI need no read model: `body_measurements` is already a direct,
-- owner-scoped read (S04-D07) ordered `(user_id, measured_at desc)`, and BMI is
-- `weight_kg / height_m^2`, computed client-side from that series with no backend change (D-011,
-- docs/architecture/DATA_MODEL.md).
