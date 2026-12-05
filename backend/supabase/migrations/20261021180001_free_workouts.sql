-- FW1: a free workout outside a programme (RFC-0003, accepted as D-036 with the recommended answers 1-9).
--
-- Forward-only; no applied migration is edited. In RFC-0003 §6.1 order:
--   1. `public.workout_focus`, the coarse body-focus enum (answer 7; append-only).
--   2. `public.free_workout_listings`: catalog placement keyed by the stable workout identity, not
--      content (ADR-0003). Select-only RLS for `authenticated`, nothing for `anon`, no write grant
--      (S04-D03). Writes go through private.import_free_workout_listings() only.
--   3. `workout_sessions.enrollment_id`/`program_day_id` become nullable with a both-or-neither
--      check. A session with both null is a free session (answer 1, option (a)).
--   4. private.substitution_map() and private.snapshot_session_exercises(): the substitution
--      validation and the snapshot v1 rows, shared by both start RPCs so a free start and a programme
--      start of the same release produce identical rows (T-161; the S16/S18 drift lesson).
--   5. public.start_workout, redefined from the 20260906090001 body (the body current on main; SE1
--      and SE1b did not redefine it). Step 2 compares with `is distinct from`, so a free session's id
--      replayed through it answers IDEMPOTENCY_PAYLOAD_MISMATCH instead of `created = false` (T-162),
--      and its substitution loop and snapshot insert call the shared helpers. Errors, their order,
--      their details and every other step are unchanged.
--   6. private.completion_json answers `"enrollment": null` for a free session.
--   7. public.start_free_workout, the seventh `security definer` RPC (P-005 = seven).
--   8. private.import_free_workout_listings(), the reviewed listing import (S11-D02/S14-D02 pattern).
--   9. public.metrics_current_streak(), M2 (answer 3): outside every live enrolment's schedule span,
--      three consecutive untrained days break the run. Inside a span RPT-01 is unchanged.
--  10. The `private` revoke sweep (S06-D06).
--
-- Rollback/forward fix (RFC-0003 §6.2): unlisting every listing turns the feature off with no schema
-- change; a broken RPC gets a corrective migration; the nullability is never reverted once a free row
-- exists (re-adding `not null` would delete user history).

-- 1. Focus enum -------------------------------------------------------------------------------------
create type public.workout_focus as enum ('full_body', 'upper_body', 'lower_body', 'core', 'conditioning');

-- 2. Listings -----------------------------------------------------------------------------------------
create table public.free_workout_listings (
  workout_id uuid primary key references public.workouts (id) on delete restrict,
  focus public.workout_focus not null,
  difficulty public.fitness_level not null,
  sort_order smallint not null check (sort_order >= 1),
  entitlement_id uuid references public.entitlement_definitions (id) on delete restrict, -- null = free
  unlisted_at timestamptz,                                                             -- null = listed
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Deferrable so the import can swap two positions inside one transaction; immediate otherwise.
  constraint free_workout_listings_position_key unique (focus, difficulty, sort_order) deferrable initially immediate
);
create index free_workout_listings_entitlement_idx on public.free_workout_listings (entitlement_id);

create trigger trg_free_workout_listings_updated_at
  before update on public.free_workout_listings
  for each row execute function private.set_updated_at();

alter table public.free_workout_listings enable row level security;
revoke all on table public.free_workout_listings from public, anon, authenticated;
-- Whole-table select, like every other catalog table: P-002 asserts authenticated can select every
-- public table, and no column here is sensitive (FW1-D02).
grant select on table public.free_workout_listings to authenticated;

create policy free_workout_listings_select_listed on public.free_workout_listings
  for select to authenticated using (unlisted_at is null);

-- 3. Nullable enrolment/day ------------------------------------------------------------------------------
alter table public.workout_sessions
  alter column enrollment_id drop not null,
  alter column program_day_id drop not null,
  add constraint workout_sessions_plan_ck
    check ((enrollment_id is null) = (program_day_id is null)) not valid;
alter table public.workout_sessions validate constraint workout_sessions_plan_ck;

