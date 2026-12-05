-- BEP2 M3 (RFC-0010 §C.3, §J; D-055, D-057 with DOC8-F02): the server decides partial or abandoned.
--
-- Forward-only; no applied migration is edited.
--   1. public.abandon_workout(uuid, timestamptz) is dropped and recreated as abandon_workout(uuid, timestamptz,
--      integer default null) in this one migration, so PostgREST never sees two overloads (a two-argument call would
--      be ambiguous). A two-argument call resolves to the new form through the default (rpc-workout-runtime 1.6.0,
--      the recorded pre-launch exception, RFC-0003 Q-6).
--        - Steps 1-5 of the body current on main (20260902190009) are unchanged.
--        - Replay: an `abandoned` or `partial` session returns its stored row with `already_abandoned: true`.
--        - Decide: a session holding a `completed` set log becomes `partial` (RFC-0010 §C.1, Q-2: one completed set,
--          a recorded deviation against streak gaming); otherwise `abandoned` (D-033's zero-set rule, now on the
--          server).
--        - Partial: active seconds validated as complete_workout does; the local day from the profile timezone. A null
--          `p_active_duration_seconds` (a client older than PRG1; deprecated) stores least(floor(elapsed), 86400).
--        - The enrolment never completes from a partial session.
--        - Response (additive): `finished_local_date`, `active_duration_seconds`, `progress {done, total, percent}`.
--   2. public.complete_workout(), redefined from the body current on main (20260902190009): a `partial` session answers
--      SESSION_NOT_ACTIVE like an abandoned one (§C.3), and a session with no completed set answers the new
--      SESSION_EMPTY (PT409, `session_id`; D-057 for DOC8-F02), so D-033's rule holds on the server for both endings.
--
-- Rollback/forward fix: a corrective migration restores the two-argument abandon_workout and the old complete_workout
-- body; `partial` rows then need the owner's decision (RFC-0010 §J). Seed/fixture impact: none.

-- 1. abandon_workout ------------------------------------------------------------------------------------------------------
drop function public.abandon_workout(uuid, timestamptz);

create function public.abandon_workout(
  p_client_session_id uuid,
  p_finished_at timestamptz,
  p_active_duration_seconds integer default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_tz text;
  v_elapsed numeric;
  v_active integer;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_finished_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if not found then
    perform private.api_error('SESSION_NOT_FOUND', 'PT404', jsonb_build_object('client_session_id', p_client_session_id));
  end if;
  -- Replay: the stored verdict, whatever the retry sends.
  if v_sess.status in ('abandoned', 'partial') then
    return jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status, 'finished_at', v_sess.finished_at,
      'finished_local_date', v_sess.finished_local_date, 'active_duration_seconds', v_sess.active_duration_seconds,
      'already_abandoned', true, 'progress', private.session_progress(v_sess.id));
  end if;
  if v_sess.status = 'completed' then
    perform private.api_error('SESSION_NOT_ACTIVE', 'PT409', jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status));
  end if;
  if p_finished_at < v_sess.started_at or p_finished_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'finished_at'));
  end if;
  v_elapsed := extract(epoch from (p_finished_at - v_sess.started_at));
  if v_elapsed > 86400 then
    perform private.api_error('SESSION_DURATION_INVALID', 'PT422', jsonb_build_object('field', 'finished_at'));
  end if;

  -- Decide (RFC-0010 §C.1): one completed set of this session makes it partial.
  if exists (select 1 from public.set_logs l where l.session_id = v_sess.id and l.completion_state = 'completed') then
    if p_active_duration_seconds is null then
      -- Legacy caller (deprecated): the elapsed time, which over-counts pauses.
      v_active := least(floor(v_elapsed), 86400)::integer;
    elsif p_active_duration_seconds < 0 or p_active_duration_seconds > 86400 or p_active_duration_seconds > v_elapsed + 60 then
      perform private.api_error('SESSION_DURATION_INVALID', 'PT422', jsonb_build_object('field', 'active_duration_seconds'));
    else
      v_active := p_active_duration_seconds;
    end if;

    select p.timezone into v_tz from public.profiles p where p.user_id = v_user;
    v_tz := coalesce(v_tz, 'Asia/Riyadh');

    update public.workout_sessions s
    set status = 'partial',
        finished_at = p_finished_at,
        active_duration_seconds = v_active,
        finished_local_date = private.current_local_date(p_finished_at, v_tz)
    where s.id = v_sess.id
    returning * into v_sess;
  else
    update public.workout_sessions s
    set status = 'abandoned', finished_at = p_finished_at
    where s.id = v_sess.id
    returning * into v_sess;
  end if;

  return jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status, 'finished_at', v_sess.finished_at,
    'finished_local_date', v_sess.finished_local_date, 'active_duration_seconds', v_sess.active_duration_seconds,
    'already_abandoned', false, 'progress', private.session_progress(v_sess.id));
