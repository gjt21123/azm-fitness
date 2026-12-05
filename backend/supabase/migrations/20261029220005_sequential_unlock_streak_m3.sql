-- BEP2 M5 (RFC-0010 §D, §E, §H, §J; D-055, D-057 Q-3, Q-4, Q-6, Q-15): sequential unlock, streak rule M3, the weekly
-- goal and the totals.
--
-- Forward-only; no applied migration is edited.
--   1. public.start_workout(), redefined from the body current on development (pg_get_functiondef at 52/52, the
--      20261022210001 body): after PROGRAM_DAY_NOT_FOUND and before the entitlement check, the lock step of §E.2
--      answers the new PROGRAM_DAY_LOCKED (PT409, `program_day_id`, `next_program_day_id`; not retryable). The probe
--      is served by workout_sessions_enrollment_day_idx. Grants and the owner are kept by `create or replace`.
--   2. public.metrics_current_streak() and public.metrics_best_streak() under rule M3 (§D.1): consecutive counted days,
--      no schedule, no grace; names, signatures, columns and empty cases kept; `security invoker`, no private.*
--      reference (S17). Amends RFC-0003 §5 rule M2 and RFC-0007 §C.3 (rule only).
--   3. public.metrics_weekly_goal: partial days count; `weekly_goal_target` falls back to 4 (§H).
--   4. public.metrics_totals: `sessions_partial` appended; active time includes partial sessions (§C.6).
--
-- Rollback/forward fix: a corrective migration restores the M2 bodies (20261024120003, 20260906090004), the previous
-- views and the previous start_workout body; enrolments that became frontier-locked unlock again. Seed/fixture
-- impact: none.

-- 1. start_workout ---------------------------------------------------------------------------------------------------------
create or replace function public.start_workout(p_client_session_id uuid, p_enrollment_id uuid, p_program_day_id uuid, p_started_at timestamptz, p_substitutions jsonb default '[]'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_active public.workout_sessions%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_day public.program_days%rowtype;
  v_release public.program_releases%rowtype;
  v_adj public.program_enrollment_adjustments%rowtype;
  v_adjustment_id uuid;
  v_map jsonb;
  v_key text;
  v_frontier uuid;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_enrollment_id is null or p_program_day_id is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    -- FW1: `is distinct from`, because a free session's enrolment and day are null and `<>` would
    -- answer null, returning a free session as if it were this programme's (RFC-0003 §2.2, T-162).
    if v_sess.enrollment_id is distinct from p_enrollment_id or v_sess.program_day_id is distinct from p_program_day_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    return private.session_json(v_sess, false);
  end if;

  -- SB3a (RFC-0005 §C.3): the four consents must be in force; a withdrawn health notice stops new sessions.
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  select * into v_enr from public.program_enrollments e where e.id = p_enrollment_id and e.user_id = v_user;
  if not found then
    perform private.api_error('ENROLLMENT_NOT_FOUND', 'PT404', jsonb_build_object('enrollment_id', p_enrollment_id));
  end if;
  if v_enr.status <> 'active' then
    perform private.api_error('ENROLLMENT_NOT_ACTIVE', 'PT409', jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status));
  end if;

  select * into v_day from public.program_days d where d.id = p_program_day_id and d.program_release_id = v_enr.program_release_id;
  if not found then
    perform private.api_error('PROGRAM_DAY_NOT_FOUND', 'PT404', jsonb_build_object('program_day_id', p_program_day_id));
  end if;

  -- BEP2 (RFC-0010 §E.2): sequential unlock. The frontier is the first day in (week, day) order without a completed
  -- session in this enrolment; every later day is locked. A partial session does not move it; calendar dates gate
  -- nothing. The replay step above stays first, so a retried start of a held session is answered even if the
  -- frontier moved.
  select pd.id into v_frontier
  from public.program_days pd
  where pd.program_release_id = v_enr.program_release_id
    and (pd.week_number, pd.day_number) < (v_day.week_number, v_day.day_number)
    and not exists (select 1 from public.workout_sessions s
                    where s.enrollment_id = v_enr.id and s.program_day_id = pd.id and s.status = 'completed')
  order by pd.week_number, pd.day_number
  limit 1;
  if found then
    perform private.api_error('PROGRAM_DAY_LOCKED', 'PT409',
      jsonb_build_object('program_day_id', v_day.id, 'next_program_day_id', v_frontier));
  end if;

  -- Access re-check on the pinned release (S14-D06): a retired release keeps serving the enrollment
  -- that pinned it; a draft cannot be enrolled, so RELEASE_NOT_AVAILABLE stays as a defensive guard.
  select * into v_release from public.program_releases pr where pr.id = v_enr.program_release_id;
  if not found or v_release.status not in ('published', 'retired') then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', v_enr.program_release_id));
  end if;
  if exists (
      select 1 from public.program_release_entitlements pre
      where pre.program_release_id = v_enr.program_release_id
        and not private.has_effective_entitlement(v_user, pre.entitlement_id))
     and not private.free_access_active() then
    select d.key into v_key
    from public.program_release_entitlements pre
    join public.entitlement_definitions d on d.id = pre.entitlement_id
    where pre.program_release_id = v_enr.program_release_id;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('program_release_id', v_enr.program_release_id, 'entitlement_key', v_key));
  end if;

  select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end if;

  if p_started_at < now() - interval '14 days' or p_started_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'started_at'));
  end if;

  v_map := private.substitution_map(p_substitutions, v_day.workout_release_id);

  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
    values (v_user, p_client_session_id, v_enr.id, v_day.id, v_day.workout_release_id, 'active', p_started_at)
    returning * into v_sess;
  exception when unique_violation then
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      if v_sess.enrollment_id is distinct from p_enrollment_id or v_sess.program_day_id is distinct from p_program_day_id then
        perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
      end if;
      return private.session_json(v_sess, false);
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  -- FB1 step 9: the level effective at p_started_at (RFC-0004 §C.4).
  select * into v_adj
  from public.program_enrollment_adjustments a
  where a.enrollment_id = v_enr.id and a.created_at <= p_started_at
  order by a.sequence_number desc
  limit 1;
  if found and v_adj.level <> 0 and private.adjustment_rule_usable(v_adj.rule_version) then
    v_adjustment_id := v_adj.id;
  end if;

  perform private.snapshot_session_exercises(v_sess.id, v_day.workout_release_id, v_map, v_adjustment_id);

  return private.session_json(v_sess, true);
