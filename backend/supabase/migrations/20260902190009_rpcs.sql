-- AZM workflow RPCs v1 (contracts/backend/rpc-program-enrollment.v1.md, rpc-workout-runtime.v1.md).
-- All six are SECURITY DEFINER, owned by postgres, search_path = '', executable by authenticated only,
-- and scope every row by auth.uid() (S04-D06). Errors follow contracts/backend/error-codes.v1.md.

-- JSON helpers (private).
create or replace function private.enrollment_json(p_enrollment public.program_enrollments, p_created boolean)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'enrollment_id', p_enrollment.id,
    'client_enrollment_id', p_enrollment.client_enrollment_id,
    'program_release_id', p_enrollment.program_release_id,
    'status', p_enrollment.status,
    'started_on', p_enrollment.started_on,
    'created', p_created);
$$;

create or replace function private.session_json(p_session public.workout_sessions, p_created boolean)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'session_id', p_session.id,
    'client_session_id', p_session.client_session_id,
    'enrollment_id', p_session.enrollment_id,
    'program_day_id', p_session.program_day_id,
    'workout_release_id', p_session.workout_release_id,
    'status', p_session.status,
    'started_at', p_session.started_at,
    'created', p_created,
    'exercises', coalesce((
      select jsonb_agg(jsonb_build_object(
          'session_exercise_id', e.id,
          'sort_order', e.sort_order,
          'workout_item_id', e.workout_item_id,
          'prescribed_exercise_release_id', e.prescribed_exercise_release_id,
          'exercise_release_id', e.exercise_release_id,
          'substitution_reason', e.substitution_reason,
          'prescription', e.prescription) order by e.sort_order)
      from public.session_exercises e
      where e.session_id = p_session.id), '[]'::jsonb));
$$;

create or replace function private.session_totals(p_session uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'completed_sets', count(*) filter (where s.completion_state = 'completed'),
    'skipped_sets', count(*) filter (where s.completion_state = 'skipped'),
    'total_reps', coalesce(sum(s.reps) filter (where s.completion_state = 'completed'), 0),
    'total_volume_kg', coalesce(sum(s.load_kg * s.reps) filter (where s.completion_state = 'completed'), 0),
    'total_duration_seconds', coalesce(sum(s.duration_seconds) filter (where s.completion_state = 'completed'), 0))
  from public.set_logs s
  where s.session_id = p_session;
$$;

create or replace function private.completion_json(p_session public.workout_sessions, p_enrollment public.program_enrollments, p_already boolean)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'session_id', p_session.id,
    'client_session_id', p_session.client_session_id,
    'status', p_session.status,
    'started_at', p_session.started_at,
    'finished_at', p_session.finished_at,
    'finished_local_date', p_session.finished_local_date,
    'active_duration_seconds', p_session.active_duration_seconds,
    'already_completed', p_already,
    'totals', private.session_totals(p_session.id),
    'enrollment', jsonb_build_object(
      'enrollment_id', p_enrollment.id,
      'status', p_enrollment.status,
      'completed_at', p_enrollment.completed_at));
$$;

