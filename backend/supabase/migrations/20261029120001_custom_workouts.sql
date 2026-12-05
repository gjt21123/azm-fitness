-- CW1a: user-built custom workouts (RFC-0008 §C and §F, accepted as D-052 with the recommended answers Q-1..Q-15).
--
-- Forward-only; no applied migration is edited. In RFC-0008 §F order:
--   1. `public.custom_library_kind` and `public.custom_library_entries`: the coach-curated allow-list keyed by the
--      stable exercise id (the free_workout_listings pattern). Select-only RLS for `authenticated` (listed rows),
--      nothing for `anon`, no write grant (S04-D03). Written only by private.import_custom_library().
--   2. `public.custom_workouts` and `public.custom_workout_items`: the user's definitions. Owner-only select, owner
--      delete of a definition (items go by the cascade), no insert/update grant: writes go through
--      public.save_custom_workout() (S04-D06). The composite foreign key keeps an item's `user_id` its workout's owner.
--   3. `workout_sessions.workout_release_id` and `session_exercises.workout_item_id` become nullable; two new session
--      columns (`custom_workout_id` with `on delete set null`, `custom_title`) and two checks every existing row
--      satisfies (`not valid`, then `validate`).
--   4. private.snapshot_custom_session_exercises() (the custom snapshot, version 1 shape with `origin: "custom"`)
--      and private.session_json(), which gains `custom_workout_id` and `custom_title`.
--   5. public.save_custom_workout() and public.start_custom_workout(), the thirteenth and fourteenth
--      `security definer` RPCs (P-005 = fourteen).
--   6. public.start_free_workout(), redefined from the body current on main (20261021180001): the replay and the
--      unique-violation branch compare the release with `is distinct from`, so a custom session's id (release null)
--      answers IDEMPOTENCY_PAYLOAD_MISMATCH instead of being returned as a free session (T-246).
--   7. public.export_my_data(), redefined from the body current on main (20261022230001): the `workout_sessions`
--      section left-joins the release and the workout (a custom session no longer vanishes; `workout_title` falls
--      back to `custom_title`), and a new `custom_workouts` section (also accepted in `p_sections`).
--   8. private.import_custom_library(), the reviewed library import (S11-D02/S14-D02 pattern).
--   9. The `private` revoke sweep (S06-D06).
--
-- Rollback/forward fix (RFC-0008 §F): an import with an empty entry list unlists every library entry, so saves and
-- new starts are refused with CUSTOM_EXERCISE_UNAVAILABLE and the feature is off with no schema change; a broken RPC
-- gets a corrective migration (revoke execute or redefine); the nullability is never reverted once a custom session
-- exists (re-adding `not null` would delete user history); dropping the tables deletes user content and needs its own
-- privacy decision, it is never a rollback step.

-- 1. Library allow-list ------------------------------------------------------------------------------------------------
create type public.custom_library_kind as enum ('training', 'warmup', 'stretch');

create table public.custom_library_entries (
  exercise_id uuid primary key references public.exercises (id) on delete restrict,
  library_kind public.custom_library_kind not null,
  default_target_kind public.target_kind not null,
  default_target smallint not null,
  recommended_rank smallint check (recommended_rank is null or recommended_rank >= 1),
  unlisted_at timestamptz,                                                           -- null = listed
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Deferrable so the import can swap two ranks inside one transaction; immediate otherwise.
  constraint custom_library_entries_rank_key unique (recommended_rank) deferrable initially immediate,
  constraint custom_library_entries_target_ck check (
    (default_target_kind = 'reps' and default_target between 1 and 100)
    or (default_target_kind = 'duration' and default_target between 5 and 600))
);

create trigger trg_custom_library_entries_updated_at
  before update on public.custom_library_entries
  for each row execute function private.set_updated_at();

alter table public.custom_library_entries enable row level security;
revoke all on table public.custom_library_entries from public, anon, authenticated;
-- Whole-table select, like free_workout_listings (FW1-D02): P-002 asserts authenticated can select every public
-- table, and no column here is sensitive (CW1a-D01).
grant select on table public.custom_library_entries to authenticated;

create policy custom_library_entries_select_listed on public.custom_library_entries
  for select to authenticated using (unlisted_at is null);

-- 2. Definitions --------------------------------------------------------------------------------------------------------
create table public.custom_workouts (
  id uuid primary key,                                                -- client-generated, the idempotency key
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 50 and name = btrim(name) and name !~ '[[:cntrl:]]'),
  rest_seconds smallint not null check (rest_seconds between 0 and 180),
  revision integer not null default 1 check (revision >= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint custom_workouts_id_user_key unique (id, user_id)
);
create index custom_workouts_user_updated_idx on public.custom_workouts (user_id, updated_at desc);

create trigger trg_custom_workouts_updated_at
  before update on public.custom_workouts
  for each row execute function private.set_updated_at();