-- 4. Shared helpers -------------------------------------------------------------------------------------
-- The substitution rules of start_workout step 8 (rpc-workout-runtime 1.0.x), moved verbatim into one
-- function. Returns {"<workout_item_id>": {"release": <exercise_release_id>, "reason": <text>}}.
create or replace function private.substitution_map(p_substitutions jsonb, p_workout_release uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_subs jsonb := coalesce(p_substitutions, '[]'::jsonb);
  v_sub jsonb;
  v_item_id uuid;
  v_alt_exercise uuid;
  v_alt_release uuid;
  v_reason text;
  v_map jsonb := '{}'::jsonb;
begin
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
    where i.id = v_item_id and b.workout_release_id = p_workout_release;
    if v_alt_release is null then
      perform private.api_error('SUBSTITUTION_INVALID', 'PT422',
        jsonb_build_object('index', v_idx, 'reason', 'not_a_published_alternative'));
    end if;
    v_map := v_map || jsonb_build_object(v_item_id::text, jsonb_build_object('release', v_alt_release, 'reason', v_reason));
  end loop;
  return v_map;
end $$;

-- The session_exercises snapshot v1 (S04-D07), moved verbatim from start_workout step 9.
create or replace function private.snapshot_session_exercises(p_session uuid, p_workout_release uuid, p_map jsonb)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_sort integer := 0;
  r record;
begin
  for r in
    select b.sort_order as block_sort_order, b.block_kind, b.rounds, b.rest_between_rounds_seconds,
           i.id as item_id, i.sort_order as item_sort_order, i.exercise_release_id,
           i.target_kind, i.target_min, i.target_max, i.sets, i.rest_seconds, i.tempo
    from public.workout_blocks b
    join public.workout_items i on i.workout_block_id = b.id
    where b.workout_release_id = p_workout_release
    order by b.sort_order, i.sort_order
  loop
    v_sort := v_sort + 1;
    insert into public.session_exercises (
      session_id, sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription)
    values (
      p_session,
      v_sort,
      r.item_id,
      r.exercise_release_id,
      coalesce((p_map -> r.item_id::text ->> 'release')::uuid, r.exercise_release_id),
      case when p_map ? r.item_id::text then p_map -> r.item_id::text ->> 'reason' else null end,
      jsonb_build_object(
        'snapshot_version', 1,
        'block', jsonb_build_object(
          'sort_order', r.block_sort_order, 'kind', r.block_kind, 'rounds', r.rounds,
          'rest_between_rounds_seconds', r.rest_between_rounds_seconds),
        'item', jsonb_build_object(
          'sort_order', r.item_sort_order, 'target_kind', r.target_kind, 'target_min', r.target_min,
          'target_max', r.target_max, 'sets', r.sets, 'rest_seconds', r.rest_seconds, 'tempo', r.tempo)));
  end loop;
end $$;

-- 5. start_workout ------------------------------------------------------------------------------------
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
  v_map jsonb;
  v_key text;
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

  perform private.snapshot_session_exercises(v_sess.id, v_day.workout_release_id, v_map);

  return private.session_json(v_sess, true);
end $$;

revoke all on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) to authenticated;

-- 6. completion_json -------------------------------------------------------------------------------------
-- A free session has no enrolment: answer `"enrollment": null`, not an object of nulls (RFC-0003 §2.2).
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
    'enrollment', case when p_session.enrollment_id is null then null else jsonb_build_object(
      'enrollment_id', p_enrollment.id,
      'status', p_enrollment.status,
      'completed_at', p_enrollment.completed_at) end);
$$;