-- enroll_in_program -----------------------------------------------------------------------
create or replace function public.enroll_in_program(p_client_enrollment_id uuid, p_program_release_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_active public.program_enrollments%rowtype;
  v_key text;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_enrollment_id is null or p_program_release_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field',
      case when p_client_enrollment_id is null then 'p_client_enrollment_id' else 'p_program_release_id' end));
  end if;

  select * into v_profile from public.profiles p where p.user_id = v_user;
  if not found or v_profile.onboarding_completed_at is null then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('onboarding')));
  end if;

  select * into v_enr from public.program_enrollments e
  where e.user_id = v_user and e.client_enrollment_id = p_client_enrollment_id;
  if found then
    if v_enr.program_release_id <> p_program_release_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_enr.id));
    end if;
    return private.enrollment_json(v_enr, false);
  end if;

  if not exists (select 1 from public.program_releases r where r.id = p_program_release_id and r.status = 'published') then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', p_program_release_id));
  end if;
  if not private.can_access_program_release(v_user, p_program_release_id) then
    select d.key into v_key
    from public.program_release_entitlements pre
    join public.entitlement_definitions d on d.id = pre.entitlement_id
    where pre.program_release_id = p_program_release_id;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('program_release_id', p_program_release_id, 'entitlement_key', v_key));
  end if;

  select * into v_active from public.program_enrollments e where e.user_id = v_user and e.status = 'active';
  if found then
    perform private.api_error('ENROLLMENT_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('active_enrollment_id', v_active.id, 'active_client_enrollment_id', v_active.client_enrollment_id));
  end if;

  begin
    insert into public.program_enrollments (user_id, client_enrollment_id, program_release_id, status, started_on)
    values (v_user, p_client_enrollment_id, p_program_release_id, 'active', private.current_local_date(now(), v_profile.timezone))
    returning * into v_enr;
  exception when unique_violation then
    select * into v_enr from public.program_enrollments e
    where e.user_id = v_user and e.client_enrollment_id = p_client_enrollment_id;
    if found then
      return private.enrollment_json(v_enr, false);
    end if;
    select * into v_active from public.program_enrollments e where e.user_id = v_user and e.status = 'active';
    perform private.api_error('ENROLLMENT_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('active_enrollment_id', v_active.id, 'active_client_enrollment_id', v_active.client_enrollment_id));
  end;

  return private.enrollment_json(v_enr, true);
end $$;

-- leave_program --------------------------------------------------------------------------
create or replace function public.leave_program(p_enrollment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_enr public.program_enrollments%rowtype;
  v_sess public.workout_sessions%rowtype;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_enrollment_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_enrollment_id'));
  end if;

  select * into v_enr from public.program_enrollments e where e.id = p_enrollment_id and e.user_id = v_user;
  if not found then
    perform private.api_error('ENROLLMENT_NOT_FOUND', 'PT404', jsonb_build_object('enrollment_id', p_enrollment_id));
  end if;
  if v_enr.status = 'abandoned' then
    return jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status, 'abandoned_at', v_enr.abandoned_at, 'already_abandoned', true);
  end if;
  if v_enr.status = 'completed' then
    perform private.api_error('ENROLLMENT_NOT_ACTIVE', 'PT409', jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status));
  end if;

  select * into v_sess from public.workout_sessions s where s.enrollment_id = v_enr.id and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_sess.id, 'client_session_id', v_sess.client_session_id));
  end if;

  update public.program_enrollments e
  set status = 'abandoned', abandoned_at = now()
  where e.id = v_enr.id
  returning * into v_enr;

  return jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status, 'abandoned_at', v_enr.abandoned_at, 'already_abandoned', false);
end $$;

