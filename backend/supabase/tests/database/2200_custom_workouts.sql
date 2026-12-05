-- Covers: T-238 to T-255 (CW1a, RFC-0008 §G / D-052; docs/architecture/ACCESS_MATRIX.md). User-built custom
-- workouts: the library allow-list, the definitions and their RLS, save_custom_workout (idempotency, revision,
-- limits), start_custom_workout (snapshot, replay, availability, consents, one active session, window), completion,
-- metrics, the execution checks, export, the destruction and deletion paths, the invariants and the library import.
-- Every user is created inside its own test, so runtests()'s per-test rollback removes it. It needs the library
-- seed `seed/040_custom_library.sql`. T-245 embeds contracts/backend/custom-snapshot-vectors.v1.json between the
-- $fixture$ markers; `node backend/supabase/tests/check-vectors.mjs` proves the copy equal.
-- Uses tests.onboard_user()/as_user()/as_anon()/as_postgres() (000), tests.create_guest()/onboard_guest()/as_guest()
-- (1100), tests.fb_error()/fb_enrollment() (1500), tests.ad_owned_tables()/ad_token() (1600),
-- tests.cu_as_no_subject() (1700), tests.dr_change()/dr_export()/dr_reset_token() (1900) and tests.bs_read() (2100).

-- Helpers ----------------------------------------------------------------------------------------------------------
create or replace function tests.cw_exercise(p_slug text) returns uuid language sql stable as $$
  select e.id from public.exercises e where e.slug = p_slug;
$$;

-- The exercise's current published release (what the device sends as exercise_release_id).
create or replace function tests.cw_release(p_slug text) returns uuid language sql stable as $$
  select r.id from public.exercise_releases r join public.exercises e on e.id = r.exercise_id
  where e.slug = p_slug and r.status = 'published' order by r.release_number desc limit 1;
$$;

-- A save payload item and a start payload item by slug.
create or replace function tests.cw_item(p_slug text, p_kind text, p_value integer) returns jsonb language sql stable as $$
  select jsonb_build_object('exercise_id', tests.cw_exercise(p_slug), 'target_kind', p_kind, 'target_value', p_value);
$$;
create or replace function tests.cw_ritem(p_slug text, p_kind text, p_value integer) returns jsonb language sql stable as $$
  select jsonb_build_object('exercise_release_id', tests.cw_release(p_slug), 'target_kind', p_kind, 'target_value', p_value);
$$;

-- The default three-item definition and its start payload.
create or replace function tests.cw_items3() returns jsonb language sql stable as $$
  select jsonb_build_array(tests.cw_item('jumping-jack', 'duration', 30), tests.cw_item('bodyweight-squat', 'reps', 12),
                           tests.cw_item('plank', 'duration', 20));
$$;
create or replace function tests.cw_ritems3() returns jsonb language sql stable as $$
  select jsonb_build_array(tests.cw_ritem('jumping-jack', 'duration', 30), tests.cw_ritem('bodyweight-squat', 'reps', 12),
                           tests.cw_ritem('plank', 'duration', 20));
$$;

-- As p_user: save_custom_workout, back to postgres.
create or replace function tests.cw_save(p_user uuid, p_id uuid, p_base integer, p_name text, p_rest integer, p_items jsonb)
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.save_custom_workout(p_id, p_base, p_name, p_rest::smallint, p_items);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: start_custom_workout, back to postgres.
create or replace function tests.cw_start(p_user uuid, p_cid uuid, p_def uuid, p_title text, p_rest integer, p_items jsonb,
  p_started_at timestamptz default now() - interval '30 minutes')
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.start_custom_workout(p_cid, p_def, p_title, p_rest::smallint, p_items, p_started_at);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: the error a statement raises ({sqlstate, code, detail}), or null; back to postgres.
create or replace function tests.cw_err(p_user uuid, p_sql text) returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := tests.fb_error(p_sql);
  perform tests.as_postgres();
  return v_res;
end $$;

-- SQL text of a save / start call, for tests.cw_err().
create or replace function tests.cw_save_sql(p_id uuid, p_base integer, p_name text, p_rest integer, p_items jsonb)
returns text language sql immutable as $$
  select format('select public.save_custom_workout(%L::uuid, %s, %L, %s::smallint, %L::jsonb)',
                p_id, coalesce(p_base::text, 'null'), p_name, coalesce(p_rest::text, 'null'), p_items);
$$;
create or replace function tests.cw_start_sql(p_cid uuid, p_def uuid, p_title text, p_rest integer, p_items jsonb,
  p_started_at timestamptz default now() - interval '30 minutes')
returns text language sql immutable as $$
  select format('select public.start_custom_workout(%L::uuid, %L::uuid, %L, %s::smallint, %L::jsonb, %L::timestamptz)',
                p_cid, p_def, p_title, coalesce(p_rest::text, 'null'), p_items, p_started_at);
$$;

-- As p_user: a custom workout started at noon (Asia/Riyadh) of p_day, or 25 minutes ago when that noon is not yet
-- past, one set logged and completed 20 minutes later. Returns the client session id.
create or replace function tests.cw_session_on(p_user uuid, p_day date) returns uuid language plpgsql as $$
declare
  v_cid uuid := gen_random_uuid();
  v_at timestamptz := least((p_day::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', now() - interval '25 minutes');
  v_res jsonb;
begin
  v_res := tests.cw_start(p_user, v_cid, gen_random_uuid(), 'Day ' || p_day::text, 20, tests.cw_ritems3(), v_at);
  perform tests.as_user(p_user);
  perform public.record_set_logs(v_cid, jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(),
    'session_exercise_id', v_res -> 'exercises' -> 0 ->> 'session_exercise_id', 'set_number', 1,
    'completion_state', 'completed', 'duration_seconds', 30, 'performed_at', v_at + interval '1 minute')));
  perform public.complete_workout(v_cid, v_at + interval '20 minutes', 600);
  perform tests.as_postgres();
  return v_cid;
end $$;