create table public.custom_workout_items (
  custom_workout_id uuid not null,
  user_id uuid not null,
  sort_order smallint not null check (sort_order between 1 and 30),
  exercise_id uuid not null references public.exercises (id) on delete restrict,
  target_kind public.target_kind not null,
  target_value smallint not null,
  created_at timestamptz not null default now(),
  primary key (custom_workout_id, sort_order),
  constraint custom_workout_items_workout_fk foreign key (custom_workout_id, user_id)
    references public.custom_workouts (id, user_id) on delete cascade,
  constraint custom_workout_items_target_ck check (
    (target_kind = 'reps' and target_value between 1 and 100)
    or (target_kind = 'duration' and target_value between 5 and 600))
);
create index custom_workout_items_user_idx on public.custom_workout_items (user_id);
create index custom_workout_items_exercise_idx on public.custom_workout_items (exercise_id);

alter table public.custom_workouts enable row level security;
alter table public.custom_workout_items enable row level security;
revoke all on table public.custom_workouts from public, anon, authenticated;
revoke all on table public.custom_workout_items from public, anon, authenticated;
grant select, delete on table public.custom_workouts to authenticated;
grant select on table public.custom_workout_items to authenticated;

create policy custom_workouts_select_own on public.custom_workouts
  for select to authenticated using (user_id = (select auth.uid()));
create policy custom_workouts_delete_own on public.custom_workouts
  for delete to authenticated using (user_id = (select auth.uid()));
create policy custom_workout_items_select_own on public.custom_workout_items
  for select to authenticated using (user_id = (select auth.uid()));

-- 3. Execution tables ---------------------------------------------------------------------------------------------------
alter table public.workout_sessions
  alter column workout_release_id drop not null,
  add column custom_workout_id uuid,
  add column custom_title text check (custom_title is null
    or (char_length(custom_title) between 1 and 50 and custom_title = btrim(custom_title))),
  add constraint workout_sessions_custom_fk foreign key (custom_workout_id)
    references public.custom_workouts (id) on delete set null,
  add constraint workout_sessions_kind_ck check (
    (workout_release_id is not null and custom_title is null and custom_workout_id is null)
    or (workout_release_id is null and custom_title is not null and enrollment_id is null)) not valid;
alter table public.workout_sessions validate constraint workout_sessions_kind_ck;
create index workout_sessions_custom_idx on public.workout_sessions (custom_workout_id);

alter table public.session_exercises
  alter column workout_item_id drop not null,
  add constraint session_exercises_origin_ck check (
    (workout_item_id is null) = (coalesce(prescription ->> 'origin', 'catalog') = 'custom')) not valid;
alter table public.session_exercises validate constraint session_exercises_origin_ck;

-- 4. Snapshot and response helpers ----------------------------------------------------------------------------------------
-- One straight block, one pass, one set per item, in payload order (RFC-0008 §C.4 step 11). The payload has already
-- been validated by start_custom_workout. The version 1 shape (`block`, `item`) with `origin: "custom"`; no
-- `adjustment` (a custom workout has no enrolment level). contracts/backend/custom-snapshot-vectors.v1.json pins it.
create or replace function private.snapshot_custom_session_exercises(p_session uuid, p_rest_seconds smallint, p_items jsonb)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_item jsonb;
  v_index integer;
  v_release uuid;
begin
  for v_item, v_index in select e, o::integer from jsonb_array_elements(p_items) with ordinality as x (e, o) loop
    v_release := (v_item ->> 'exercise_release_id')::uuid;
    insert into public.session_exercises (
      session_id, sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription)
    values (
      p_session, v_index, null, v_release, v_release, null,
      jsonb_build_object(
        'snapshot_version', 1,
        'origin', 'custom',
        'block', jsonb_build_object('sort_order', 1, 'kind', 'straight', 'rounds', 1, 'rest_between_rounds_seconds', 0),
        'item', jsonb_build_object(
          'sort_order', v_index, 'target_kind', v_item ->> 'target_kind', 'target_min', (v_item ->> 'target_value')::integer,
          'target_max', null, 'sets', 1, 'rest_seconds', p_rest_seconds, 'tempo', null)));
  end loop;
end $$;

-- The start response (rpc-workout-runtime): the 20260902190009 body plus `custom_workout_id` and `custom_title`
-- (null for a programme or a free session).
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
    'custom_workout_id', p_session.custom_workout_id,
    'custom_title', p_session.custom_title,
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

-- A definition as save_custom_workout answers it.
create or replace function private.custom_workout_json(p_workout public.custom_workouts, p_replayed boolean)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'custom_workout_id', p_workout.id,
    'revision', p_workout.revision,
    'name', p_workout.name,
    'rest_seconds', p_workout.rest_seconds,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
          'sort_order', i.sort_order, 'exercise_id', i.exercise_id,
          'target_kind', i.target_kind, 'target_value', i.target_value) order by i.sort_order)
      from public.custom_workout_items i
      where i.custom_workout_id = p_workout.id and i.user_id = p_workout.user_id), '[]'::jsonb),
    'updated_at', p_workout.updated_at,
    'replayed', p_replayed);
$$;