end $$;

comment on function public.abandon_workout(uuid, timestamptz, integer) is
  'RFC-0010 §C.3: ends an active session as partial (at least one completed set) or abandoned (none). '
  'A null p_active_duration_seconds is the deprecated legacy form (elapsed time stored).';

revoke all on function public.abandon_workout(uuid, timestamptz, integer) from public, anon;
grant execute on function public.abandon_workout(uuid, timestamptz, integer) to authenticated;

-- 2. complete_workout -----------------------------------------------------------------------------------------------------
create or replace function public.complete_workout(p_client_session_id uuid, p_finished_at timestamptz, p_active_duration_seconds integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_tz text;
  v_elapsed numeric;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_finished_at is null or p_active_duration_seconds is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if not found then
    perform private.api_error('SESSION_NOT_FOUND', 'PT404', jsonb_build_object('client_session_id', p_client_session_id));
  end if;
  select * into v_enr from public.program_enrollments e where e.id = v_sess.enrollment_id;

  if v_sess.status = 'completed' then
    return private.completion_json(v_sess, v_enr, true);
  end if;
  -- RFC-0010 §C.3: a partial session is ended like an abandoned one.
  if v_sess.status in ('abandoned', 'partial') then
    perform private.api_error('SESSION_NOT_ACTIVE', 'PT409', jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status));
  end if;

  if p_finished_at < v_sess.started_at or p_finished_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'finished_at'));
  end if;
  v_elapsed := extract(epoch from (p_finished_at - v_sess.started_at));
  if v_elapsed > 86400 then
    perform private.api_error('SESSION_DURATION_INVALID', 'PT422', jsonb_build_object('field', 'finished_at'));
  end if;
  if p_active_duration_seconds < 0 or p_active_duration_seconds > 86400 or p_active_duration_seconds > v_elapsed + 60 then
    perform private.api_error('SESSION_DURATION_INVALID', 'PT422', jsonb_build_object('field', 'active_duration_seconds'));
  end if;

  -- D-057 (DOC8-F02): D-033's zero-set rule on the server; such a session is ended with abandon_workout.
  if not exists (select 1 from public.set_logs l where l.session_id = v_sess.id and l.completion_state = 'completed') then
    perform private.api_error('SESSION_EMPTY', 'PT409', jsonb_build_object('session_id', v_sess.id));
  end if;

  select p.timezone into v_tz from public.profiles p where p.user_id = v_user;
  v_tz := coalesce(v_tz, 'Asia/Riyadh');

  update public.workout_sessions s
  set status = 'completed',
      finished_at = p_finished_at,
      active_duration_seconds = p_active_duration_seconds,
      finished_local_date = private.current_local_date(p_finished_at, v_tz)
  where s.id = v_sess.id
  returning * into v_sess;

  if v_enr.status = 'active' and not exists (
      select 1 from public.program_days d
      where d.program_release_id = v_enr.program_release_id
        and not exists (
          select 1 from public.workout_sessions s
          where s.enrollment_id = v_enr.id and s.program_day_id = d.id and s.status = 'completed')) then
    update public.program_enrollments e
    set status = 'completed', completed_at = now()
    where e.id = v_enr.id
    returning * into v_enr;
  end if;

  return private.completion_json(v_sess, v_enr, false);
end $$;