-- 7. start_free_workout -------------------------------------------------------------------------------------
-- Ordered behaviour: RFC-0003 §2.2 steps 1-11 (contracts/backend/rpc-workout-runtime.v1.md 1.1.0).
create or replace function public.start_free_workout(
  p_client_session_id uuid,
  p_workout_release_id uuid,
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
  v_release public.workout_releases%rowtype;
  v_listing public.free_workout_listings%rowtype;
  v_map jsonb;
  v_key text;
begin
  -- 1-2. Caller and arguments.
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_workout_release_id is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  -- 3. Idempotent replay on (user_id, client_session_id); a programme session's id is refused.
  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    if v_sess.enrollment_id is not null or v_sess.workout_release_id <> p_workout_release_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    return private.session_json(v_sess, false);
  end if;

  -- 4. The four required consents only, not the full onboarding (answer 5).
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  -- 5. Availability. The two "started before" clauses let an offline start that was valid when it
  --    happened land after a retirement or an unlisting (the S14-D06 analogue); a new start is refused.
  select * into v_release from public.workout_releases r where r.id = p_workout_release_id;
  if not found then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404',
      jsonb_build_object('workout_release_id', p_workout_release_id, 'reason', 'not_found'));
  end if;
  if not (v_release.status = 'published' or (v_release.status = 'retired' and p_started_at < v_release.retired_at)) then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404',
      jsonb_build_object('workout_release_id', p_workout_release_id, 'reason', 'not_published'));
  end if;
  select * into v_listing from public.free_workout_listings l where l.workout_id = v_release.workout_id;
  if not found or (v_listing.unlisted_at is not null and v_listing.unlisted_at <= p_started_at) then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404',
      jsonb_build_object('workout_release_id', p_workout_release_id, 'reason', 'not_listed'));
  end if;

  -- 6. Entitlement from the listing, judged at now() (answers 2 and 9), the same helpers and the same
  --    free-access switch as start_workout.
  if v_listing.entitlement_id is not null
     and not private.has_effective_entitlement(v_user, v_listing.entitlement_id)
     and not private.free_access_active() then
    select d.key into v_key from public.entitlement_definitions d where d.id = v_listing.entitlement_id;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('workout_id', v_release.workout_id, 'entitlement_key', v_key));
  end if;

  -- 7. One active session of either kind.
  select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end if;

  -- 8. The offline window.
  if p_started_at < now() - interval '14 days' or p_started_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'started_at'));
  end if;

  -- 9. Substitutions, the same rules as start_workout.
  v_map := private.substitution_map(p_substitutions, p_workout_release_id);

  -- 10. The session and its snapshot.
  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
    values (v_user, p_client_session_id, null, null, p_workout_release_id, 'active', p_started_at)
    returning * into v_sess;
  exception when unique_violation then
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      if v_sess.enrollment_id is not null or v_sess.workout_release_id <> p_workout_release_id then
        perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
      end if;
      return private.session_json(v_sess, false);
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  perform private.snapshot_session_exercises(v_sess.id, p_workout_release_id, v_map);

  -- 11. The same response shape as start_workout, with enrollment_id and program_day_id null.
  return private.session_json(v_sess, true);
end $$;