-- Validates one item's kind and target (both RPCs). Returns the canonical item or raises INVALID_ARGUMENT with the
-- item's index. p_key names the id key (`exercise_id` for a save, `exercise_release_id` for a start).
create or replace function private.custom_item_canonical(p_item jsonb, p_index integer, p_key text)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_id uuid;
  v_kind text;
  v_value integer;
begin
  if jsonb_typeof(p_item) = 'object' then
    begin
      v_id := (p_item ->> p_key)::uuid;
    exception when invalid_text_representation then
      v_id := null;
    end;
    v_kind := p_item ->> 'target_kind';
    if jsonb_typeof(p_item -> 'target_value') = 'number' and (p_item ->> 'target_value') ~ '^[0-9]{1,4}$' then
      v_value := (p_item ->> 'target_value')::integer;
    end if;
  end if;
  if v_id is null or v_value is null
     or not ((v_kind = 'reps' and v_value between 1 and 100) or (v_kind = 'duration' and v_value between 5 and 600)) then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_items', 'index', p_index));
  end if;
  return jsonb_build_object(p_key, v_id, 'target_kind', v_kind, 'target_value', v_value);
end $$;

-- True when p_name is a valid definition name or custom title after `btrim` (the custom_workouts.name rule).
create or replace function private.custom_name_valid(p_name text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_name is not null and char_length(btrim(p_name)) between 1 and 50 and btrim(p_name) !~ '[[:cntrl:]]';
$$;

-- 5a. save_custom_workout (rpc-custom-workout.v1.md) ---------------------------------------------------------------------
create or replace function public.save_custom_workout(
  p_custom_workout_id uuid,
  p_base_revision integer,
  p_name text,
  p_rest_seconds smallint,
  p_items jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_name text;
  v_items jsonb := '[]'::jsonb;
  v_count integer;
  v_row public.custom_workouts%rowtype;
  v_existing jsonb;
begin
  -- 1-2. Caller and arguments.
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_custom_workout_id is null or p_name is null or p_rest_seconds is null or p_items is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  -- 3. Payload, first failure wins.
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_items'));
  end if;
  if jsonb_array_length(p_items) > 30 then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object('limit', 30, 'received', jsonb_array_length(p_items)));
  end if;
  if not private.custom_name_valid(p_name) then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_name'));
  end if;
  v_name := btrim(p_name);
  if p_rest_seconds not between 0 and 180 then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_rest_seconds'));
  end if;
  for v_index in 0 .. jsonb_array_length(p_items) - 1 loop
    v_items := v_items || jsonb_build_array(private.custom_item_canonical(p_items -> v_index, v_index, 'exercise_id'));
  end loop;
  for v_index in 0 .. jsonb_array_length(v_items) - 1 loop
    if not exists (select 1 from public.custom_library_entries c
                   where c.exercise_id = (v_items -> v_index ->> 'exercise_id')::uuid and c.unlisted_at is null) then
      perform private.api_error('CUSTOM_EXERCISE_UNAVAILABLE', 'PT422', jsonb_build_object(
        'index', v_index, 'exercise_id', v_items -> v_index ->> 'exercise_id', 'reason', 'not_in_library'));
    end if;
  end loop;

  -- 4. One writer per user at a time: the count check below and the lookup cannot interleave with another save.
  perform pg_advisory_xact_lock(hashtext('custom_workouts:' || v_user::text));

  select * into v_row from public.custom_workouts w
  where w.id = p_custom_workout_id and w.user_id = v_user
  for update;

  if found then
    select coalesce(jsonb_agg(jsonb_build_object(
             'exercise_id', i.exercise_id, 'target_kind', i.target_kind, 'target_value', i.target_value) order by i.sort_order), '[]'::jsonb)
    into v_existing
    from public.custom_workout_items i where i.custom_workout_id = v_row.id and i.user_id = v_user;
    if v_row.name = v_name and v_row.rest_seconds = p_rest_seconds and v_existing = v_items then
      return private.custom_workout_json(v_row, true);
    end if;
    if p_base_revision is null then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_row.id));
    end if;
    if v_row.revision <> p_base_revision then
      perform private.api_error('CUSTOM_WORKOUT_CONFLICT', 'PT409', jsonb_build_object('current_revision', v_row.revision));
    end if;
    update public.custom_workouts w
    set name = v_name, rest_seconds = p_rest_seconds, revision = w.revision + 1
    where w.id = v_row.id and w.user_id = v_user
    returning * into v_row;
    delete from public.custom_workout_items i where i.custom_workout_id = v_row.id and i.user_id = v_user;
  else
    -- Another user's id (only possible with a forged id): a mismatch that names nothing (CW1a-D02).
    if exists (select 1 from public.custom_workouts w where w.id = p_custom_workout_id) then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409');
    end if;
    if p_base_revision is not null then
      perform private.api_error('CUSTOM_WORKOUT_NOT_FOUND', 'PT404', jsonb_build_object('custom_workout_id', p_custom_workout_id));
    end if;
    select count(*) into v_count from public.custom_workouts w where w.user_id = v_user;
    if v_count >= 50 then
      perform private.api_error('CUSTOM_WORKOUT_LIMIT_REACHED', 'PT409', jsonb_build_object('limit', 50));
    end if;
    begin
      insert into public.custom_workouts (id, user_id, name, rest_seconds, revision)
      values (p_custom_workout_id, v_user, v_name, p_rest_seconds, 1)
      returning * into v_row;
    exception when unique_violation then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409');
    end;
  end if;

  insert into public.custom_workout_items (custom_workout_id, user_id, sort_order, exercise_id, target_kind, target_value)
  select v_row.id, v_user, o::smallint, (e ->> 'exercise_id')::uuid, (e ->> 'target_kind')::public.target_kind,
         (e ->> 'target_value')::smallint
  from jsonb_array_elements(v_items) with ordinality as x (e, o);

  -- 5. The stored definition.
  return private.custom_workout_json(v_row, false);