-- T-238: the library is select-only and hides unlisted rows ----------------------------------------------------------
create or replace function tests.test_t238_custom_library_rls() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_a);
  -- CNT3b (RFC-0009 §C.3): the library payload's count, from 001_content_counts.sql (rendered with seed/040).
  return next is((select count(*) from public.custom_library_entries where unlisted_at is null), tests.expected_library_entries(),
    format('T-238 the seeded library lists the payload''s %s entries (kettlebell-swing excluded)', tests.expected_library_entries()));
  return next is((select count(*) from public.custom_library_entries where exercise_id = tests.cw_exercise('kettlebell-swing')), 0::bigint,
    'T-238 kettlebell-swing is not in the library (RFC-0008 §B.5, Q-4)');
  update public.custom_library_entries set unlisted_at = now() where exercise_id = tests.cw_exercise('push-up');

  perform tests.as_user(v_a);
  return next is((select count(*) from public.custom_library_entries), tests.expected_library_entries() - 1, 'T-238 A reads the listed rows only');
  return next is((select count(*) from public.custom_library_entries where exercise_id = tests.cw_exercise('push-up')), 0::bigint,
    'T-238 A cannot read an unlisted row');
  return next throws_ok(format($q$insert into public.custom_library_entries (exercise_id, library_kind, default_target_kind, default_target)
                                  values (%L, 'training', 'reps', 10)$q$, tests.cw_exercise('kettlebell-swing')),
    '42501', null, 'T-238 A cannot insert a library row');
  return next throws_ok($q$update public.custom_library_entries set default_target = 11$q$, '42501', null, 'T-238 A cannot update a library row');
  return next throws_ok($q$delete from public.custom_library_entries$q$, '42501', null, 'T-238 A cannot delete a library row');
  perform tests.as_anon();
  return next throws_ok($q$select count(*) from public.custom_library_entries$q$, '42501', null, 'T-238 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-239: definitions are owner-only; no direct insert or update ------------------------------------------------------
create or replace function tests.test_t239_custom_workouts_rls() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_wa uuid := gen_random_uuid();
  v_wb uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.cw_save(v_a, v_wa, null, 'A workout', 20, tests.cw_items3());
  perform tests.cw_save(v_b, v_wb, null, 'B workout', 20, tests.cw_items3());

  perform tests.as_user(v_a);
  return next is((select string_agg(id::text, ',') from public.custom_workouts), v_wa::text, 'T-239 A reads exactly its own definition');
  return next is((select count(*) from public.custom_workout_items), 3::bigint, 'T-239 A reads exactly its own three items');
  perform tests.as_user(v_b);
  return next is((select count(*) from public.custom_workouts where id = v_wa), 0::bigint, 'T-239 B cannot read A''s definition');
  return next is((select count(*) from public.custom_workout_items where custom_workout_id = v_wa), 0::bigint, 'T-239 B cannot read A''s items');
  perform tests.as_user(v_a);
  return next throws_ok(format($q$insert into public.custom_workouts (id, user_id, name, rest_seconds) values (gen_random_uuid(), %L, 'x', 0)$q$, v_a),
    '42501', null, 'T-239 A cannot insert a definition directly');
  return next throws_ok(format($q$insert into public.custom_workout_items (custom_workout_id, user_id, sort_order, exercise_id, target_kind, target_value)
                                  values (%L, %L, 9, %L, 'reps', 10)$q$, v_wa, v_a, tests.cw_exercise('push-up')),
    '42501', null, 'T-239 A cannot insert an item directly');
  return next throws_ok($q$update public.custom_workouts set name = 'renamed'$q$, '42501', null, 'T-239 A cannot update a definition directly');
  return next throws_ok($q$update public.custom_workout_items set target_value = 11$q$, '42501', null, 'T-239 A cannot update an item directly');
  return next throws_ok($q$delete from public.custom_workout_items$q$, '42501', null, 'T-239 A cannot delete an item directly');
  perform tests.as_anon();
  return next throws_ok($q$select count(*) from public.custom_workouts$q$, '42501', null, 'T-239 anon cannot read definitions');
  return next throws_ok($q$select count(*) from public.custom_workout_items$q$, '42501', null, 'T-239 anon cannot read items');
  perform tests.as_postgres();
end $$;

-- T-240: delete own definition (idempotent); another user's delete is a no-op ----------------------------------------
create or replace function tests.test_t240_custom_workout_delete() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_w1 uuid := gen_random_uuid();
  v_w2 uuid := gen_random_uuid();
  v_n integer;
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.cw_save(v_a, v_w1, null, 'First', 20, tests.cw_items3());
  perform tests.cw_save(v_a, v_w2, null, 'Second', 20, tests.cw_items3());

  perform tests.as_user(v_b);
  delete from public.custom_workouts where id = v_w2;
  get diagnostics v_n = row_count;
  return next is(v_n, 0, 'T-240 B deletes zero rows of A''s');
  perform tests.as_user(v_a);
  delete from public.custom_workouts where id = v_w1;
  get diagnostics v_n = row_count;
  return next is(v_n, 1, 'T-240 A deletes its definition: one row');
  delete from public.custom_workouts where id = v_w1;
  get diagnostics v_n = row_count;
  return next is(v_n, 0, 'T-240 a second delete deletes zero rows (idempotent)');
  perform tests.as_postgres();
  return next is((select count(*) from public.custom_workout_items where custom_workout_id = v_w1), 0::bigint, 'T-240 its items went by the cascade');
  return next is((select count(*) from public.custom_workouts where id = v_w2), 1::bigint, 'T-240 A''s other definition is intact');
  return next is((select count(*) from public.custom_workout_items where custom_workout_id = v_w2), 3::bigint, 'T-240 with its items');
end $$;

-- T-241: create, replay, same id with other content ------------------------------------------------------------------
create or replace function tests.test_t241_save_create_and_replay() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_w uuid := gen_random_uuid();
  v_res jsonb;
  v_rep jsonb;
begin
  perform tests.onboard_user(v_a);
  v_res := tests.cw_save(v_a, v_w, null, '  Morning set  ', 20, tests.cw_items3());
  return next is(v_res ->> 'custom_workout_id', v_w::text, 'T-241 the client id is the definition id');
  return next is((v_res ->> 'revision')::int, 1, 'T-241 revision 1');
  return next is(v_res ->> 'name', 'Morning set', 'T-241 the name is stored trimmed');
  return next is((v_res ->> 'rest_seconds')::int, 20, 'T-241 rest stored');
  return next is(v_res -> 'replayed', 'false'::jsonb, 'T-241 replayed = false on create');
  return next is((select string_agg(format('%s:%s:%s:%s', i ->> 'sort_order', (select slug from public.exercises where id = (i ->> 'exercise_id')::uuid),
                                           i ->> 'target_kind', i ->> 'target_value'), ',' order by (i ->> 'sort_order')::int)
                  from jsonb_array_elements(v_res -> 'items') i),
    '1:jumping-jack:duration:30,2:bodyweight-squat:reps:12,3:plank:duration:20', 'T-241 the items in payload order');
  return next is((select string_agg(format('%s:%s', sort_order, target_value), ',' order by sort_order) from public.custom_workout_items
                  where custom_workout_id = v_w and user_id = v_a), '1:30,2:12,3:20', 'T-241 the stored rows match');
  return next ok(v_res ?& array['custom_workout_id', 'revision', 'name', 'rest_seconds', 'items', 'updated_at', 'replayed'],
    'T-241 the response has the contract keys');

  v_rep := tests.cw_save(v_a, v_w, null, 'Morning set', 20, tests.cw_items3());
  return next is(v_rep -> 'replayed', 'true'::jsonb, 'T-241 the same call again is a replay');
  return next is((v_rep ->> 'revision')::int, 1, 'T-241 the replay keeps revision 1');
  return next is(v_rep - 'replayed', v_res - 'replayed', 'T-241 the replay answers the stored definition');
  return next is((select count(*) from public.custom_workouts where user_id = v_a), 1::bigint, 'T-241 still one definition');

  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'Morning set', 30, tests.cw_items3())),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'detail', jsonb_build_object('existing_id', v_w)),
    'T-241 the same id with other content and no base revision is IDEMPOTENCY_PAYLOAD_MISMATCH with existing_id');
end $$;

-- T-242: update with a base revision; replay; stale base; deleted id; another user's id -------------------------------
create or replace function tests.test_t242_save_update_and_conflicts() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_w uuid := gen_random_uuid();
  v_new jsonb := jsonb_build_array(tests.cw_item('plank', 'duration', 45), tests.cw_item('jumping-jack', 'duration', 30));
  v_res jsonb;
  v_before jsonb;
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.cw_save(v_a, v_w, null, 'Edit me', 20, tests.cw_items3());

  v_res := tests.cw_save(v_a, v_w, 1, 'Edited', 15, v_new);
  return next is((v_res ->> 'revision')::int, 2, 'T-242 an update on base 1 answers revision 2');
  return next is(v_res -> 'replayed', 'false'::jsonb, 'T-242 not a replay');
  return next is((select string_agg(format('%s:%s:%s', sort_order, target_kind, target_value), ',' order by sort_order)
                  from public.custom_workout_items where custom_workout_id = v_w),
    '1:duration:45,2:duration:30', 'T-242 the items are replaced (reordered, a target changed, one removed)');
  return next is((select name || '/' || rest_seconds || '/' || revision from public.custom_workouts where id = v_w), 'Edited/15/2',
    'T-242 name, rest and revision updated');

  v_res := tests.cw_save(v_a, v_w, 1, 'Edited', 15, v_new);
  return next is(v_res -> 'replayed', 'true'::jsonb, 'T-242 a retry of the applied update (still base 1) is a replay');
  return next is((v_res ->> 'revision')::int, 2, 'T-242 at revision 2');

  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, 1, 'Other phone', 15, v_new)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'CUSTOM_WORKOUT_CONFLICT', 'detail', jsonb_build_object('current_revision', 2)),
    'T-242 a stale base revision is CUSTOM_WORKOUT_CONFLICT with current_revision');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(gen_random_uuid(), 1, 'Gone', 15, v_new)) - 'detail',
    '{"sqlstate": "PT404", "code": "CUSTOM_WORKOUT_NOT_FOUND"}'::jsonb, 'T-242 a base revision for a missing (deleted) id is CUSTOM_WORKOUT_NOT_FOUND');

  v_before := (select to_jsonb(w) from public.custom_workouts w where w.id = v_w);
  return next is(tests.cw_err(v_b, tests.cw_save_sql(v_w, null, 'Hijack', 15, v_new)),
    '{"sqlstate": "PT409", "code": "IDEMPOTENCY_PAYLOAD_MISMATCH", "detail": {}}'::jsonb,
    'T-242 B creating with A''s id is IDEMPOTENCY_PAYLOAD_MISMATCH without existing_id');
  return next is(tests.cw_err(v_b, tests.cw_save_sql(v_w, 2, 'Hijack', 15, v_new)),
    '{"sqlstate": "PT409", "code": "IDEMPOTENCY_PAYLOAD_MISMATCH", "detail": {}}'::jsonb,
    'T-242 B updating A''s id is the same mismatch (no CUSTOM_WORKOUT_NOT_FOUND, no detail)');
  return next is((select to_jsonb(w) from public.custom_workouts w where w.id = v_w), v_before, 'T-242 A''s row is unchanged');
  return next is((select count(*) from public.custom_workouts where user_id = v_b), 0::bigint, 'T-242 B owns nothing');
end $$;

-- T-243: payload validation ----------------------------------------------------------------------------------------
create or replace function tests.test_t243_save_validation() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_w uuid := gen_random_uuid();
  v_ok jsonb := tests.cw_items3();
  v_31 jsonb := (select jsonb_agg(tests.cw_item('plank', 'duration', 20)) from generate_series(1, 31));
  c record;