end $$;

-- 2. Streak rule M3 (§D.1) -------------------------------------------------------------------------------------------------
-- A counted day is a local date holding the finished_local_date of at least one `completed` or `partial` session of the
-- caller, of any origin. One gaps-and-islands pass over the distinct counted days (d - row_number() is constant inside a
-- run of consecutive days), served by workout_sessions_user_started_idx; no calendar series and no enrolment probe.
-- Today not yet trained never breaks the run through yesterday.
create or replace function public.metrics_current_streak()
returns table (streak_days integer, as_of_date date, completed_today boolean)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_timezone text;
  v_today date;
  v_last date;
  v_streak integer;
begin
  if v_user is null then
    raise exception using errcode = 'PT401', message = 'AUTH_REQUIRED';
  end if;

  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  v_timezone := coalesce(v_timezone, 'Asia/Riyadh');
  v_today := (now() at time zone v_timezone)::date;

  with counted as (
    select distinct s.finished_local_date as d
    from public.workout_sessions s
    where s.user_id = v_user and s.status in ('completed', 'partial') and s.finished_local_date <= v_today
  ),
  islands as (
    select c.d, c.d - (row_number() over (order by c.d))::int as island from counted c
  )
  select max(i.d), count(*)::int into v_last, v_streak
  from islands i
  group by i.island
  order by max(i.d) desc
  limit 1;

  -- `completed_today` keeps its name (metrics 1.3.0): today is a counted day.
  return query select
    case when v_last is null or v_last < v_today - 1 then 0 else v_streak end,
    v_today,
    coalesce(v_last = v_today, false);
end $$;

create or replace function public.metrics_best_streak()
returns table (best_streak_days integer, best_ended_on date, current_streak_days integer, as_of_date date)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_timezone text;
  v_today date;
  v_best integer;
  v_best_end date;
  v_last date;
  v_last_days integer;