end $$;

revoke all on function public.save_custom_workout(uuid, integer, text, smallint, jsonb) from public, anon;
grant execute on function public.save_custom_workout(uuid, integer, text, smallint, jsonb) to authenticated;

-- 5b. start_custom_workout (rpc-workout-runtime.v1.md 1.4.0) -------------------------------------------------------------
create or replace function public.start_custom_workout(
  p_client_session_id uuid,
  p_custom_workout_id uuid,
  p_title text,
  p_rest_seconds smallint,
  p_items jsonb,
  p_started_at timestamptz)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_active public.workout_sessions%rowtype;
  v_items jsonb := '[]'::jsonb;
  v_release public.exercise_releases%rowtype;
  v_entry public.custom_library_entries%rowtype;
  v_definition uuid;
  v_release_id uuid;
begin
  -- 1-2. Caller and arguments.
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_custom_workout_id is null or p_title is null or p_rest_seconds is null
     or p_items is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  -- 3. Idempotent replay on (user_id, client_session_id), whatever the session's status. Only the ordered items are
  --    compared; the definition id is not (it may have been deleted since the first arrival, which stored null).
  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    if v_sess.custom_title is null or not private.custom_session_matches(v_sess.id, p_items) then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    return private.session_json(v_sess, false);
  end if;

  -- 4. The four required consents in force only, not the full onboarding (RFC-0003 Q-5).
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  -- 5. Payload.
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_items'));
  end if;
  if jsonb_array_length(p_items) > 30 then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object('limit', 30, 'received', jsonb_array_length(p_items)));
  end if;
  if not private.custom_name_valid(p_title) then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_title'));
  end if;
  if p_rest_seconds not between 0 and 180 then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_rest_seconds'));
  end if;
  for v_index in 0 .. jsonb_array_length(p_items) - 1 loop
    v_items := v_items || jsonb_build_array(private.custom_item_canonical(p_items -> v_index, v_index, 'exercise_release_id'));
  end loop;

  -- 6. Availability per item. The "started before" clauses keep an offline run that was valid when it started
  --    landing after a retirement or an unlisting (at most 14 days, S04-D19), as start_free_workout step 5 does.
  for v_index in 0 .. jsonb_array_length(v_items) - 1 loop
    v_release_id := (v_items -> v_index ->> 'exercise_release_id')::uuid;
    select * into v_release from public.exercise_releases r where r.id = v_release_id;
    if not found then
      perform private.api_error('CUSTOM_EXERCISE_UNAVAILABLE', 'PT422',
        jsonb_build_object('index', v_index, 'exercise_release_id', v_release_id, 'reason', 'not_found'));
    end if;
    if not (v_release.status = 'published' or (v_release.status = 'retired' and p_started_at < v_release.retired_at)) then
      perform private.api_error('CUSTOM_EXERCISE_UNAVAILABLE', 'PT422',
        jsonb_build_object('index', v_index, 'exercise_release_id', v_release_id, 'reason', 'not_published'));
    end if;
    select * into v_entry from public.custom_library_entries c where c.exercise_id = v_release.exercise_id;
    if not found or (v_entry.unlisted_at is not null and v_entry.unlisted_at <= p_started_at) then
      perform private.api_error('CUSTOM_EXERCISE_UNAVAILABLE', 'PT422',
        jsonb_build_object('index', v_index, 'exercise_release_id', v_release_id, 'reason', 'not_in_library'));
    end if;
  end loop;

  -- 7. No entitlement check (D-044; RFC-0008 Q-9).

  -- 8. One active session of any kind.
  select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end if;

  -- 9. The offline window.
  if p_started_at < now() - interval '14 days' or p_started_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'started_at'));
  end if;

  -- 10. The definition link is kept only when it is the caller's existing row; never an error, never a leak.
  select w.id into v_definition from public.custom_workouts w where w.id = p_custom_workout_id and w.user_id = v_user;

  -- 11. The session and its snapshot.
  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id,
                                         custom_workout_id, custom_title, status, started_at)
    values (v_user, p_client_session_id, null, null, null, v_definition, btrim(p_title), 'active', p_started_at)
    returning * into v_sess;
  exception when unique_violation then
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      if v_sess.custom_title is null or not private.custom_session_matches(v_sess.id, p_items) then
        perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
      end if;
      return private.session_json(v_sess, false);
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  perform private.snapshot_custom_session_exercises(v_sess.id, p_rest_seconds, v_items);

  -- 12. The start_free_workout shape with the release, enrolment and day null and the custom keys set.
  return private.session_json(v_sess, true);