-- start_workout --------------------------------------------------------------------------
create or replace function public.start_workout(
  p_client_session_id uuid,
  p_enrollment_id uuid,
  p_program_day_id uuid,
  p_started_at timestamptz,
  p_substitutions jsonb default '[]'::jsonb)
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
  v_subs jsonb := coalesce(p_substitutions, '[]'::jsonb);
  v_sub jsonb;
  v_idx integer;
  v_item_id uuid;
  v_alt_exercise uuid;
  v_alt_release uuid;
  v_reason text;
  v_map jsonb := '{}'::jsonb;
  v_key text;
  v_sort integer := 0;
  r record;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_enrollment_id is null or p_program_day_id is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    if v_sess.enrollment_id <> p_enrollment_id or v_sess.program_day_id <> p_program_day_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    return private.session_json(v_sess, false);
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

  if not private.can_access_program_release(v_user, v_enr.program_release_id) then
    if not exists (select 1 from public.program_releases r where r.id = v_enr.program_release_id and r.status = 'published') then
      perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', v_enr.program_release_id));
    end if;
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

  if jsonb_typeof(v_subs) <> 'array' then
    perform private.api_error('SUBSTITUTION_INVALID', 'PT422', jsonb_build_object('index', -1, 'reason', 'not_an_array'));
  end if;
  if jsonb_array_length(v_subs) > 50 then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object('limit', 50, 'received', jsonb_array_length(v_subs)));
  end if;

  for v_idx in 0 .. jsonb_array_length(v_subs) - 1 loop
    v_sub := v_subs -> v_idx;
    v_item_id := null;
    v_alt_exercise := null;
    v_alt_release := null;
    if jsonb_typeof(v_sub) = 'object' then
      begin
        v_item_id := (v_sub ->> 'workout_item_id')::uuid;
        v_alt_exercise := (v_sub ->> 'exercise_id')::uuid;
      exception when invalid_text_representation then
        v_item_id := null;
        v_alt_exercise := null;
      end;
    end if;
    v_reason := coalesce(nullif(btrim(v_sub ->> 'reason'), ''), 'user_choice');
    if v_item_id is null or v_alt_exercise is null or char_length(v_reason) > 200 then
      perform private.api_error('SUBSTITUTION_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'reason', 'malformed'));
    end if;
    select er.id into v_alt_release
    from public.workout_items i
    join public.workout_blocks b on b.id = i.workout_block_id
    join public.exercise_alternatives a on a.exercise_release_id = i.exercise_release_id and a.alternative_exercise_id = v_alt_exercise
    join public.exercise_releases er on er.exercise_id = a.alternative_exercise_id and er.status = 'published'
    where i.id = v_item_id and b.workout_release_id = v_day.workout_release_id;
    if v_alt_release is null then
      perform private.api_error('SUBSTITUTION_INVALID', 'PT422',
        jsonb_build_object('index', v_idx, 'reason', 'not_a_published_alternative'));
    end if;
    v_map := v_map || jsonb_build_object(v_item_id::text, jsonb_build_object('release', v_alt_release, 'reason', v_reason));
  end loop;

  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
    values (v_user, p_client_session_id, v_enr.id, v_day.id, v_day.workout_release_id, 'active', p_started_at)
    returning * into v_sess;
  exception when unique_violation then
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      return private.session_json(v_sess, false);
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  for r in
    select b.sort_order as block_sort_order, b.block_kind, b.rounds, b.rest_between_rounds_seconds,
           i.id as item_id, i.sort_order as item_sort_order, i.exercise_release_id,
           i.target_kind, i.target_min, i.target_max, i.sets, i.rest_seconds, i.tempo
    from public.workout_blocks b
    join public.workout_items i on i.workout_block_id = b.id
    where b.workout_release_id = v_day.workout_release_id
    order by b.sort_order, i.sort_order
  loop
    v_sort := v_sort + 1;
    insert into public.session_exercises (
      session_id, sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription)
    values (
      v_sess.id,
      v_sort,
      r.item_id,
      r.exercise_release_id,
      coalesce((v_map -> r.item_id::text ->> 'release')::uuid, r.exercise_release_id),
      case when v_map ? r.item_id::text then v_map -> r.item_id::text ->> 'reason' else null end,
      jsonb_build_object(
        'snapshot_version', 1,
        'block', jsonb_build_object(
          'sort_order', r.block_sort_order, 'kind', r.block_kind, 'rounds', r.rounds,
          'rest_between_rounds_seconds', r.rest_between_rounds_seconds),
        'item', jsonb_build_object(
          'sort_order', r.item_sort_order, 'target_kind', r.target_kind, 'target_min', r.target_min,
          'target_max', r.target_max, 'sets', r.sets, 'rest_seconds', r.rest_seconds, 'tempo', r.tempo)));
  end loop;

  return private.session_json(v_sess, true);
end $$;

-- record_set_logs ------------------------------------------------------------------------
create or replace function public.record_set_logs(p_client_session_id uuid, p_sets jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_n integer;
  v_idx integer;
  v_item jsonb;
  v_client_set_id uuid;
  v_session_exercise_id uuid;
  v_round smallint;
  v_set smallint;
  v_state public.set_completion_state;
  v_reps smallint;
  v_duration integer;
  v_distance numeric(9, 2);
  v_load numeric(6, 2);
  v_rpe numeric(3, 1);
  v_performed_at timestamptz;
  v_existing public.set_logs%rowtype;
  v_conflict public.set_logs%rowtype;
  v_outcome text;
  v_id uuid;
  v_results jsonb := '[]'::jsonb;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_client_session_id'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if not found then
    perform private.api_error('SESSION_NOT_FOUND', 'PT404', jsonb_build_object('client_session_id', p_client_session_id));
  end if;

  if p_sets is null or jsonb_typeof(p_sets) <> 'array' or jsonb_array_length(p_sets) = 0 or jsonb_array_length(p_sets) > 200 then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object('limit', 200, 'received',
      case when p_sets is null or jsonb_typeof(p_sets) <> 'array' then 0 else jsonb_array_length(p_sets) end));
  end if;
  v_n := jsonb_array_length(p_sets);

  for v_idx in 0 .. v_n - 1 loop
    v_item := p_sets -> v_idx;
    if jsonb_typeof(v_item) <> 'object' then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'item'));
    end if;
    begin
      v_client_set_id := (v_item ->> 'client_set_id')::uuid;
      v_session_exercise_id := (v_item ->> 'session_exercise_id')::uuid;
      v_round := coalesce((v_item ->> 'round_number')::smallint, 1);
      v_set := (v_item ->> 'set_number')::smallint;
      v_state := (v_item ->> 'completion_state')::public.set_completion_state;
      v_reps := (v_item ->> 'reps')::smallint;
      v_duration := (v_item ->> 'duration_seconds')::integer;
      v_distance := (v_item ->> 'distance_metres')::numeric;
      v_load := (v_item ->> 'load_kg')::numeric;
      v_rpe := (v_item ->> 'rpe')::numeric;
      v_performed_at := (v_item ->> 'performed_at')::timestamptz;
    exception when invalid_text_representation or datatype_mismatch or numeric_value_out_of_range
      or invalid_datetime_format or invalid_parameter_value or datetime_field_overflow then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'type'));
    end;

    if v_client_set_id is null or v_session_exercise_id is null or v_set is null or v_state is null or v_performed_at is null then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'required'));
    end if;
    if v_round not between 1 and 50 then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'round_number'));
    end if;
    if v_set not between 1 and 99 then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'set_number'));
    end if;
    if v_reps is not null and v_reps not between 0 and 1000 then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'reps'));
    end if;
    if v_duration is not null and v_duration not between 0 and 86400 then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'duration_seconds'));
    end if;
    if v_distance is not null and v_distance not between 0 and 100000 then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'distance_metres'));
    end if;
    if v_load is not null and v_load not between 0 and 1000 then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'load_kg'));
    end if;
    if v_rpe is not null and (v_rpe not between 1 and 10 or (v_rpe * 2) <> floor(v_rpe * 2)) then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'rpe'));
    end if;
    if v_state = 'completed' and v_reps is null and v_duration is null and v_distance is null then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'value'));
    end if;
    if not exists (select 1 from public.session_exercises e where e.id = v_session_exercise_id and e.session_id = v_sess.id) then
      perform private.api_error('SET_LOG_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'field', 'session_exercise_id'));
    end if;
    if v_performed_at < v_sess.started_at - interval '5 minutes' or v_performed_at > now() + interval '5 minutes' then
      perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'performed_at', 'index', v_idx));
    end if;

    select * into v_existing from public.set_logs l where l.session_id = v_sess.id and l.client_set_id = v_client_set_id;
    if found then
      if v_existing.session_exercise_id = v_session_exercise_id
         and v_existing.round_number = v_round
         and v_existing.set_number = v_set
         and v_existing.completion_state = v_state
         and v_existing.reps is not distinct from v_reps
         and v_existing.duration_seconds is not distinct from v_duration
         and v_existing.distance_metres is not distinct from v_distance
         and v_existing.load_kg is not distinct from v_load
         and v_existing.rpe is not distinct from v_rpe
         and v_existing.performed_at = v_performed_at then
        v_outcome := 'unchanged';
        v_id := v_existing.id;
      else
        if v_sess.status <> 'active' then
          perform private.api_error('SESSION_NOT_ACTIVE', 'PT409', jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status));
        end if;
        select * into v_conflict from public.set_logs l
        where l.session_exercise_id = v_session_exercise_id and l.round_number = v_round and l.set_number = v_set
          and l.client_set_id <> v_client_set_id;
        if found then
          perform private.api_error('SET_SLOT_CONFLICT', 'PT409',
            jsonb_build_object('index', v_idx, 'existing_client_set_id', v_conflict.client_set_id));
        end if;
        update public.set_logs l
        set session_exercise_id = v_session_exercise_id, round_number = v_round, set_number = v_set,
            completion_state = v_state, reps = v_reps, duration_seconds = v_duration, distance_metres = v_distance,
            load_kg = v_load, rpe = v_rpe, performed_at = v_performed_at
        where l.id = v_existing.id;
        v_outcome := 'updated';
        v_id := v_existing.id;
      end if;
    else
      if v_sess.status <> 'active' then
        perform private.api_error('SESSION_NOT_ACTIVE', 'PT409', jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status));
      end if;
      select * into v_conflict from public.set_logs l
      where l.session_exercise_id = v_session_exercise_id and l.round_number = v_round and l.set_number = v_set;
      if found then
        perform private.api_error('SET_SLOT_CONFLICT', 'PT409',
          jsonb_build_object('index', v_idx, 'existing_client_set_id', v_conflict.client_set_id));
      end if;
      insert into public.set_logs (
        session_id, session_exercise_id, client_set_id, round_number, set_number, completion_state,
        reps, duration_seconds, distance_metres, load_kg, rpe, performed_at)
      values (
        v_sess.id, v_session_exercise_id, v_client_set_id, v_round, v_set, v_state,
        v_reps, v_duration, v_distance, v_load, v_rpe, v_performed_at)
      returning id into v_id;
      v_outcome := 'created';
    end if;

    v_results := v_results || jsonb_build_object('client_set_id', v_client_set_id, 'set_log_id', v_id, 'outcome', v_outcome);
  end loop;

  return jsonb_build_object('session_id', v_sess.id, 'results', v_results);