begin
  perform tests.onboard_user(v_a);
  for c in select * from (values
      ('', 'p_name', 'an empty name'),
      ('   ', 'p_name', 'a blank name'),
      (repeat('a', 51), 'p_name', 'a 51-character name'),
      ('a' || chr(9) || 'b', 'p_name', 'a control character')) as t (name, field, label) loop
    return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, c.name, 20, v_ok)),
      jsonb_build_object('sqlstate', 'PT422', 'code', 'INVALID_ARGUMENT', 'detail', jsonb_build_object('field', c.field)),
      'T-243 INVALID_ARGUMENT p_name for ' || c.label);
  end loop;
  return next is(tests.cw_save(v_a, gen_random_uuid(), null, repeat('ب', 50), 20, v_ok) ->> 'name', repeat('ب', 50),
    'T-243 a 50-character Arabic name is accepted');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', 181, v_ok)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_rest_seconds"}}'::jsonb, 'T-243 rest 181');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', -1, v_ok)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_rest_seconds"}}'::jsonb, 'T-243 rest -1');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', 20, '[]'::jsonb)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_items"}}'::jsonb, 'T-243 empty items');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', 20, '{}'::jsonb)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_items"}}'::jsonb, 'T-243 items not an array');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, '', 20, v_31)),
    '{"sqlstate": "PT413", "code": "PAYLOAD_TOO_LARGE", "detail": {"limit": 30, "received": 31}}'::jsonb,
    'T-243 31 items is PAYLOAD_TOO_LARGE (before the name check: first failure wins)');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, null, 20, v_ok)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "required_parameters"}}'::jsonb, 'T-243 a null name');
  for c in select * from (values
      (tests.cw_item('push-up', 'reps', 0), 'reps 0'),
      (tests.cw_item('push-up', 'reps', 101), 'reps 101'),
      (tests.cw_item('plank', 'duration', 4), 'seconds 4'),
      (tests.cw_item('plank', 'duration', 601), 'seconds 601'),
      (tests.cw_item('plank', 'distance', 100), 'distance'),
      (tests.cw_item('plank', 'weight', 10), 'an unknown kind'),
      (tests.cw_item('plank', 'reps', 10) - 'target_value', 'a missing target'),
      (jsonb_build_object('exercise_id', 'not-a-uuid', 'target_kind', 'reps', 'target_value', 10), 'a malformed id'),
      (jsonb_build_object('exercise_id', tests.cw_exercise('plank'), 'target_kind', 'reps', 'target_value', 10.5), 'a fractional target')) as t (item, label) loop
    return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', 20, jsonb_build_array(tests.cw_item('push-up', 'reps', 10), c.item))),
      '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_items", "index": 1}}'::jsonb,
      'T-243 INVALID_ARGUMENT p_items index 1 for ' || c.label);
  end loop;
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', 20,
                   jsonb_build_array(tests.cw_item('push-up', 'reps', 10), tests.cw_item('kettlebell-swing', 'reps', 10)))),
    jsonb_build_object('sqlstate', 'PT422', 'code', 'CUSTOM_EXERCISE_UNAVAILABLE', 'detail',
      jsonb_build_object('index', 1, 'exercise_id', tests.cw_exercise('kettlebell-swing'), 'reason', 'not_in_library')),
    'T-243 an excluded exercise is CUSTOM_EXERCISE_UNAVAILABLE not_in_library with its index');
  update public.custom_library_entries set unlisted_at = now() where exercise_id = tests.cw_exercise('push-up');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_w, null, 'x', 20, jsonb_build_array(tests.cw_item('push-up', 'reps', 10)))),
    jsonb_build_object('sqlstate', 'PT422', 'code', 'CUSTOM_EXERCISE_UNAVAILABLE', 'detail',
      jsonb_build_object('index', 0, 'exercise_id', tests.cw_exercise('push-up'), 'reason', 'not_in_library')),
    'T-243 an unlisted exercise is CUSTOM_EXERCISE_UNAVAILABLE not_in_library');
  return next is((select count(*) from public.custom_workouts where id = v_w), 0::bigint, 'T-243 nothing was written for a refused save');

  perform tests.cu_as_no_subject();
  return next is(tests.fb_error(tests.cw_save_sql(v_w, null, 'x', 20, v_ok)) ->> 'code', 'AUTH_REQUIRED', 'T-243 no subject is AUTH_REQUIRED');
  perform tests.as_anon();
  return next is(tests.fb_error(tests.cw_save_sql(v_w, null, 'x', 20, v_ok)) ->> 'sqlstate', '42501', 'T-243 anon cannot execute it');
  perform tests.as_postgres();
end $$;

-- T-244: the 50-definition limit ----------------------------------------------------------------------------------------
create or replace function tests.test_t244_save_limit() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_last uuid := gen_random_uuid();
  v_src text := (select p.prosrc from pg_proc p where p.oid = 'public.save_custom_workout(uuid, integer, text, smallint, jsonb)'::regprocedure);
begin
  perform tests.onboard_user(v_a);
  insert into public.custom_workouts (id, user_id, name, rest_seconds)
  select gen_random_uuid(), v_a, 'Bulk ' || n, 20 from generate_series(1, 49) n;
  return next is(tests.cw_save(v_a, v_last, null, 'Fiftieth', 20, tests.cw_items3()) ->> 'revision', '1', 'T-244 the 50th create succeeds');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(gen_random_uuid(), null, 'Fifty-first', 20, tests.cw_items3())) - 'sqlstate',
    '{"code": "CUSTOM_WORKOUT_LIMIT_REACHED", "detail": {"limit": 50}}'::jsonb, 'T-244 the 51st create is CUSTOM_WORKOUT_LIMIT_REACHED (limit 50)');
  return next is(tests.cw_save(v_a, v_last, 1, 'Fiftieth renamed', 20, tests.cw_items3()) ->> 'revision', '2', 'T-244 an update at 50 succeeds');
  return next is(tests.cw_err(v_a, tests.cw_save_sql(v_last, null, 'Fiftieth', 20, tests.cw_items3())) ->> 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH',
    'T-244 (control) a stale create retry of the updated definition is refused, not counted');
  return next is((select count(*) from public.custom_workouts where user_id = v_a), 50::bigint, 'T-244 exactly 50 definitions');
  delete from public.custom_workouts where id = v_last;
  return next is(tests.cw_save(v_a, gen_random_uuid(), null, 'After a delete', 20, tests.cw_items3()) ->> 'revision', '1',
    'T-244 a create after one delete succeeds');
  return next ok(position('pg_advisory_xact_lock' in v_src) > 0
                 and position('pg_advisory_xact_lock' in v_src) < position('count(*)' in v_src),
    'T-244 the per-user advisory lock is taken before the count, so two parallel creates at 49 cannot both pass (the live run proves it)');
end $$;