end $$;

revoke all on function public.start_custom_workout(uuid, uuid, text, smallint, jsonb, timestamptz) from public, anon;
grant execute on function public.start_custom_workout(uuid, uuid, text, smallint, jsonb, timestamptz) to authenticated;

-- True when a stored session's ordered (release, kind, target) list equals p_items. Never raises: a malformed
-- p_items simply does not match.
create or replace function private.custom_session_matches(p_session uuid, p_items jsonb)
returns boolean
language plpgsql
stable
set search_path = ''
as $$
declare
  v_stored jsonb;
  v_sent jsonb;
begin
  if jsonb_typeof(p_items) <> 'array' then
    return false;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'exercise_release_id', x.prescribed_exercise_release_id::text,
           'target_kind', x.prescription #>> '{item,target_kind}',
           'target_value', x.prescription #>> '{item,target_min}') order by x.sort_order), '[]'::jsonb)
  into v_stored
  from public.session_exercises x where x.session_id = p_session;
  select coalesce(jsonb_agg(jsonb_build_object(
           'exercise_release_id', lower(e ->> 'exercise_release_id'),
           'target_kind', e ->> 'target_kind',
           'target_value', e ->> 'target_value') order by o), '[]'::jsonb)
  into v_sent
  from jsonb_array_elements(p_items) with ordinality as x (e, o);
  return v_stored = v_sent;
end $$;

-- 6. start_free_workout: `is distinct from` on the release (RFC-0008 §C.4) ---------------------------------------------
-- The 20261021180001 body (current on main; not redefined since), with steps 3 and the unique-violation branch
-- comparing the release null-safely. Every other step, error and detail is unchanged.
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

  -- 3. Idempotent replay on (user_id, client_session_id); a programme or a custom session's id is refused.
  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    if v_sess.enrollment_id is not null or v_sess.workout_release_id is distinct from p_workout_release_id then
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
      if v_sess.enrollment_id is not null or v_sess.workout_release_id is distinct from p_workout_release_id then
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