end $$;

-- complete_workout -----------------------------------------------------------------------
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
  if v_sess.status = 'abandoned' then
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

-- abandon_workout ------------------------------------------------------------------------
create or replace function public.abandon_workout(p_client_session_id uuid, p_finished_at timestamptz)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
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
  if v_sess.status = 'abandoned' then
    return jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status, 'finished_at', v_sess.finished_at, 'already_abandoned', true);
  end if;
  if v_sess.status = 'completed' then
    perform private.api_error('SESSION_NOT_ACTIVE', 'PT409', jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status));
  end if;
  if p_finished_at < v_sess.started_at or p_finished_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'finished_at'));
  end if;
  if p_finished_at > v_sess.started_at + interval '24 hours' then
    perform private.api_error('SESSION_DURATION_INVALID', 'PT422', jsonb_build_object('field', 'finished_at'));
  end if;

  update public.workout_sessions s
  set status = 'abandoned', finished_at = p_finished_at
  where s.id = v_sess.id
  returning * into v_sess;

  return jsonb_build_object('session_id', v_sess.id, 'status', v_sess.status, 'finished_at', v_sess.finished_at, 'already_abandoned', false);
end $$;

-- Execute privileges: authenticated only (docs/architecture/ACCESS_MATRIX.md).
revoke all on function public.enroll_in_program(uuid, uuid) from public, anon;
revoke all on function public.leave_program(uuid) from public, anon;
revoke all on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
revoke all on function public.record_set_logs(uuid, jsonb) from public, anon;
revoke all on function public.complete_workout(uuid, timestamptz, integer) from public, anon;
revoke all on function public.abandon_workout(uuid, timestamptz) from public, anon;
grant execute on function public.enroll_in_program(uuid, uuid) to authenticated;
grant execute on function public.leave_program(uuid) to authenticated;
grant execute on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) to authenticated;
grant execute on function public.record_set_logs(uuid, jsonb) to authenticated;
grant execute on function public.complete_workout(uuid, timestamptz, integer) to authenticated;
grant execute on function public.abandon_workout(uuid, timestamptz) to authenticated;

-- Revoke the built-in PUBLIC EXECUTE from every private function (per-schema default privileges cannot do this).
do $$
declare
  r record;
begin
  for r in
    select p.oid::regprocedure::text as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
  loop
    execute format('revoke all on function %s from public, anon, authenticated', r.signature);
  end loop;
end $$;