-- T-245: start_custom_workout happy path and the shared snapshot vectors --------------------------------------------
create or replace function tests.test_t245_start_custom_snapshot() returns setof text language plpgsql as $$
declare
  v_fixture jsonb := $fixture$
{
  "fixture": "custom-snapshot-vectors",
  "version": "1.0.0",
  "contract": "rpc-workout-runtime.v1.md 1.4.0 (start_custom_workout step 11)",
  "rule": "One straight block (sort_order 1, rounds 1, no rest between rounds); one session_exercises row per item in payload order; sort_order = index + 1; workout_item_id and substitution_reason null; prescribed_exercise_release_id = exercise_release_id = the item release; prescription = snapshot_version 1 with origin custom, item.target_min = target_value, target_max null, sets 1, rest_seconds = the start rest_seconds, tempo null.",
  "release_rule": "Each item names an exercise by slug; the client and the pgTAP test resolve it to the exercise current published release (the release id the device sends as exercise_release_id).",
  "consumers": [
    "backend/supabase/tests/database/2200_custom_workouts.sql T-245 (embedded verbatim; backend/supabase/tests/check-vectors.mjs proves the copy equal)",
    "frontend WorkoutPlan.fromCustom unit test (CW1b)"
  ],
  "cases": [
    {
      "name": "mixed reps and seconds",
      "rest_seconds": 20,
      "items": [
        {
          "exercise": "jumping-jack",
          "target_kind": "duration",
          "target_value": 30
        },
        {
          "exercise": "bodyweight-squat",
          "target_kind": "reps",
          "target_value": 12
        },
        {
          "exercise": "plank",
          "target_kind": "duration",
          "target_value": 20
        },
        {
          "exercise": "push-up",
          "target_kind": "reps",
          "target_value": 8
        }
      ],
      "expected": [
        {
          "sort_order": 1,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 1,
              "target_kind": "duration",
              "target_min": 30,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 20,
              "tempo": null
            }
          }
        },
        {
          "sort_order": 2,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 2,
              "target_kind": "reps",
              "target_min": 12,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 20,
              "tempo": null
            }
          }
        },
        {
          "sort_order": 3,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 3,
              "target_kind": "duration",
              "target_min": 20,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 20,
              "tempo": null
            }
          }
        },
        {
          "sort_order": 4,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 4,
              "target_kind": "reps",
              "target_min": 8,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 20,
              "tempo": null
            }
          }
        }
      ]
    },
    {
      "name": "one item, no rest",
      "rest_seconds": 0,
      "items": [
        {
          "exercise": "glute-bridge",
          "target_kind": "reps",
          "target_value": 15
        }
      ],
      "expected": [
        {
          "sort_order": 1,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 1,
              "target_kind": "reps",
              "target_min": 15,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 0,
              "tempo": null
            }
          }
        }
      ]
    },
    {
      "name": "the same exercise twice at the limits",
      "rest_seconds": 180,
      "items": [
        {
          "exercise": "plank",
          "target_kind": "duration",
          "target_value": 5
        },
        {
          "exercise": "bodyweight-squat",
          "target_kind": "reps",
          "target_value": 1
        },
        {
          "exercise": "bodyweight-squat",
          "target_kind": "reps",
          "target_value": 100
        },
        {
          "exercise": "plank",
          "target_kind": "duration",
          "target_value": 600
        }
      ],
      "expected": [
        {
          "sort_order": 1,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 1,
              "target_kind": "duration",
              "target_min": 5,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 180,
              "tempo": null
            }
          }
        },
        {
          "sort_order": 2,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 2,
              "target_kind": "reps",
              "target_min": 1,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 180,
              "tempo": null
            }
          }
        },
        {
          "sort_order": 3,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 3,
              "target_kind": "reps",
              "target_min": 100,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 180,
              "tempo": null
            }
          }
        },
        {
          "sort_order": 4,
          "workout_item_id": null,
          "substitution_reason": null,
          "prescription": {
            "snapshot_version": 1,
            "origin": "custom",
            "block": {
              "sort_order": 1,
              "kind": "straight",
              "rounds": 1,
              "rest_between_rounds_seconds": 0
            },
            "item": {
              "sort_order": 4,
              "target_kind": "duration",
              "target_min": 600,
              "target_max": null,
              "sets": 1,
              "rest_seconds": 180,
              "tempo": null
            }
          }
        }
      ]
    }
  ]
}
$fixture$::jsonb;
  c jsonb;
  v_user uuid;
  v_def uuid;
  v_cid uuid;
  v_items jsonb;
  v_res jsonb;
  v_sess public.workout_sessions%rowtype;
  v_n integer := 0;
begin
  return next is(jsonb_array_length(v_fixture -> 'cases'), 3, 'T-245 the embedded fixture holds the three contract vectors');
  for c in select x from jsonb_array_elements(v_fixture -> 'cases') x loop
    v_n := v_n + 1;
    v_user := gen_random_uuid();
    v_def := gen_random_uuid();
    v_cid := gen_random_uuid();
    perform tests.onboard_user(v_user);
    perform tests.cw_save(v_user, v_def, null, c ->> 'name', (c ->> 'rest_seconds')::int,
      (select jsonb_agg(tests.cw_item(i ->> 'exercise', i ->> 'target_kind', (i ->> 'target_value')::int) order by o)
       from jsonb_array_elements(c -> 'items') with ordinality as x (i, o)));
    v_items := (select jsonb_agg(tests.cw_ritem(i ->> 'exercise', i ->> 'target_kind', (i ->> 'target_value')::int) order by o)
                from jsonb_array_elements(c -> 'items') with ordinality as x (i, o));
    v_res := tests.cw_start(v_user, v_cid, v_def, c ->> 'name', (c ->> 'rest_seconds')::int, v_items);
    select * into v_sess from public.workout_sessions where user_id = v_user and client_session_id = v_cid;
    return next is(
      (select jsonb_agg(jsonb_build_object('sort_order', x.sort_order, 'workout_item_id', x.workout_item_id,
                                           'substitution_reason', x.substitution_reason, 'prescription', x.prescription) order by x.sort_order)
       from public.session_exercises x where x.session_id = v_sess.id),
      c -> 'expected', format('T-245 vector %s (%s): the snapshot rows equal the contract', v_n, c ->> 'name'));
    return next is(
      (select string_agg((x.prescribed_exercise_release_id = x.exercise_release_id
                          and x.exercise_release_id = (v_items -> (x.sort_order - 1) ->> 'exercise_release_id')::uuid)::text, ',' order by x.sort_order)
       from public.session_exercises x where x.session_id = v_sess.id),
      (select string_agg('true', ',') from jsonb_array_elements(v_items)),
      format('T-245 vector %s: every row runs the release the device sent, unsubstituted', v_n));
    if v_n = 1 then
      return next is(format('%s/%s/%s/%s/%s/%s', v_sess.status, v_sess.enrollment_id, v_sess.program_day_id, v_sess.workout_release_id,
                            v_sess.custom_workout_id, v_sess.custom_title),
        format('active////%s/%s', v_def, c ->> 'name'),
        'T-245 the session: active, enrolment/day/release null, the definition id and the title');
      return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_res) k) collate "C",
        'client_session_id,created,custom_title,custom_workout_id,enrollment_id,exercises,program_day_id,session_id,started_at,status,workout_release_id',
        'T-245 the response has the start_free_workout keys plus custom_workout_id and custom_title');
      return next is(format('%s/%s/%s/%s/%s/%s', v_res -> 'created', v_res -> 'workout_release_id', v_res -> 'enrollment_id',
                            v_res ->> 'custom_workout_id', v_res ->> 'custom_title', jsonb_array_length(v_res -> 'exercises')),
        format('true/null/null/%s/%s/4', v_def, c ->> 'name'), 'T-245 created = true, the custom keys set, four exercises');
      return next is(v_res #>> '{exercises,0,prescription,origin}', 'custom', 'T-245 the response carries the snapshot with origin custom');
    end if;
  end loop;
end $$;

-- T-246: replays across the three start RPCs ----------------------------------------------------------------------------
create or replace function tests.test_t246_start_custom_idempotency() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_def uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
  v_free uuid := gen_random_uuid();
  v_prog uuid := gen_random_uuid();
  v_res jsonb;
  v_enr uuid;
begin
  perform tests.onboard_user(v_a);
  perform tests.cw_save(v_a, v_def, null, 'Replay', 20, tests.cw_items3());
  v_res := tests.cw_start(v_a, v_cid, v_def, 'Replay', 20, tests.cw_ritems3());
  return next is(tests.cw_start(v_a, v_cid, v_def, 'Replay', 20, tests.cw_ritems3()) - 'created', v_res - 'created',
    'T-246 a replay with the same items answers the stored session');
  return next is(tests.cw_start(v_a, v_cid, gen_random_uuid(), 'Another title', 0, tests.cw_ritems3()) -> 'created', 'false'::jsonb,
    'T-246 created = false; the definition id, title and rest are not compared');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(v_cid, v_def, 'Replay', 20,
                   jsonb_build_array(tests.cw_ritem('jumping-jack', 'duration', 30), tests.cw_ritem('bodyweight-squat', 'reps', 13),
                                     tests.cw_ritem('plank', 'duration', 20)))) - 'detail',
    '{"sqlstate": "PT409", "code": "IDEMPOTENCY_PAYLOAD_MISMATCH"}'::jsonb, 'T-246 a replay with other items is IDEMPOTENCY_PAYLOAD_MISMATCH (1)');
  return next is(tests.cw_err(v_a, format('select public.start_free_workout(%L, %L, now() - interval ''30 minutes'')', v_cid, tests.workout_release_a())) - 'detail',
    '{"sqlstate": "PT409", "code": "IDEMPOTENCY_PAYLOAD_MISMATCH"}'::jsonb,
    'T-246 a custom id through start_free_workout is IDEMPOTENCY_PAYLOAD_MISMATCH (2; the `<>` body answered it as a free session)');
  v_enr := tests.fb_enrollment(v_a);
  return next is(tests.cw_err(v_a, format('select public.start_workout(%L, %L, %L, now() - interval ''30 minutes'')', v_cid, v_enr, tests.day_1())) - 'detail',
    '{"sqlstate": "PT409", "code": "IDEMPOTENCY_PAYLOAD_MISMATCH"}'::jsonb, 'T-246 a custom id through start_workout is IDEMPOTENCY_PAYLOAD_MISMATCH (3)');

  -- Complete the custom run; a replay is still answered whatever the status.
  perform tests.as_user(v_a);
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, now() - interval '5 minutes', 600);
  perform public.start_free_workout(v_free, tests.workout_release_a(), now() - interval '4 minutes');
  perform public.abandon_workout(v_free, now());
  perform public.start_workout(v_prog, v_enr, tests.day_1(), now() - interval '3 minutes');
  perform public.abandon_workout(v_prog, now());
  perform tests.as_postgres();
  return next is(tests.cw_start(v_a, v_cid, v_def, 'Replay', 20, tests.cw_ritems3()) ->> 'status', 'completed',
    'T-246 a replay of a completed custom session is answered (created = false, status completed)');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(v_free, v_def, 'Replay', 20, tests.cw_ritems3())),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'detail',
      jsonb_build_object('existing_id', (select id from public.workout_sessions where client_session_id = v_free))),
    'T-246 a free session id through start_custom_workout is IDEMPOTENCY_PAYLOAD_MISMATCH (4)');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(v_prog, v_def, 'Replay', 20, tests.cw_ritems3())) - 'detail',
    '{"sqlstate": "PT409", "code": "IDEMPOTENCY_PAYLOAD_MISMATCH"}'::jsonb, 'T-246 a programme session id through start_custom_workout is IDEMPOTENCY_PAYLOAD_MISMATCH (5)');