-- 7. export_my_data: custom sessions and definitions (RFC-0008 §B.6) -----------------------------------------------------
-- The 20261022230001 body (current on main), with the `workout_sessions` joins made left joins, `workout_title`
-- falling back to `custom_title`, and the new `custom_workouts` section (definitions are a preference under
-- `privacy`: exported, kept on withdrawal and reset, deleted with the account). Same signature, so the
-- grants and the owner are kept by `create or replace`.
create or replace function public.export_my_data(
  p_client_request_id uuid,
  p_sections text[] default null,
  p_after_session_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_limits jsonb := private.data_rights_limits();
  v_window interval := make_interval(secs => (private.data_rights_limits() ->> 'window_seconds')::integer);
  v_all_sections constant text[] := array['account', 'profile', 'goals', 'equipment', 'consents',
    'body_measurements', 'entitlements', 'enrollments', 'workout_sessions', 'export_requests', 'custom_workouts'];
  v_paged boolean := p_sections is not null;
  v_sections text[];
  v_page_size integer := (private.data_rights_limits() ->> 'export_session_page_size')::integer;
  v_after_at timestamptz;
  v_count integer;
  v_oldest timestamptz;
  v_locale public.locale_code;
  v_export jsonb;
  v_bytes integer;
begin
  if v_user is null or not exists (select 1 from auth.users u where u.id = v_user) then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_request_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_client_request_id'));
  end if;
  if v_paged and (cardinality(p_sections) = 0 or array_position(p_sections, null) is not null
                  or not p_sections <@ v_all_sections) then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_sections'));
  end if;
  v_sections := case when v_paged then p_sections else v_all_sections end;
  if p_after_session_id is not null then
    if not 'workout_sessions' = any(v_sections) or not v_paged then
      perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_after_session_id'));
    end if;
    -- Another user's session and a missing one answer the same.
    select s.started_at into v_after_at from public.workout_sessions s
    where s.id = p_after_session_id and s.user_id = v_user;
    if v_after_at is null then
      perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_after_session_id'));
    end if;
  end if;

  -- Timestamps in the file are UTC (data-export.v1.md); local to this transaction.
  perform set_config('TimeZone', 'UTC', true);

  -- Rate limit (RFC-0005 §D.5): purge the caller's expired rows; a replayed request id is free, so every
  -- call of one paged export uses the one slot its first call took.
  delete from private.data_export_requests r where r.user_id = v_user and r.requested_at <= now() - v_window;
  if not exists (select 1 from private.data_export_requests r
                 where r.user_id = v_user and r.client_request_id = p_client_request_id) then
    select count(*), min(r.requested_at) into v_count, v_oldest
    from private.data_export_requests r where r.user_id = v_user;
    if v_count >= (v_limits ->> 'exports_per_window')::integer then
      perform private.api_error('RATE_LIMITED', 'PT429', jsonb_build_object('retry_after_seconds',
        greatest(1, ceil(extract(epoch from (v_oldest + v_window - now())))::integer)));
    end if;
    insert into private.data_export_requests (user_id, client_request_id) values (v_user, p_client_request_id)
    on conflict (user_id, client_request_id) do nothing;
  end if;

  select coalesce((select p.locale from public.profiles p where p.user_id = v_user), 'ar') into v_locale;

  -- One statement, so one snapshot per call. A section that was not asked for is not read (its CASE branch
  -- is never evaluated) and its key is removed below.
  with page as (
    select s.id, row_number() over (order by s.started_at, s.id) as rn
    from public.workout_sessions s
    where 'workout_sessions' = any(v_sections) and s.user_id = v_user
      and (p_after_session_id is null or (s.started_at, s.id) > (v_after_at, p_after_session_id))
    order by s.started_at, s.id
    limit case when v_paged then v_page_size + 1 end)
  select jsonb_build_object(
    'format', 'azm-data-export',
    'format_version', 1,
    'generated_at', now(),
    'user_id', v_user,
    'locale', v_locale,
    'account', case when 'account' = any(v_sections) then (
      select jsonb_build_object('id', u.id, 'email', u.email, 'is_anonymous', u.is_anonymous,
        'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at,
        'providers', coalesce((select jsonb_agg(distinct i.provider order by i.provider) from auth.identities i
                               where i.user_id = v_user), '[]'::jsonb))
      from auth.users u where u.id = v_user) end,
    'profile', case when 'profile' = any(v_sections) then (
      select to_jsonb(p) from public.profiles p where p.user_id = v_user) end,
    'goals', case when 'goals' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('code', g.code,
               'name', (select t.name from public.goal_translations t where t.goal_id = g.id
                        order by (t.locale = v_locale) desc, t.locale limit 1),
               'created_at', ug.created_at) order by g.code)
      from public.user_goals ug join public.goals g on g.id = ug.goal_id
      where ug.user_id = v_user), '[]'::jsonb) end,
    'equipment', case when 'equipment' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('code', e.code,
               'name', (select t.name from public.equipment_translations t where t.equipment_id = e.id
                        order by (t.locale = v_locale) desc, t.locale limit 1),
               'created_at', ue.created_at) order by e.code)
      from public.user_equipment ue join public.equipment e on e.id = ue.equipment_id
      where ue.user_id = v_user), '[]'::jsonb) end,
    'consents', case when 'consents' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('consent_id', uc.id, 'document_kind', v.document_kind,
               'locale', v.locale, 'version_label', v.version_label, 'content_sha256', v.content_sha256,
               'source_url', v.source_url, 'accepted_at', uc.accepted_at, 'is_current_version', v.is_current,
               'in_force', private.consent_in_force(uc.id),
               'changes', coalesce((
                 select jsonb_agg(jsonb_build_object('change_id', c.id, 'client_change_id', c.client_change_id,
                          'sequence_number', c.sequence_number, 'change', c.change, 'changed_at', c.changed_at)
                        order by c.sequence_number)
                 from public.user_consent_changes c where c.consent_id = uc.id and c.user_id = v_user), '[]'::jsonb))
             order by uc.accepted_at, uc.id)
      from public.user_consents uc join public.legal_document_versions v on v.id = uc.legal_document_version_id
      where uc.user_id = v_user), '[]'::jsonb) end,
    'body_measurements', case when 'body_measurements' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(b) order by b.measured_at, b.id)
      from public.body_measurements b where b.user_id = v_user), '[]'::jsonb) end,
    -- The grant's source reference column is excluded: it may hold a store purchase token (RFC-0005 §D.2).
    'entitlements', case when 'entitlements' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('grant_id', ug.id, 'entitlement_key', d.key, 'source_type', ug.source_type,
               'valid_from', ug.valid_from, 'valid_until', ug.valid_until, 'revoked_at', ug.revoked_at,
               'revoke_reason', ug.revoke_reason, 'created_at', ug.created_at) order by ug.created_at, ug.id)
      from public.user_entitlement_grants ug join public.entitlement_definitions d on d.id = ug.entitlement_id
      where ug.user_id = v_user), '[]'::jsonb) end,
    'enrollments', case when 'enrollments' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(e) || jsonb_build_object(
               'program_key', pg.slug,
               'program_title', (select t.title from public.program_translations t where t.program_release_id = e.program_release_id
                                 order by (t.locale = v_locale) desc, t.locale limit 1),
               'adjustments', coalesce((
                 select jsonb_agg(to_jsonb(a) order by a.sequence_number)
                 from public.program_enrollment_adjustments a where a.enrollment_id = e.id and a.user_id = v_user), '[]'::jsonb))
             order by e.created_at, e.id)
      from public.program_enrollments e
      join public.program_releases pr on pr.id = e.program_release_id
      join public.programs pg on pg.id = pr.program_id
      where e.user_id = v_user), '[]'::jsonb) end,
    -- Left joins: a custom session has no release (RFC-0008 §B.6); its `workout_key` is null and its title is the
    -- name the user gave it at the start.
    'workout_sessions', case when 'workout_sessions' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(s) || jsonb_build_object(
               'workout_key', w.slug,
               'workout_title', coalesce((select t.title from public.workout_release_translations t where t.workout_release_id = s.workout_release_id
                                          order by (t.locale = v_locale) desc, t.locale limit 1), s.custom_title),
               'feedback', (select to_jsonb(f) from public.session_feedback f where f.session_id = s.id and f.user_id = v_user),
               'exercises', coalesce((
                 select jsonb_agg(to_jsonb(x) || jsonb_build_object(
                          'exercise_key', (select ex.slug from public.exercise_releases er join public.exercises ex on ex.id = er.exercise_id
                                           where er.id = x.exercise_release_id),
                          'exercise_name', (select t.name from public.exercise_translations t where t.exercise_release_id = x.exercise_release_id
                                            order by (t.locale = v_locale) desc, t.locale limit 1),
                          'set_logs', coalesce((
                            select jsonb_agg(to_jsonb(l) order by l.round_number, l.set_number, l.id)
                            from public.set_logs l where l.session_exercise_id = x.id and l.session_id = s.id), '[]'::jsonb))
                        order by x.sort_order)
                 from public.session_exercises x where x.session_id = s.id), '[]'::jsonb))
             order by s.started_at, s.id)
      from page pg
      join public.workout_sessions s on s.id = pg.id
      left join public.workout_releases wr on wr.id = s.workout_release_id
      left join public.workouts w on w.id = wr.workout_id
      where s.user_id = v_user and (not v_paged or pg.rn <= v_page_size)), '[]'::jsonb) end,
    'export_requests', case when 'export_requests' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('client_request_id', r.client_request_id, 'requested_at', r.requested_at)
             order by r.requested_at, r.client_request_id)
      from private.data_export_requests r where r.user_id = v_user), '[]'::jsonb) end,
    -- The user's definitions with their items; the exercise name in the export locale from the exercise's newest
    -- published release (any release when none is published).
    'custom_workouts', case when 'custom_workouts' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('id', cw.id, 'name', cw.name, 'rest_seconds', cw.rest_seconds,
               'revision', cw.revision, 'created_at', cw.created_at, 'updated_at', cw.updated_at,
               'items', coalesce((
                 select jsonb_agg(jsonb_build_object('sort_order', ci.sort_order,
                          'exercise_key', (select ex.slug from public.exercises ex where ex.id = ci.exercise_id),
                          'exercise_name', (select t.name from public.exercise_releases er
                                            join public.exercise_translations t on t.exercise_release_id = er.id
                                            where er.exercise_id = ci.exercise_id
                                            order by (er.status = 'published') desc, er.release_number desc,
                                                     (t.locale = v_locale) desc, t.locale limit 1),
                          'target_kind', ci.target_kind, 'target_value', ci.target_value) order by ci.sort_order)
                 from public.custom_workout_items ci where ci.custom_workout_id = cw.id and ci.user_id = v_user), '[]'::jsonb))
             order by cw.created_at, cw.id)
      from public.custom_workouts cw where cw.user_id = v_user), '[]'::jsonb) end,
    'page', case when v_paged then jsonb_build_object(
      'sections', to_jsonb(array(select x from unnest(v_all_sections) with ordinality as a (x, n)
                                 where x = any(v_sections) order by n)),
      'session_page_size', v_page_size,
      'after_session_id', p_after_session_id,
      'next_after_session_id', (select pg.id from page pg where pg.rn = v_page_size
                                  and exists (select 1 from page p2 where p2.rn > v_page_size))) end)
  into v_export;

  v_export := v_export - array(select x from unnest(v_all_sections) x where not x = any(v_sections));
  if not v_paged then
    v_export := v_export - 'page';
  end if;

  v_bytes := octet_length(v_export::text);
  if v_bytes > (v_limits ->> 'export_limit_bytes')::integer then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object(
      'limit_bytes', (v_limits ->> 'export_limit_bytes')::integer, 'received_bytes', v_bytes));
  end if;
  return v_export;