begin
  if v_user is null then
    raise exception using errcode = 'PT401', message = 'AUTH_REQUIRED';
  end if;

  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  v_timezone := coalesce(v_timezone, 'Asia/Riyadh');
  v_today := (now() at time zone v_timezone)::date;

  with counted as (
    select distinct s.finished_local_date as d
    from public.workout_sessions s
    where s.user_id = v_user and s.status in ('completed', 'partial') and s.finished_local_date <= v_today
  ),
  islands as (
    select c.d, c.d - (row_number() over (order by c.d))::int as island from counted c
  ),
  runs as (
    select count(*)::int as days, max(i.d) as ended_on from islands i group by i.island
  )
  select
    -- RFC-0007 §C.3 tie rule kept: the latest of the longest runs.
    (select r.days from runs r order by r.days desc, r.ended_on desc limit 1),
    (select r.ended_on from runs r order by r.days desc, r.ended_on desc limit 1),
    (select r.ended_on from runs r order by r.ended_on desc limit 1),
    (select r.days from runs r order by r.ended_on desc limit 1)
  into v_best, v_best_end, v_last, v_last_days;

  return query select
    coalesce(v_best, 0),
    v_best_end,
    case when v_last is null or v_last < v_today - 1 then 0 else v_last_days end,
    v_today;
end $$;

-- 3. Weekly goal (§D.2, §H) ------------------------------------------------------------------------------------------------
-- Columns and order unchanged. `completed_days_this_week` counts distinct counted days (completed or partial);
-- `weekly_goal_target` reads 4 while the profile has no answer (the column keeps no default; stored values are kept).
create or replace view public.metrics_weekly_goal
  with (security_invoker = true) as
with me as (
  select user_id, timezone, training_days_per_week, week_starts_on
  from public.profiles
  where user_id = (select auth.uid())
),
today as (
  select user_id, training_days_per_week, week_starts_on, ((now() at time zone timezone)::date) as local_today
  from me
),
week as (
  select user_id, training_days_per_week, local_today,
    (local_today - ((extract(isodow from local_today)::int - week_starts_on + 7) % 7))::date as week_start
  from today
)
select
  week.user_id,
  coalesce(week.training_days_per_week, 4::smallint) as weekly_goal_target,
  week.week_start,
  (week.week_start + 6) as week_end,
  (
    select count(distinct s.finished_local_date)
    from public.workout_sessions s
    where s.user_id = week.user_id
      and s.status in ('completed', 'partial')
      and s.finished_local_date >= week.week_start
      and s.finished_local_date <= week.week_start + 6
  )::bigint as completed_days_this_week
from week;

-- 4. Totals (§C.6) ---------------------------------------------------------------------------------------------------------
-- The eight existing columns in order, `sessions_partial` appended; active time counts completed and partial sessions;
-- the sets of every session (abandoned included) count as before.
create or replace view public.metrics_totals
  with (security_invoker = true) as
with my_sessions as (
  select id, status, active_duration_seconds
  from public.workout_sessions
  where user_id = (select auth.uid())
),
my_sets as (
  select sl.completion_state, sl.reps, sl.load_kg
  from public.set_logs sl
  join my_sessions s on s.id = sl.session_id
)
select
  (select auth.uid()) as user_id,
  (select count(*) from my_sessions where status = 'completed')::bigint as sessions_completed,
  (select count(*) from my_sessions where status = 'abandoned')::bigint as sessions_abandoned,
  (select coalesce(sum(active_duration_seconds), 0)
     from my_sessions where status in ('completed', 'partial'))::bigint as active_duration_seconds,
  (select coalesce(sum(reps), 0) from my_sets where completion_state = 'completed')::bigint as total_reps,
  (select coalesce(sum(load_kg * reps), 0) from my_sets where completion_state = 'completed')::numeric as total_volume_kg,
  (select count(*) from my_sets where completion_state = 'completed')::bigint as sets_completed,
  (select count(*) from my_sets where completion_state = 'skipped')::bigint as sets_skipped,
  (select count(*) from my_sessions where status = 'partial')::bigint as sessions_partial;