end $$;

-- T-247: availability, and the definition link -----------------------------------------------------------------------
create or replace function tests.test_t247_start_custom_availability() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_def uuid := gen_random_uuid();
  v_bdef uuid := gen_random_uuid();
  v_draft uuid := tests.make_exercise_release('t247-draft');
  v_missing uuid := gen_random_uuid();
  v_ok jsonb := tests.cw_ritem('push-up', 'reps', 10);
  v_res jsonb;
  v_cid uuid;
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  insert into public.custom_library_entries (exercise_id, library_kind, default_target_kind, default_target, library_area, default_reps)
  select exercise_id, 'training', 'reps', 10, 'abs', 10 from public.exercise_releases where id = v_draft;
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), v_def, 'x', 20,
                   jsonb_build_array(v_ok, jsonb_build_object('exercise_release_id', v_draft, 'target_kind', 'reps', 'target_value', 10)))),
    jsonb_build_object('sqlstate', 'PT422', 'code', 'CUSTOM_EXERCISE_UNAVAILABLE', 'detail',
      jsonb_build_object('index', 1, 'exercise_release_id', v_draft, 'reason', 'not_published')), 'T-247 a draft release is not_published');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), v_def, 'x', 20,
                   jsonb_build_array(jsonb_build_object('exercise_release_id', v_missing, 'target_kind', 'reps', 'target_value', 10)))),
    jsonb_build_object('sqlstate', 'PT422', 'code', 'CUSTOM_EXERCISE_UNAVAILABLE', 'detail',
      jsonb_build_object('index', 0, 'exercise_release_id', v_missing, 'reason', 'not_found')), 'T-247 an unknown release is not_found');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), v_def, 'x', 20,
                   jsonb_build_array(tests.cw_ritem('kettlebell-swing', 'reps', 10)))) #>> '{detail,reason}',
    'not_in_library', 'T-247 a published release outside the library is not_in_library');

  -- Retired now: a start that began before the retirement lands, a later one is refused.
  update public.exercise_releases set status = 'retired' where id = tests.cw_release('push-up');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), v_def, 'x', 20, jsonb_build_array(v_ok), now())) #>> '{detail,reason}',
    'not_published', 'T-247 retired before p_started_at: not_published');
  v_cid := gen_random_uuid();
  return next is(tests.cw_start(v_a, v_cid, v_def, 'x', 20, jsonb_build_array(v_ok), now() - interval '1 hour') ->> 'created', 'true',
    'T-247 retired after p_started_at: the offline run lands');
  perform tests.as_user(v_a);
  perform public.abandon_workout(v_cid, now());
  perform tests.as_postgres();

  -- Unlisted 30 minutes ago.
  update public.custom_library_entries set unlisted_at = now() - interval '30 minutes' where exercise_id = tests.cw_exercise('plank');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), v_def, 'x', 20,
                   jsonb_build_array(tests.cw_ritem('plank', 'duration', 20)), now() - interval '10 minutes')) #>> '{detail,reason}',
    'not_in_library', 'T-247 unlisted before p_started_at: not_in_library');
  v_cid := gen_random_uuid();
  return next is(tests.cw_start(v_a, v_cid, v_def, 'x', 20, jsonb_build_array(tests.cw_ritem('plank', 'duration', 20)),
                                now() - interval '1 hour') ->> 'created', 'true', 'T-247 unlisted after p_started_at: the offline run lands');
  return next is((select custom_workout_id from public.workout_sessions where client_session_id = v_cid), null::uuid,
    'T-247 a definition that does not exist (deleted before the call) stores custom_workout_id null, no error');
  perform tests.as_user(v_a);
  perform public.abandon_workout(v_cid, now());
  perform tests.as_postgres();

  update public.custom_library_entries set unlisted_at = null where exercise_id = tests.cw_exercise('plank');
  perform tests.cw_save(v_b, v_bdef, null, 'B''s', 20, tests.cw_items3());
  v_cid := gen_random_uuid();
  v_res := tests.cw_start(v_a, v_cid, v_bdef, 'Borrowed', 20, tests.cw_ritems3());
  return next is(v_res -> 'custom_workout_id', 'null'::jsonb, 'T-247 B''s definition id is not linked to A''s session, no error');
  return next is((select custom_workout_id from public.workout_sessions where client_session_id = v_cid), null::uuid,
    'T-247 and the stored session holds null');
end $$;

-- T-248: consents, guests, one active session, the window -----------------------------------------------------------
create or replace function tests.test_t248_start_custom_gates() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_new uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
  v_free uuid := gen_random_uuid();
  v_items jsonb := tests.cw_ritems3();
begin
  perform tests.create_user(v_new, 't248-new@example.test');
  return next is(tests.cw_err(v_new, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20, v_items)),
    '{"sqlstate": "PT412", "code": "ONBOARDING_INCOMPLETE", "detail": {"missing": ["consents"]}}'::jsonb,
    'T-248 a user without consents is ONBOARDING_INCOMPLETE ["consents"]');
  perform tests.onboard_user(v_a);
  perform tests.dr_change(v_a, 'withdrawn');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20, v_items)),
    '{"sqlstate": "PT412", "code": "ONBOARDING_INCOMPLETE", "detail": {"missing": ["consents"]}}'::jsonb,
    'T-248 after the health notice was withdrawn, ONBOARDING_INCOMPLETE ["consents"]');
  return next is(tests.cw_save(v_a, gen_random_uuid(), null, 'Still allowed', 20, tests.cw_items3()) ->> 'revision', '1',
    'T-248 after the withdrawal a definition can still be saved (a preference, RFC-0008 §B.6)');
  perform tests.dr_change(v_a, 'renewed');

  perform tests.onboard_guest(v_g);
  perform tests.as_guest(v_g);
  return next is(public.start_custom_workout(gen_random_uuid(), gen_random_uuid(), 'Guest run', 20::smallint, v_items, now() - interval '5 minutes') ->> 'created',
    'true', 'T-248 a guest with the four consents starts a custom workout');
  perform tests.as_postgres();

  -- Free active, then custom; custom active, then free and programme.
  perform tests.as_user(v_a);
  perform public.start_free_workout(v_free, tests.workout_release_a(), now() - interval '10 minutes');
  perform tests.as_postgres();
  return next is(tests.cw_err(v_a, tests.cw_start_sql(v_cid, gen_random_uuid(), 'x', 20, v_items)) ->> 'code', 'SESSION_ACTIVE_EXISTS',
    'T-248 an active free session refuses a custom start');
  perform tests.as_user(v_a);
  perform public.abandon_workout(v_free, now());
  perform tests.as_postgres();
  perform tests.cw_start(v_a, v_cid, gen_random_uuid(), 'x', 20, v_items);
  return next is(tests.cw_err(v_a, format('select public.start_free_workout(%L, %L, now() - interval ''1 minute'')', gen_random_uuid(), tests.workout_release_a())) ->> 'code',
    'SESSION_ACTIVE_EXISTS', 'T-248 an active custom session refuses a free start');
  return next is(tests.cw_err(v_a, format('select public.start_workout(%L, %L, %L, now() - interval ''1 minute'')', gen_random_uuid(),
                   tests.fb_enrollment(v_a), tests.day_1())) ->> 'code',
    'SESSION_ACTIVE_EXISTS', 'T-248 an active custom session refuses a programme start');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20, v_items)) ->> 'code', 'SESSION_ACTIVE_EXISTS',
    'T-248 and another custom start');
  perform tests.as_user(v_a);
  perform public.abandon_workout(v_cid, now());
  perform tests.as_postgres();

  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20, v_items, now() - interval '15 days')),
    '{"sqlstate": "PT422", "code": "TIMESTAMP_OUT_OF_RANGE", "detail": {"field": "started_at"}}'::jsonb, 'T-248 15 days ago is TIMESTAMP_OUT_OF_RANGE');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20, v_items, now() + interval '10 minutes')) ->> 'code',
    'TIMESTAMP_OUT_OF_RANGE', 'T-248 10 minutes ahead is TIMESTAMP_OUT_OF_RANGE');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), ' ', 20, v_items)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_title"}}'::jsonb, 'T-248 a blank title is INVALID_ARGUMENT p_title');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 181, v_items)) #>> '{detail,field}',
    'p_rest_seconds', 'T-248 rest 181 is INVALID_ARGUMENT p_rest_seconds');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20,
                   (select jsonb_agg(tests.cw_ritem('plank', 'duration', 20)) from generate_series(1, 31)))) ->> 'code',
    'PAYLOAD_TOO_LARGE', 'T-248 31 items is PAYLOAD_TOO_LARGE');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20,
                   jsonb_build_array(tests.cw_ritem('plank', 'distance', 20)))),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "p_items", "index": 0}}'::jsonb, 'T-248 a distance item is INVALID_ARGUMENT with its index');
  return next is(tests.cw_err(v_a, tests.cw_start_sql(gen_random_uuid(), null, 'x', 20, v_items)),
    '{"sqlstate": "PT422", "code": "INVALID_ARGUMENT", "detail": {"field": "required_parameters"}}'::jsonb, 'T-248 a null parameter is required_parameters');
  perform tests.cu_as_no_subject();
  return next is(tests.fb_error(tests.cw_start_sql(gen_random_uuid(), gen_random_uuid(), 'x', 20, v_items)) ->> 'code', 'AUTH_REQUIRED',
    'T-248 no subject is AUTH_REQUIRED');
  perform tests.as_postgres();
