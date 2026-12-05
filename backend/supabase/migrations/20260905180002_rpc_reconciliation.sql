-- S14: forward-only reconciliation of two RPCs against their contracts, found by running every
-- documented example and error case on the development project (docs/handoffs/S14-program-runtime-backend.md).
-- Applied migrations are immutable, so both functions are redefined here in full.
--
-- 1. enroll_in_program: ONBOARDING_INCOMPLETE reported `details.missing = ["onboarding"]`, a value
--    outside the vocabulary error-codes.v1.md publishes (`consents`, `goal`, `fitness_level`,
--    `training_days_per_week`). The list is now computed with the same rules as
--    private.validate_profile(); when every prerequisite exists but the completion upsert was never
--    sent, the list is `["onboarding_completed_at"]` (error-codes 1.1.1, additive).
-- 2. start_workout: the access re-check called private.can_access_program_release(), which requires
--    the release to be `published`, so a user enrolled in a release that was later retired could not
--    start any workout. data-access.v1.md has always said that retired releases stay readable "so
--    history and an existing enrollment keep resolving", and enrollments pin a release for exactly that
--    continuity (ADR-0003, S04-D06). The re-check now accepts the enrollment's pinned release while it
--    is `published` or `retired` and still re-checks the entitlement requirement (S14-D06).
-- Everything else in both bodies is byte-for-byte the migration 9/11 definition.
-- Security properties are unchanged: security definer, search_path = '', executable by authenticated only.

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
  v_missing text[] := '{}'::text[];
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
    if not private.has_required_consents(v_user) then
      v_missing := array_append(v_missing, 'consents');
    end if;
    if not exists (select 1 from public.user_goals g where g.user_id = v_user) then
      v_missing := array_append(v_missing, 'goal');
    end if;
    if v_profile.fitness_level is null then
      v_missing := array_append(v_missing, 'fitness_level');
    end if;
    if v_profile.training_days_per_week is null then
      v_missing := array_append(v_missing, 'training_days_per_week');
    end if;
    if cardinality(v_missing) = 0 then
      v_missing := array['onboarding_completed_at'];
    end if;
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', to_jsonb(v_missing)));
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
  v_release public.program_releases%rowtype;
  v_subs jsonb := coalesce(p_substitutions, '[]'::jsonb);
  v_sub jsonb;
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

  -- Access re-check on the pinned release (S14-D06): a retired release keeps serving the enrollment
  -- that pinned it; a draft cannot be enrolled, so RELEASE_NOT_AVAILABLE stays as a defensive guard.
  select * into v_release from public.program_releases pr where pr.id = v_enr.program_release_id;
  if not found or v_release.status not in ('published', 'retired') then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', v_enr.program_release_id));
  end if;
  if exists (
      select 1 from public.program_release_entitlements pre
      where pre.program_release_id = v_enr.program_release_id
        and not private.has_effective_entitlement(v_user, pre.entitlement_id)) then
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

-- Execute privileges are preserved by create or replace; restate them so the file is self-contained.
revoke all on function public.enroll_in_program(uuid, uuid) from public, anon;
revoke all on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.enroll_in_program(uuid, uuid) to authenticated;
grant execute on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) to authenticated;
