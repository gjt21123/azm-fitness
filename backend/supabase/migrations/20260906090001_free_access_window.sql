-- S17: G-07 free-access read path (D-018; docs/handoffs/SD1-design-reconciliation.md gap G-07).
--
-- `private.runtime_config` stays the single writable source for `free_access_until`, managed
-- through Supabase Studio exactly as D-018 says. It cannot be read by any Data API role: the
-- `private` schema has no USAGE grant for `anon`/`authenticated` (S04-D01), and the baseline
-- migration's postcondition plus P-003 assert that this stays true. A view or invoker function
-- that queried `private.runtime_config` directly would need that USAGE grant and would break both,
-- so this migration adds a public, read-only mirror table that a trigger keeps in sync, and leaves
-- `private.runtime_config` untouched as the only place the value is written.
--
-- No security definer function is added; P-005 stays at exactly the six RPCs. The two access
-- helpers below are `security invoker`, callable only from inside the SECURITY DEFINER RPCs that
-- already call `private.has_effective_entitlement` the same way (S04-D13).

create table public.free_access_state (
  id boolean primary key default true,
  free_access_until timestamptz,
  updated_at timestamptz not null default now(),
  constraint free_access_state_singleton check (id)
);
insert into public.free_access_state (id, free_access_until) values (true, null);

alter table public.free_access_state enable row level security;
revoke all on table public.free_access_state from public, anon, authenticated;
grant select on table public.free_access_state to authenticated;

create policy free_access_state_select_authenticated on public.free_access_state
  for select to authenticated using (true);

-- Access helpers -------------------------------------------------------------------------------

create or replace function private.free_access_until()
returns timestamptz
language sql
stable
set search_path = ''
as $$
  select nullif(c.value, '')::timestamptz from private.runtime_config c where c.key = 'free_access_until';
$$;

-- coalesce(..., false) turns the null produced by `now() < null` (no configured window, or an
-- unparseable/absent value) into "not active" instead of three-valued-logic null.
create or replace function private.free_access_active()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(now() < private.free_access_until(), false);
$$;

-- Keep the mirror in sync whenever postgres/Studio writes the `free_access_until` key.
create or replace function private.sync_free_access_state()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.key = 'free_access_until' then
      update public.free_access_state set free_access_until = null, updated_at = now() where id = true;
    end if;
    return old;
  end if;
  if new.key = 'free_access_until' then
    update public.free_access_state
    set free_access_until = nullif(new.value, '')::timestamptz, updated_at = now()
    where id = true;
  end if;
  return new;
end $$;

create trigger trg_runtime_config_sync_free_access
  after insert or update or delete on private.runtime_config
  for each row execute function private.sync_free_access_state();

-- Defensive one-time sync in case a `free_access_until` row already exists (none does on any
-- environment today; D-018 has not been implemented as data yet, only accepted as a decision).
update public.free_access_state
set free_access_until = private.free_access_until(), updated_at = now()
where id = true;

-- Access-helper change: `enroll_in_program` calls `private.can_access_program_release()`
-- (programs_workouts migration 7). Redefined in full to add the free-access clause alongside the
-- existing entitlement clause; the release-status and join logic are unchanged.
create or replace function private.can_access_program_release(p_user uuid, p_release uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
    from public.program_releases r
    left join public.program_release_entitlements pre on pre.program_release_id = r.id
    where r.id = p_release
      and r.status = 'published'
      and (
        pre.entitlement_id is null
        or private.has_effective_entitlement(p_user, pre.entitlement_id)
        or private.free_access_active()));
$$;

-- `start_workout` (rpc_reconciliation migration 15, S14-D06) re-checks the entitlement inline
-- rather than through `can_access_program_release()`, because its release may be `retired`.
-- Applied migrations are immutable, so the function is redefined here in full again; the only
-- change is the added `and not private.free_access_active()` on the entitlement-required branch.
-- Everything else is byte-for-byte migration 15's body.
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

revoke all on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) to authenticated;

-- Revoke the built-in PUBLIC EXECUTE from the new private functions (per-schema default privileges
-- cannot do this; every migration that creates private functions ends with this sweep, S06-D06).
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