end $$;

-- T-249: logging, completion and abandon of a custom session ------------------------------------------------------------
create or replace function tests.test_t249_custom_completion() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
  v_other uuid := gen_random_uuid();
  v_res jsonb;
  v_done jsonb;
begin
  perform tests.onboard_user(v_a);
  v_res := tests.cw_start(v_a, v_cid, gen_random_uuid(), 'Complete me', 20,
    jsonb_build_array(tests.cw_ritem('push-up', 'reps', 10), tests.cw_ritem('plank', 'duration', 30)), now() - interval '30 minutes');
  perform tests.as_user(v_a);
  perform public.record_set_logs(v_cid, jsonb_build_array(
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_res #>> '{exercises,0,session_exercise_id}',
      'set_number', 1, 'completion_state', 'completed', 'reps', 10, 'performed_at', now() - interval '25 minutes'),
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_res #>> '{exercises,1,session_exercise_id}',
      'set_number', 1, 'completion_state', 'completed', 'duration_seconds', 30, 'performed_at', now() - interval '20 minutes')));
  v_done := public.complete_workout(v_cid, now() - interval '10 minutes', 900);
  perform tests.as_postgres();
  return next is(v_done ->> 'status', 'completed', 'T-249 the custom session completes');
  return next is(v_done -> 'enrollment', 'null'::jsonb, 'T-249 "enrollment": null');
  return next is(format('%s/%s/%s/%s', v_done #>> '{totals,completed_sets}', v_done #>> '{totals,total_reps}', v_done #>> '{totals,total_duration_seconds}',
           v_done ->> 'active_duration_seconds'),
    '2/10/30/900', 'T-249 the totals by the shared formula');
  return next ok(v_done ->> 'finished_local_date' is not null, 'T-249 finished_local_date is stamped');
  perform tests.as_user(v_a);
  return next is(public.complete_workout(v_cid, now() - interval '10 minutes', 900) -> 'already_completed', 'true'::jsonb,
    'T-249 a completion replay answers already_completed = true');
  perform tests.as_postgres();

  perform tests.cw_start(v_a, v_other, gen_random_uuid(), 'Abandon me', 20, tests.cw_ritems3(), now() - interval '5 minutes');
  perform tests.as_user(v_a);
  perform public.abandon_workout(v_other, now());
  perform tests.as_postgres();
  return next is((select status::text || '/' || coalesce(finished_local_date::text, 'null') from public.workout_sessions where client_session_id = v_other),
    'abandoned/null', 'T-249 an abandoned custom session has no local date');
end $$;

-- T-250: metrics -----------------------------------------------------------------------------------------------------
create or replace function tests.test_t250_custom_metrics() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_m uuid := gen_random_uuid();
  v_k uuid := gen_random_uuid();
  v_ab uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_a);
  perform tests.cw_session_on(v_a, v_today);
  perform tests.cw_start(v_a, v_ab, gen_random_uuid(), 'Abandoned', 20, tests.cw_ritems3(), now() - interval '5 minutes');
  perform tests.as_user(v_a);
  perform public.abandon_workout(v_ab, now());
  return next is((select sessions_completed || '/' || sessions_abandoned || '/' || sets_completed || '/' || active_duration_seconds from public.metrics_totals),
    '1/1/1/600', 'T-250 metrics_totals counts the completed custom session (and the abandoned one only as abandoned)');
  return next is((select completed_days_this_week from public.metrics_weekly_goal), 1::bigint, 'T-250 metrics_weekly_goal counts its day');
  return next is((select streak_days from public.metrics_current_streak()), 1, 'T-250 metrics_current_streak counts it');
  return next is((select best_streak_days from public.metrics_best_streak()), 1, 'T-250 metrics_best_streak counts it');
  return next is((select count(*) from public.metrics_program_progress), 0::bigint, 'T-250 metrics_program_progress has no row for it');
  perform tests.as_postgres();

  -- BEP2 replaced the M2 vectors with rule M3's (RFC-0010 §D.1) for custom-only training: consecutive days
  -- count, one untrained day breaks the run.
  perform tests.onboard_user(v_m);
  perform tests.cw_session_on(v_m, v_today - 1);
  perform tests.cw_session_on(v_m, v_today);
  return next is(tests.bs_read(v_m), format('best=2 ended=%s current=2 streak=2 as_of=true', v_today),
    'T-250 M3: yesterday and today make a custom-only run of 2 (current and best)');
  perform tests.onboard_user(v_k);
  perform tests.cw_session_on(v_k, v_today - 2);
  perform tests.cw_session_on(v_k, v_today);
  return next is(tests.bs_read(v_k), format('best=1 ended=%s current=1 streak=1 as_of=true', v_today),
    'T-250 M3: one untrained day breaks it (current and best 1)');
end $$;

-- T-251: the execution checks and the set-null edge -----------------------------------------------------------------
create or replace function tests.test_t251_execution_checks() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_def uuid := gen_random_uuid();
  v_cid uuid;
  v_sess uuid;
  v_enr uuid;
  v_snap jsonb;
begin
  perform tests.onboard_user(v_a);
  v_enr := tests.fb_enrollment(v_a);
  return next throws_ok(format($q$insert into public.workout_sessions (user_id, client_session_id, workout_release_id, custom_title, status, started_at)
                                  values (%L, gen_random_uuid(), %L, 'Both', 'active', now())$q$, v_a, tests.workout_release_a()),
    '23514', null, 'T-251 a session with a release and a custom title violates workout_sessions_kind_ck');
  return next throws_ok(format($q$insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, custom_title, status, started_at)
                                  values (%L, gen_random_uuid(), %L, %L, null, 'Enrolled', 'active', now())$q$, v_a, v_enr, tests.day_1()),
    '23514', null, 'T-251 a custom session with an enrolment violates workout_sessions_kind_ck');
  return next throws_ok(format($q$insert into public.workout_sessions (user_id, client_session_id, status, started_at)
                                  values (%L, gen_random_uuid(), 'active', now())$q$, v_a),
    '23514', null, 'T-251 a session with neither a release nor a custom title violates workout_sessions_kind_ck');

  perform tests.cw_save(v_a, v_def, null, 'Kept title', 20, tests.cw_items3());
  v_cid := gen_random_uuid();
  perform tests.cw_start(v_a, v_cid, v_def, 'Kept title', 20, tests.cw_ritems3());
  select id into v_sess from public.workout_sessions where client_session_id = v_cid;
  v_snap := (select jsonb_agg(prescription order by sort_order) from public.session_exercises where session_id = v_sess);
  return next throws_ok(format($q$insert into public.session_exercises (session_id, sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, prescription)
                                  values (%L, 9, null, %L, %L, '{"snapshot_version": 1, "block": {}, "item": {}}')$q$, v_sess, tests.release_squat(), tests.release_squat()),
    '23514', null, 'T-251 a null item without origin custom violates session_exercises_origin_ck');
  return next throws_ok(format($q$insert into public.session_exercises (session_id, sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, prescription)
                                  values (%L, 9, %L, %L, %L, '{"snapshot_version": 1, "origin": "custom", "block": {}, "item": {}}')$q$,
                                v_sess, tests.item_squat(), tests.release_squat(), tests.release_squat()),
    '23514', null, 'T-251 an item with origin custom violates session_exercises_origin_ck');

  perform tests.as_user(v_a);
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, now() - interval '1 minute', 600);
  delete from public.custom_workouts where id = v_def;
  perform tests.as_postgres();
  return next is((select coalesce(custom_workout_id::text, 'null') || '/' || custom_title || '/' || status from public.workout_sessions where id = v_sess),
    'null/Kept title/completed', 'T-251 deleting the definition keeps the session, its title and status; custom_workout_id is set null');
  return next is((select jsonb_agg(prescription order by sort_order) from public.session_exercises where session_id = v_sess), v_snap,
    'T-251 and its snapshot unchanged');