revoke all on function public.start_free_workout(uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.start_free_workout(uuid, uuid, timestamptz, jsonb) to authenticated;

-- 8. Listing import ---------------------------------------------------------------------------------------
-- Contract with the payload (rendered by backend/scripts/programs.mjs from
-- backend/content/free-workouts.v1.json into backend/supabase/seed/030_free_workout_listings.sql):
--   manifest: {content_version, change_note, ...}
--   payload:  {listings: [{workout (slug), focus, difficulty, sort_order, entitlement (key|null)}]}
-- Behaviour: preconditions raise and write nothing (trusted role, shape, unique slugs and positions,
-- every workout has a published release, known enum values, an active entitlement key). A listing
-- that matches is `skipped`; a changed or re-listed one is `updated`; a new one is `created`; a
-- listed row absent from the payload is `unlisted` (`unlisted_at = now()`, never deleted, so the
-- step-5 offline-replay rule keeps working). `p_dry_run` reports without writing.
create or replace function private.import_free_workout_listings(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_listings jsonb;
  v_entry jsonb;
  v_bad text;
  v_workout uuid;
  v_entitlement uuid;
  v_focus public.workout_focus;
  v_difficulty public.fitness_level;
  v_sort smallint;
  v_row public.free_workout_listings%rowtype;
  v_seen uuid[] := '{}'::uuid[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unlisted integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object' or jsonb_typeof(p_payload -> 'listings') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with a listings array are required';
  end if;
  v_listings := p_payload -> 'listings';
  if not has_table_privilege(current_user, 'public.free_workout_listings', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write listings; run the import as postgres (S04-D02)', current_user;
  end if;

  -- Preconditions.
  select string_agg(coalesce(e ->> 'workout', '(unnamed)'), ', ') into v_bad
  from (select e from jsonb_array_elements(v_listings) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'workout', '') = ''
           or coalesce(e ->> 'focus', '') not in (select unnest(enum_range(null::public.workout_focus))::text)
           or coalesce(e ->> 'difficulty', '') not in (select unnest(enum_range(null::public.fitness_level))::text)
           or jsonb_typeof(e -> 'sort_order') <> 'number'
           or (e ->> 'sort_order') !~ '^[0-9]{1,4}$'
           or (e ->> 'sort_order')::integer < 1
           or (e ? 'entitlement' and jsonb_typeof(e -> 'entitlement') not in ('string', 'null'))) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed listing entries: %', v_bad;
  end if;
  select string_agg(w, ', ') into v_bad
  from (select e ->> 'workout' as w from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate workout in listings: %', v_bad;
  end if;
  select string_agg(p, ', ') into v_bad
  from (select concat_ws('/', e ->> 'focus', e ->> 'difficulty', e ->> 'sort_order') as p
        from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate position in listings: %', v_bad;
  end if;
  select string_agg(e ->> 'workout', ', ') into v_bad
  from jsonb_array_elements(v_listings) e
  where not exists (
    select 1 from public.workouts w join public.workout_releases r on r.workout_id = w.id and r.status = 'published'
    where w.slug = e ->> 'workout');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published release for workout: %', v_bad;
  end if;
  select string_agg(e ->> 'entitlement', ', ') into v_bad
  from jsonb_array_elements(v_listings) e
  where jsonb_typeof(e -> 'entitlement') = 'string'
    and not exists (select 1 from public.entitlement_definitions d where d.key = e ->> 'entitlement' and d.is_active);
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: unknown or inactive entitlement key: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s listings, content %s', jsonb_array_length(v_listings), coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  -- Swapping two positions passes through a duplicate; the key is checked at commit instead.
  set constraints public.free_workout_listings_position_key deferred;

  scope := 'listing';
  for v_entry in select e from jsonb_array_elements(v_listings) e loop
    select w.id into v_workout from public.workouts w where w.slug = v_entry ->> 'workout';
    v_seen := v_seen || v_workout;
    v_focus := (v_entry ->> 'focus')::public.workout_focus;
    v_difficulty := (v_entry ->> 'difficulty')::public.fitness_level;
    v_sort := (v_entry ->> 'sort_order')::smallint;
    v_entitlement := null;
    if jsonb_typeof(v_entry -> 'entitlement') = 'string' then
      select d.id into v_entitlement from public.entitlement_definitions d where d.key = v_entry ->> 'entitlement';
    end if;
    item := v_entry ->> 'workout';
    detail := format('%s/%s #%s %s', v_focus, v_difficulty, v_sort, coalesce(v_entry ->> 'entitlement', 'free'));

    select * into v_row from public.free_workout_listings l where l.workout_id = v_workout;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order, entitlement_id)
        values (v_workout, v_focus, v_difficulty, v_sort, v_entitlement);
      end if;
    elsif v_row.focus = v_focus and v_row.difficulty = v_difficulty and v_row.sort_order = v_sort
          and v_row.entitlement_id is not distinct from v_entitlement and v_row.unlisted_at is null then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.free_workout_listings l
        set focus = v_focus, difficulty = v_difficulty, sort_order = v_sort, entitlement_id = v_entitlement, unlisted_at = null
        where l.workout_id = v_workout;
      end if;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.free_workout_listings l
    where l.unlisted_at is null and not (l.workout_id = any (v_seen))
    order by l.focus, l.difficulty, l.sort_order
  loop
    item := (select w.slug from public.workouts w where w.id = v_row.workout_id);
    action := 'unlisted';
    detail := 'absent from the payload; unlisted_at = now(), the row is kept';
    v_unlisted := v_unlisted + 1;
    if not p_dry_run then
      update public.free_workout_listings l set unlisted_at = now() where l.workout_id = v_row.workout_id;
    end if;
    return next;
  end loop;

  set constraints public.free_workout_listings_position_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('listings created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

-- 9. metrics_current_streak, M2 ------------------------------------------------------------------------------
-- Built from the 20260906090004 body; the only change is v_gap_break. A day is *covered* when some
-- enrolment of the caller has started_on <= d <= least(the local date it ended, started_on + its last
-- schedule offset). Outside coverage, three consecutive untrained days break the run, so two rest
-- days in a row are allowed (the longest rest gap of every launch programme, RFC-0003 §2.4). Inside
-- coverage RPT-01 holds: a scheduled miss breaks the run, a rest day neither counts nor breaks.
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
  v_gap_break date;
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

  -- FW1 (RFC-0003 M2): the latest day g before today such that g, g-1 and g-2 are all outside every
  -- live enrolment's schedule span and none of them was trained. The window starts at v_start + 2,
  -- so a day before the caller's history never counts as an untrained day.
  select max(g.day::date) into v_gap_break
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
                  from public.program_days pd where pd.program_release_id = e.program_release_id), 0))));
  v_break := greatest(v_break, v_gap_break);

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

-- 10. Revoke the built-in PUBLIC EXECUTE from the new private functions (S06-D06).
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