end $$;

revoke all on function public.export_my_data(uuid, text[], uuid) from public, anon;
grant execute on function public.export_my_data(uuid, text[], uuid) to authenticated;

-- 8. Library import --------------------------------------------------------------------------------------------------------
-- Contract with the payload (rendered by backend/scripts/catalog.mjs from backend/content/custom-library.v1.json into
-- backend/supabase/seed/040_custom_library.sql):
--   manifest: {content_version, change_note, ...}
--   payload:  {entries: [{exercise (slug), library_kind, default_target_kind, default_target, recommended_rank (int|null)}]}
-- Behaviour: preconditions raise and write nothing (trusted role, shape, unique exercises and ranks, targets in range,
-- every exercise has a published release). An entry that matches is `skipped`; a changed or re-listed one is
-- `updated`; a new one is `created`; a listed row absent from the payload is `unlisted` (`unlisted_at = now()` and its
-- rank cleared, never deleted, so start_custom_workout's offline-replay rule keeps working). `p_dry_run` reports
-- without writing.
create or replace function private.import_custom_library(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_entries jsonb;
  v_entry jsonb;
  v_bad text;
  v_exercise uuid;
  v_kind public.custom_library_kind;
  v_target_kind public.target_kind;
  v_target smallint;
  v_rank smallint;
  v_row public.custom_library_entries%rowtype;
  v_seen uuid[] := '{}'::uuid[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unlisted integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object' or jsonb_typeof(p_payload -> 'entries') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with an entries array are required';
  end if;
  v_entries := p_payload -> 'entries';
  if not has_table_privilege(current_user, 'public.custom_library_entries', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write the custom library; run the import as postgres (S04-D02)', current_user;
  end if;

  -- Preconditions.
  select string_agg(coalesce(e ->> 'exercise', '(unnamed)'), ', ') into v_bad
  from (select e from jsonb_array_elements(v_entries) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'exercise', '') = ''
           or coalesce(e ->> 'library_kind', '') not in (select unnest(enum_range(null::public.custom_library_kind))::text)
           or coalesce(e ->> 'default_target_kind', '') not in ('reps', 'duration')
           or coalesce(jsonb_typeof(e -> 'default_target'), 'null') <> 'number'
           or (e ->> 'default_target') !~ '^[0-9]{1,3}$'
           or not ((e ->> 'default_target_kind' = 'reps' and (e ->> 'default_target')::integer between 1 and 100)
                   or (e ->> 'default_target_kind' = 'duration' and (e ->> 'default_target')::integer between 5 and 600))
           or coalesce(jsonb_typeof(e -> 'recommended_rank'), 'null') not in ('number', 'null')
           or (jsonb_typeof(e -> 'recommended_rank') = 'number'
               and ((e ->> 'recommended_rank') !~ '^[0-9]{1,4}$' or (e ->> 'recommended_rank')::integer < 1))) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed library entries: %', v_bad;
  end if;
  select string_agg(s, ', ') into v_bad
  from (select e ->> 'exercise' as s from jsonb_array_elements(v_entries) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate exercise in the library: %', v_bad;
  end if;
  select string_agg(r, ', ') into v_bad
  from (select e ->> 'recommended_rank' as r from jsonb_array_elements(v_entries) e
        where jsonb_typeof(e -> 'recommended_rank') = 'number' group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate recommended_rank in the library: %', v_bad;
  end if;
  select string_agg(e ->> 'exercise', ', ') into v_bad
  from jsonb_array_elements(v_entries) e
  where not exists (
    select 1 from public.exercises x join public.exercise_releases r on r.exercise_id = x.id and r.status = 'published'
    where x.slug = e ->> 'exercise');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published release for exercise: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s entries, content %s', jsonb_array_length(v_entries), coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  -- Swapping two ranks passes through a duplicate; the key is checked at commit instead.
  set constraints public.custom_library_entries_rank_key deferred;

  scope := 'entry';
  for v_entry in select e from jsonb_array_elements(v_entries) e loop
    select x.id into v_exercise from public.exercises x where x.slug = v_entry ->> 'exercise';
    v_seen := v_seen || v_exercise;
    v_kind := (v_entry ->> 'library_kind')::public.custom_library_kind;
    v_target_kind := (v_entry ->> 'default_target_kind')::public.target_kind;
    v_target := (v_entry ->> 'default_target')::smallint;
    v_rank := case when jsonb_typeof(v_entry -> 'recommended_rank') = 'number' then (v_entry ->> 'recommended_rank')::smallint end;
    item := v_entry ->> 'exercise';
    detail := format('%s %s %s rank=%s', v_kind, v_target_kind, v_target, coalesce(v_rank::text, 'none'));

    select * into v_row from public.custom_library_entries c where c.exercise_id = v_exercise;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.custom_library_entries (exercise_id, library_kind, default_target_kind, default_target, recommended_rank)
        values (v_exercise, v_kind, v_target_kind, v_target, v_rank);
      end if;
    elsif v_row.library_kind = v_kind and v_row.default_target_kind = v_target_kind and v_row.default_target = v_target
          and v_row.recommended_rank is not distinct from v_rank and v_row.unlisted_at is null then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.custom_library_entries c
        set library_kind = v_kind, default_target_kind = v_target_kind, default_target = v_target,
            recommended_rank = v_rank, unlisted_at = null
        where c.exercise_id = v_exercise;
      end if;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.custom_library_entries c
    where c.unlisted_at is null and not (c.exercise_id = any (v_seen))
    order by c.exercise_id
  loop
    item := (select x.slug from public.exercises x where x.id = v_row.exercise_id);
    action := 'unlisted';
    detail := 'absent from the payload; unlisted_at = now(), rank cleared, the row is kept';
    v_unlisted := v_unlisted + 1;
    if not p_dry_run then
      update public.custom_library_entries c set unlisted_at = now(), recommended_rank = null
      where c.exercise_id = v_row.exercise_id;
    end if;
    return next;
  end loop;

  set constraints public.custom_library_entries_rank_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('library created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

-- 9. Revoke the built-in PUBLIC EXECUTE from the new private functions (S06-D06).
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