end $$;

-- T-252: export -----------------------------------------------------------------------------------------------------
create or replace function tests.test_t252_custom_export() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_def uuid := gen_random_uuid();
  v_bdef uuid := gen_random_uuid();
  v_cid uuid;
  v_e jsonb;
  v_p jsonb;
  v_s jsonb;
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.cw_save(v_a, v_def, null, 'Export me', 25, tests.cw_items3());
  perform tests.cw_save(v_b, v_bdef, null, 'B private', 25, tests.cw_items3());
  v_cid := gen_random_uuid();
  perform tests.cw_start(v_a, v_cid, v_def, 'Export me', 25, tests.cw_ritems3());
  perform tests.as_user(v_a);
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, now() - interval '1 minute', 600);
  perform tests.as_postgres();
  perform tests.cw_session_on(v_b, (now() at time zone 'Asia/Riyadh')::date);

  v_e := tests.dr_export(v_a);
  return next is(jsonb_array_length(v_e -> 'custom_workouts'), 1, 'T-252 the export holds A''s one definition');
  return next is((v_e -> 'custom_workouts' -> 0) - 'created_at' - 'updated_at' - 'items',
    jsonb_build_object('id', v_def, 'name', 'Export me', 'rest_seconds', 25, 'revision', 1), 'T-252 with its id, name, rest and revision');
  return next is((select string_agg(format('%s:%s:%s:%s:%s', i ->> 'sort_order', i ->> 'exercise_key', i ->> 'exercise_name', i ->> 'target_kind', i ->> 'target_value'),
                                    ',' order by (i ->> 'sort_order')::int) from jsonb_array_elements(v_e #> '{custom_workouts,0,items}') i),
    (select string_agg(format('%s:%s:%s:%s:%s', ci.sort_order, ex.slug, t.name, ci.target_kind, ci.target_value), ',' order by ci.sort_order)
     from public.custom_workout_items ci join public.exercises ex on ex.id = ci.exercise_id
     join public.exercise_releases er on er.exercise_id = ex.id and er.status = 'published'
     join public.exercise_translations t on t.exercise_release_id = er.id and t.locale = 'ar'
     where ci.custom_workout_id = v_def),
    'T-252 the items carry the exercise key and the name in the export locale (ar)');
  select s into v_s from jsonb_array_elements(v_e -> 'workout_sessions') s where s ->> 'client_session_id' = v_cid::text;
  return next ok(v_s is not null, 'T-252 the custom session is in workout_sessions (the left join keeps it)');
  return next is(format('%s/%s/%s/%s', v_s -> 'workout_key', v_s ->> 'workout_title', v_s ->> 'custom_workout_id', v_s ->> 'custom_title'),
    format('null/Export me/%s/Export me', v_def), 'T-252 workout_key null, workout_title = custom_title, custom_workout_id');
  return next is(jsonb_array_length(v_s -> 'exercises'), 3, 'T-252 with its three exercises');
  return next is(v_s #>> '{exercises,0,prescription,origin}', 'custom', 'T-252 carrying the custom snapshot');
  return next is((select count(*) from tests.dr_ids(v_b) i where position(i::text in v_e::text) > 0)
                 + (case when position(v_bdef::text in v_e::text) > 0 then 1 else 0 end), 0::bigint,
    'T-252 nothing of B''s (sessions, definitions) is in A''s export');

  v_p := tests.ep_call(v_a, gen_random_uuid(), array['custom_workouts', 'workout_sessions']);
  return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_p) k) collate "C",
    'custom_workouts,format,format_version,generated_at,locale,page,user_id,workout_sessions', 'T-252 the paged call carries only the two sections');
  return next is(v_p #> '{page,sections}', '["workout_sessions", "custom_workouts"]'::jsonb, 'T-252 page.sections in contract order');
  return next is(v_p -> 'custom_workouts', v_e -> 'custom_workouts', 'T-252 the paged custom_workouts equal the one-call section');
  return next is(jsonb_array_length(v_p -> 'workout_sessions'), 1, 'T-252 the paged sessions include the custom one');
end $$;

-- T-253: reset, withdrawal, account deletion, guest cleanup ---------------------------------------------------------
create or replace function tests.test_t253_custom_destruction_paths() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
  v_def uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_a);
  perform tests.cw_save(v_a, v_def, null, 'Keep me', 20, tests.cw_items3());
  perform tests.cw_session_on(v_a, v_today);
  perform tests.as_user(v_a);
  perform public.delete_training_history(tests.dr_reset_token());
  perform tests.as_postgres();
  return next is((select count(*) from public.workout_sessions where user_id = v_a), 0::bigint, 'T-253 delete_training_history destroys the custom sessions');
  return next is((select count(*) from public.custom_workouts where user_id = v_a) || '/' || (select count(*) from public.custom_workout_items where user_id = v_a),
    '1/3', 'T-253 and keeps the definitions (a preference)');

  perform tests.cw_session_on(v_a, v_today);
  perform tests.dr_change(v_a, 'withdrawn');
  return next is((select count(*) from public.workout_sessions where user_id = v_a), 0::bigint, 'T-253 a health-notice withdrawal destroys the custom sessions');
  return next is((select count(*) from public.custom_workouts where user_id = v_a), 1::bigint, 'T-253 and keeps the definitions');

  perform tests.as_user(v_a);
  perform public.delete_my_account(tests.ad_token());
  perform tests.as_postgres();
  return next is((select count(*) from public.custom_workouts where user_id = v_a) + (select count(*) from public.custom_workout_items where user_id = v_a),
    0::bigint, 'T-253 delete_my_account removes the definitions and items with the account');

  perform tests.create_guest(v_g, now() - interval '40 days');
  insert into public.custom_workouts (id, user_id, name, rest_seconds, created_at, updated_at)
  values (gen_random_uuid(), v_g, 'Guest plan', 20, now() - interval '40 days', now() - interval '40 days');
  insert into public.custom_workout_items (custom_workout_id, user_id, sort_order, exercise_id, target_kind, target_value)
  select w.id, v_g, 1, tests.cw_exercise('plank'), 'duration', 20 from public.custom_workouts w where w.user_id = v_g;
  perform private.delete_idle_guests(now());
  return next is((select count(*) from auth.users where id = v_g) + (select count(*) from public.custom_workouts where user_id = v_g)
                 + (select count(*) from public.custom_workout_items where user_id = v_g), 0::bigint,
    'T-253 the guest cleanup removes an idle guest and its definitions');
end $$;

-- T-254: access-matrix invariants ----------------------------------------------------------------------------------
create or replace function tests.test_t254_custom_invariants() returns setof text language plpgsql as $$
declare
  v_sig text;
begin
  return next is((select count(*) from pg_tables where schemaname = 'public'), 55::bigint, 'T-254 P-004 55 public tables (41 after BEP1 + 3; the RFC said 40 + 3, CW1a-D03; CNT3a + 2; CNT3b + 6; BEP2 + 1; MED1 + 1; CT24 + 1)');
  return next is((select string_agg(c.relname::text, ',' order by c.relname::text) from pg_class c join pg_namespace n on n.oid = c.relnamespace
                  where n.nspname = 'public' and c.relname like 'custom%' and c.relkind = 'r' and c.relrowsecurity) collate "C",
    'custom_library_entries,custom_workout_items,custom_workouts', 'T-254 RLS is enabled on the three new tables');
  return next is((select string_agg(policyname::text || ':' || cmd, ',' order by policyname::text) from pg_policies
                  where schemaname = 'public' and tablename like 'custom%') collate "C",
    'custom_library_entries_select_listed:SELECT,custom_workout_items_select_own:SELECT,custom_workouts_delete_own:DELETE,custom_workouts_select_own:SELECT',
    'T-254 exactly the four RFC policies');
  foreach v_sig in array array['public.save_custom_workout(uuid, integer, text, smallint, jsonb)',
                               'public.start_custom_workout(uuid, uuid, text, smallint, jsonb, timestamptz)'] loop
    return next ok((select p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres' from pg_proc p where p.oid = v_sig::regprocedure),
      format('T-254 %s is security definer owned by postgres', v_sig));
    return next is((select array_to_string(p.proconfig, ',') from pg_proc p where p.oid = v_sig::regprocedure), 'search_path=""',
      format('T-254 %s pins an empty search_path', v_sig));
    return next ok(has_function_privilege('authenticated', v_sig, 'EXECUTE') and not has_function_privilege('anon', v_sig, 'EXECUTE')
                   and not exists (select 1 from pg_proc p cross join lateral aclexplode(p.proacl) a where p.oid = v_sig::regprocedure and a.grantee = 0),
      format('T-254 %s is executable by authenticated only', v_sig));
  end loop;
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.prosecdef),
    17::bigint, 'T-254 P-005 seventeen security definer functions (BEP2 added resume_workout and reset_progress, MED1 restart_program)');
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  cross join (values ('anon'), ('authenticated')) as r (role)
                  where n.nspname = 'private' and p.proname in ('snapshot_custom_session_exercises', 'custom_workout_json', 'custom_item_canonical',
                                                                 'custom_name_valid', 'custom_session_matches', 'import_custom_library')
                    and has_function_privilege(r.role, p.oid, 'EXECUTE')), 0::bigint,
    'T-254 the new private functions are not executable by a client role (S06-D06)');
  return next is(array_length(string_to_array(tests.ad_owned_tables(), ','), 1), 18, 'T-254 T-184 eighteen user-owned tables (BEP2 + 2)');
  return next is((select string_agg(c.conname::text || ':' || c.confdeltype::text, ',' order by c.conname::text) from pg_constraint c
                  where c.contype = 'f' and c.confrelid = 'public.custom_workouts'::regclass) collate "C",
    'custom_workout_items_workout_fk:c,workout_sessions_custom_fk:n', 'T-254 items cascade; sessions set null by name');
  return next ok(not has_table_privilege('authenticated', 'public.custom_workouts', 'INSERT')
                 and not has_any_column_privilege('authenticated', 'public.custom_workouts', 'INSERT')
                 and not has_any_column_privilege('authenticated', 'public.custom_workouts', 'UPDATE')
                 and not has_any_column_privilege('authenticated', 'public.custom_workout_items', 'INSERT')
                 and not has_any_column_privilege('authenticated', 'public.custom_workout_items', 'UPDATE')
                 and not has_table_privilege('authenticated', 'public.custom_workout_items', 'DELETE')
                 and has_table_privilege('authenticated', 'public.custom_workouts', 'DELETE'),
    'T-254 no client insert or update; delete on custom_workouts only');
end $$;

-- T-255: the library import ---------------------------------------------------------------------------------------
create or replace function tests.cw_library_payload() returns jsonb language sql stable as $$
  select jsonb_build_object('entries', jsonb_agg(jsonb_build_object('exercise', e.slug, 'library_kind', c.library_kind,
           'default_target_kind', c.default_target_kind, 'default_target', c.default_target, 'recommended_rank', c.recommended_rank)
         order by e.slug))
  from public.custom_library_entries c join public.exercises e on e.id = c.exercise_id where c.unlisted_at is null;
$$;

create or replace function tests.cw_import(p_payload jsonb, p_dry_run boolean default false) returns text language sql as $$
  select detail from private.import_custom_library('{"content_version": "t255"}'::jsonb, p_payload, p_dry_run) where scope = 'summary';
$$;

create or replace function tests.test_t255_custom_library_import() returns setof text language plpgsql as $$
declare
  v_base jsonb := tests.cw_library_payload();
  v_new uuid := tests.make_exercise_release('t255-new');
  v_draft uuid := tests.make_exercise_release('t255-draft');
  v_payload jsonb;
  v_before jsonb;
  v_n integer := tests.expected_library_entries();
begin
  -- CNT6: the live library is the v2 import (area and both defaults from the shards, RFC-0009 §B.5); this test covers the
  -- v1 payload contract, so it first brings the rows to their v1 normal form with that payload (rolled back per test).
  perform tests.cw_import(v_base);
  v_before := (select jsonb_agg(to_jsonb(c) order by c.exercise_id) from public.custom_library_entries c);
  update public.exercise_releases set status = 'published' where id = v_new;
  return next is(jsonb_array_length(v_base -> 'entries'), v_n, format('T-255 the live library has %s listed entries (the seed count)', v_n));
  return next is(tests.cw_import(v_base, true), format('library created=0 updated=0 skipped=%s unlisted=0', v_n), 'T-255 a replay dry run skips every entry');

  v_payload := jsonb_build_object('entries', (v_base -> 'entries')
    || jsonb_build_array(jsonb_build_object('exercise', 't255-new', 'library_kind', 'stretch', 'default_target_kind', 'duration',
                                            'default_target', 30, 'recommended_rank', null)));
  return next is(tests.cw_import(v_payload, true), format('library created=1 updated=0 skipped=%s unlisted=0', v_n), 'T-255 dry run reports one created');
  return next is((select jsonb_agg(to_jsonb(c) order by c.exercise_id) from public.custom_library_entries c), v_before, 'T-255 the dry run wrote nothing');
  return next is(tests.cw_import(v_payload), format('library created=1 updated=0 skipped=%s unlisted=0', v_n), 'T-255 the real run creates it');
  return next is((select library_kind::text || '/' || default_target from public.custom_library_entries c join public.exercises e on e.id = c.exercise_id
                  where e.slug = 't255-new'), 'stretch/30', 'T-255 with its kind and default');

  -- Change a default, swap two ranks, drop one entry.
  v_payload := (select jsonb_build_object('entries', jsonb_agg(
      case e ->> 'exercise'
        when 'push-up' then jsonb_set(e, '{default_target}', '12')
        when 'bodyweight-squat' then jsonb_set(e, '{recommended_rank}', '2')
        when 'glute-bridge' then jsonb_set(e, '{recommended_rank}', '1')
        else e end))
    from jsonb_array_elements(tests.cw_library_payload() -> 'entries') e where e ->> 'exercise' <> 'pull-up');
  return next is(tests.cw_import(v_payload), format('library created=0 updated=3 skipped=%s unlisted=1', v_n - 3),
    'T-255 a changed default and a rank swap are updates; the missing entry is unlisted');
  return next is((select default_target from public.custom_library_entries where exercise_id = tests.cw_exercise('push-up')), 12::smallint,
    'T-255 the new default is stored');
  return next is((select recommended_rank from public.custom_library_entries where exercise_id = tests.cw_exercise('glute-bridge')), 1::smallint,
    'T-255 the ranks swapped inside one run (deferred key)');
  return next ok((select unlisted_at is not null and recommended_rank is null from public.custom_library_entries
                  where exercise_id = tests.cw_exercise('pull-up')), 'T-255 the unlisted row is kept with unlisted_at set');
  return next is(tests.cw_import(v_base), format('library created=0 updated=4 skipped=%s unlisted=1', v_n - 4),
    'T-255 importing the original list restores it: three reverted, pull-up re-listed, the new entry unlisted');

  return next throws_like(format('select tests.cw_import(%L::jsonb)', jsonb_build_object('entries', jsonb_build_array(
      jsonb_build_object('exercise', 'no-such-exercise', 'library_kind', 'training', 'default_target_kind', 'reps', 'default_target', 10, 'recommended_rank', null)))),
    'CONTENT_REFERENCE_MISSING%', 'T-255 an unknown slug is CONTENT_REFERENCE_MISSING');
  return next throws_like(format('select tests.cw_import(%L::jsonb)', jsonb_build_object('entries', jsonb_build_array(
      jsonb_build_object('exercise', 't255-draft', 'library_kind', 'training', 'default_target_kind', 'reps', 'default_target', 10, 'recommended_rank', null)))),
    'CONTENT_REFERENCE_MISSING%', 'T-255 an exercise with no published release is CONTENT_REFERENCE_MISSING');
  return next throws_like(format('select tests.cw_import(%L::jsonb)', jsonb_build_object('entries', jsonb_build_array(
      jsonb_build_object('exercise', 'plank', 'library_kind', 'training', 'default_target_kind', 'duration', 'default_target', 601, 'recommended_rank', null)))),
    'CONTENT_IMPORT_INVALID%', 'T-255 a default target out of range is CONTENT_IMPORT_INVALID');
  return next throws_like(format('select tests.cw_import(%L::jsonb)', jsonb_build_object('entries', jsonb_build_array(
      jsonb_build_object('exercise', 'plank', 'library_kind', 'training', 'default_target_kind', 'duration', 'default_target', 20, 'recommended_rank', 1),
      jsonb_build_object('exercise', 'push-up', 'library_kind', 'training', 'default_target_kind', 'reps', 'default_target', 10, 'recommended_rank', 1)))),
    'CONTENT_IMPORT_INVALID%', 'T-255 a duplicate rank is CONTENT_IMPORT_INVALID');
  return next throws_like(format('select tests.cw_import(%L::jsonb)', jsonb_build_object('entries', jsonb_build_array(
      jsonb_build_object('exercise', 'plank', 'library_kind', 'cardio', 'default_target_kind', 'duration', 'default_target', 20, 'recommended_rank', null)))),
    'CONTENT_IMPORT_INVALID%', 'T-255 an unknown library kind is CONTENT_IMPORT_INVALID');
  return next throws_like($q$select tests.cw_import('{"entries": {}}'::jsonb)$q$, 'CONTENT_IMPORT_INVALID%', 'T-255 a payload without an entries array is CONTENT_IMPORT_INVALID');
end $$;
