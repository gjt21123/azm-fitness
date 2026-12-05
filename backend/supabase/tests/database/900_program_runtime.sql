-- Covers: T-100 to T-112 (S14 frozen launch programs, the program import path, the RPC reconciliation
-- and the paged-read invariants). Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Runs as postgres
-- unless a test switches role.

-- Payload helpers -----------------------------------------------------------------------------
create or replace function tests.program_manifest() returns jsonb language sql immutable as $$
  select jsonb_build_object(
    'content_version', 'test',
    'change_note', 'pgTAP program import',
    'source_kind', 'authored',
    'source_reference', 'tests',
    'reviewed_by', 'tests-editor',
    'approved_by', 'tests-owner',
    'published_by', 'tests-program-import')
$$;

-- One canonical workout entry: one straight block with one item. The shape matches what
-- backend/scripts/programs.mjs renders.
create or replace function tests.workout_entry(p_slug text, p_exercise text default 'bodyweight-squat', p_reps integer default 10)
returns jsonb language sql as $$
  select jsonb_build_object(
    'slug', p_slug,
    'workout_id', gen_random_uuid(),
    'release_id', gen_random_uuid(),
    'estimated_duration_seconds', 900,
    'translations', jsonb_build_object(
      'ar', jsonb_build_object('title', p_slug || ' ar', 'notes', null),
      'en', jsonb_build_object('title', p_slug || ' en', 'notes', 'notes')),
    'blocks', jsonb_build_array(jsonb_build_object(
      'id', gen_random_uuid(), 'sort_order', 1, 'block_kind', 'straight', 'rounds', 1, 'rest_between_rounds_seconds', 0,
      'items', jsonb_build_array(jsonb_build_object(
        'id', gen_random_uuid(), 'sort_order', 1, 'exercise', p_exercise, 'target_kind', 'reps',
        'target_min', p_reps, 'target_max', null, 'sets', 3, 'rest_seconds', 45, 'tempo', null)))))
$$;

-- One canonical program entry: one week, one day, scheduling p_workout.
create or replace function tests.program_entry(p_slug text, p_workout text, p_goal text default 'general_fitness')
returns jsonb language sql as $$
  select jsonb_build_object(
    'slug', p_slug,
    'program_id', gen_random_uuid(),
    'release_id', gen_random_uuid(),
    'goal', p_goal,
    'difficulty', 'beginner',
    'duration_weeks', 1,
    'sessions_per_week', 1,
    'translations', jsonb_build_object(
      'ar', jsonb_build_object('title', p_slug || ' ar', 'description', 'وصف'),
      'en', jsonb_build_object('title', p_slug || ' en', 'description', 'description')),
    'days', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'week_number', 1, 'day_number', 1, 'workout', p_workout)))
$$;

create or replace function tests.program_payload(p_workouts jsonb, p_programs jsonb) returns jsonb language sql immutable as $$
  select jsonb_build_object('workouts', p_workouts, 'programs', p_programs)
$$;

-- Runs p_sql as the current role and returns the AZM error detail as jsonb, or null when it succeeds.
create or replace function tests.error_detail(p_sql text) returns jsonb language plpgsql as $$
declare
  v_detail text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return nullif(v_detail, '')::jsonb;
end $$;

-- The published release of a launch program or workout by slug.
create or replace function tests.published_program(p_slug text) returns uuid language sql stable as $$
  select r.id from public.program_releases r join public.programs p on p.id = r.program_id
  where p.slug = p_slug and r.status = 'published'
$$;
create or replace function tests.published_workout(p_slug text) returns uuid language sql stable as $$
  select r.id from public.workout_releases r join public.workouts w on w.id = r.workout_id
  where w.slug = p_slug and r.status = 'published'
$$;

-- T-100: the frozen D-010 launch programs are what the development project actually holds ------
create or replace function tests.test_t100_frozen_program_invariants() returns setof text language plpgsql as $$
begin
  -- CNT6 (RFC-0009 §D.4): seed 020 is the merged v2 catalog 2.0.0 (the 42 of 1.3.0, three of them re-released, plus 324
  -- from the four programme shards; 8 + 30 programmes), and the import re-released the 1.x workouts and programmes (M8).
  return next is((select count(*) from public.workout_releases where status = 'published'), 366::bigint,
    'T-100 the catalog publishes exactly 366 workout releases (content 2.0.0, CNT6)');
  return next is((select count(*) from public.program_releases where status = 'published'), 38::bigint,
    'T-100 the catalog publishes exactly 38 program releases (content 2.0.0, CNT6)');
  return next is((select count(*) from public.workout_releases r where r.status <> 'published'
      and not (r.status = 'retired' and exists (select 1 from public.workout_releases n where n.workout_id = r.workout_id
                                                 and n.release_number > r.release_number and n.status = 'published')))
    + (select count(*) from public.program_releases where status = 'draft'), 0::bigint,
    'T-100 the import leaves no draft release, and every retired workout release is superseded by a published one');
  -- SE1b (content 1.2.0) retires the free release 1 of each Premium programme on a database that held it.
  return next is((select count(*) from public.program_releases r
    where r.status = 'retired'
      and not exists (select 1 from public.program_releases n
                      where n.program_id = r.program_id and n.status = 'published' and n.release_number > r.release_number)), 0::bigint,
    'T-100 every retired program release is superseded by a later published release of the same programme');
  return next is((select count(*) from public.workout_releases r where r.status = 'published'
    and (select count(*) from public.workout_release_translations t
         where t.workout_release_id = r.id and t.approved_at is not null and t.approved_by is not null and t.locale in ('ar', 'en')) <> 2), 0::bigint,
    'T-100 every published workout carries both approved locales');
  return next is((select count(*) from public.program_releases r where r.status = 'published'
    and (select count(*) from public.program_translations t
         where t.program_release_id = r.id and t.approved_at is not null and t.approved_by is not null and t.locale in ('ar', 'en')) <> 2), 0::bigint,
    'T-100 every published program carries both approved locales');
  -- A retired release keeps its own pinned rows (S14-D06), so these hold for the published releases.
  return next is((select count(*) from public.program_days d join public.workout_releases wr on wr.id = d.workout_release_id
    join public.program_releases pr on pr.id = d.program_release_id
    where pr.status = 'published' and wr.status <> 'published'), 0::bigint, 'T-100 every day of a published program schedules a published workout release');
  return next is((select count(*) from public.workout_items i join public.exercise_releases er on er.id = i.exercise_release_id
    join public.workout_blocks b on b.id = i.workout_block_id join public.workout_releases wr on wr.id = b.workout_release_id
    where wr.status = 'published' and er.status <> 'published'), 0::bigint, 'T-100 every item of a published workout prescribes a published exercise release');
  -- DR13 (RFC-0011 §E.3 rule 3): a day-list programme's weeks need not be equal; its last week has a day and
  -- sessions_per_week is its days / weeks, rounded. Every other programme keeps equal weeks.
  return next is((select count(*) from public.program_releases r
    cross join lateral generate_series(1, r.duration_weeks) wk
    where r.status = 'published'
      and case when exists (select 1 from public.program_listings l where l.program_id = r.program_id and l.map_style = 'day_list')
               then wk = r.duration_weeks
                    and (not exists (select 1 from public.program_days d where d.program_release_id = r.id and d.week_number = wk)
                         or round((select count(*) from public.program_days d where d.program_release_id = r.id)::numeric / r.duration_weeks)
                            <> r.sessions_per_week)
               else (select count(*) from public.program_days d where d.program_release_id = r.id and d.week_number = wk) <> r.sessions_per_week
          end), 0::bigint,
    'T-100 every week of every published grid carries exactly sessions_per_week days, and every day list ends on a day with sessions_per_week = days / weeks');
  return next is((select count(*) from public.workout_releases r where r.status = 'published'
    and (select coalesce(array_agg(b.sort_order order by b.sort_order), '{}') from public.workout_blocks b where b.workout_release_id = r.id)
        <> (select coalesce(array_agg(g::smallint), '{}') from generate_series(1, (select count(*) from public.workout_blocks b where b.workout_release_id = r.id)) g)), 0::bigint,
    'T-100 block positions are contiguous from 1 in every published workout');
  return next is((select count(*) from public.workout_blocks b
    where (select coalesce(array_agg(i.sort_order order by i.sort_order), '{}') from public.workout_items i where i.workout_block_id = b.id)
        <> (select coalesce(array_agg(g::smallint), '{}') from generate_series(1, (select count(*) from public.workout_items i where i.workout_block_id = b.id)) g)), 0::bigint,
    'T-100 item positions are contiguous from 1 in every block');
  return next is((select count(distinct r.goal_id) from public.program_releases r where r.status = 'published'), 4::bigint,
    'T-100 the launch programs cover all four goals');
  return next is((select count(distinct r.difficulty) from public.program_releases r where r.status = 'published'), 3::bigint,
    'T-100 the launch programs cover all three difficulties');
  return next is((select count(*) from public.program_releases where status = 'published'
    and published_by not in ('program-import 1.1.0', 'program-import 1.2.0', 'program-import 1.3.0', 'program-import 2.0.0')), 0::bigint,
    'T-100 every published program release was published by an import manifest actor (1.1.0, 1.2.0 for the gated releases, 1.3.0 for the CNT1 challenges, 2.0.0 for CNT6)');
  -- The S06 identities the fixtures name survive the freeze.
  return next is((select status::text from public.program_releases where id = tests.program_release()), 'published',
    'T-100 the home-start release id the fixtures name is still the published one');
  return next is((select count(*) from public.program_days where id in (tests.day_1(), tests.day_2()) and program_release_id = tests.program_release()), 2::bigint,
    'T-100 home-start keeps its two S06 day ids');
  return next is((select count(*) from public.workout_blocks where workout_release_id = tests.workout_release_a()), 3::bigint,
    'T-100 full-body-a keeps its three S06 blocks');
  return next is((select i.exercise_release_id from public.workout_items i where i.id = tests.item_squat()), tests.release_squat(),
    'T-100 the squat item id the substitution fixtures name still prescribes the squat release');
end $$;

-- T-101: the paged reads S13 needs have a total order backed by a unique key ----------------------
create or replace function tests.test_t101_paged_read_total_order() returns setof text language plpgsql as $$
declare
  v_release uuid := tests.published_program('bodyweight-foundations');
  v_workout uuid := tests.published_workout('lower-body-basics');
  v_draft_w uuid := tests.make_workout_release('t101-draft-workout', tests.release_squat());
  v_draft_p uuid := tests.make_program_release('t101-draft-program', tests.workout_release_a());
  v_block uuid;
begin
  return next ok(exists (select 1 from pg_constraint where conname = 'program_days_program_release_id_week_number_day_number_key' and contype = 'u'),
    'T-101 program_days is unique on (program_release_id, week_number, day_number)');
  return next ok(exists (select 1 from pg_constraint where conname = 'workout_blocks_workout_release_id_sort_order_key' and contype = 'u'),
    'T-101 workout_blocks is unique on (workout_release_id, sort_order)');
  return next ok(exists (select 1 from pg_constraint where conname = 'workout_items_workout_block_id_sort_order_key' and contype = 'u'),
    'T-101 workout_items is unique on (workout_block_id, sort_order)');
  return next throws_ok(format($q$insert into public.program_days (program_release_id, week_number, day_number, workout_release_id) values (%L, 1, 1, %L)$q$, v_draft_p, tests.workout_release_a()),
    '23505', null, 'T-101 a second day at the same (week, day) position is refused');
  select id into v_block from public.workout_blocks where workout_release_id = v_draft_w;
  return next throws_ok(format($q$insert into public.workout_blocks (workout_release_id, sort_order, block_kind) values (%L, 1, 'cooldown')$q$, v_draft_w),
    '23505', null, 'T-101 a second block at the same sort_order is refused');
  return next throws_ok(format($q$insert into public.workout_items (workout_block_id, sort_order, exercise_release_id, target_kind, target_min) values (%L, 1, %L, 'reps', 5)$q$, v_block, tests.release_squat()),
    '23505', null, 'T-101 a second item at the same sort_order is refused');
  -- As a user, the ordered reads return every row exactly once in schedule order.
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.program_days where program_release_id = v_release), 12::bigint,
    'T-101 the 4-week launch program exposes its 12 days to an authenticated user');
  return next is((select count(distinct (week_number, day_number)) from public.program_days where program_release_id = v_release), 12::bigint,
    'T-101 every (week, day) position is distinct, so the order is total');
  return next results_eq(
    format($q$select week_number::int * 10 + day_number::int from public.program_days where program_release_id = %L order by week_number, day_number$q$, v_release),
    array[11, 13, 15, 21, 23, 25, 31, 33, 35, 41, 43, 45],
    'T-101 ordering by (week_number, day_number) yields the schedule in reading order');
  return next results_eq(
    format($q$select b.sort_order::int from public.workout_blocks b where b.workout_release_id = %L order by b.sort_order$q$, v_workout),
    array[1, 2, 3], 'T-101 workout blocks read in sort_order');
  return next results_eq(
    format($q$select i.sort_order::int from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id where b.workout_release_id = %L and b.sort_order = 2 order by i.sort_order$q$, v_workout),
    array[1, 2, 3, 4], 'T-101 the main block of lower-body-basics reads its four items in sort_order');
  return next is((select count(*) from public.workout_blocks where workout_release_id = v_draft_w), 0::bigint, 'T-101 a draft workout stays invisible');
  return next is((select count(*) from public.program_days where program_release_id = v_draft_p), 0::bigint, 'T-101 a draft program stays invisible');
  perform tests.as_postgres();
end $$;

-- T-102: the program import publishes only through the guarded state machine --------------------
create or replace function tests.test_t102_program_import_uses_the_state_machine() returns setof text language plpgsql as $$
declare
  v_report jsonb;
  v_w uuid;
  v_p uuid;
begin
  select jsonb_agg(jsonb_build_object('scope', scope, 'item', item, 'action', action))
  into v_report
  from private.import_program_catalog(tests.program_manifest(),
    tests.program_payload(jsonb_build_array(tests.workout_entry('t102-workout')), jsonb_build_array(tests.program_entry('t102-program', 't102-workout'))),
    false, false);
  return next is((select count(*) from jsonb_array_elements(v_report) e where e ->> 'action' = 'created'), 2::bigint,
    'T-102 the workout and the program are reported created');
  v_w := tests.published_workout('t102-workout');
  v_p := tests.published_program('t102-program');
  return next ok(v_w is not null and v_p is not null, 'T-102 both releases are published');
  return next ok((select published_at is not null and retired_at is null and published_by = 'tests-program-import' from public.program_releases where id = v_p),
    'T-102 the program carries the trigger stamp and the manifest actor');
  return next results_eq(
    format($q$select coalesce(from_status::text, 'none') || '>' || to_status::text from private.release_events where release_id = %L order by id$q$, v_p),
    array['none>draft', 'draft>published'], 'T-102 the program was inserted as a draft and then published');
  return next results_eq(
    format($q$select coalesce(from_status::text, 'none') || '>' || to_status::text from private.release_events where release_id = %L order by id$q$, v_w),
    array['none>draft', 'draft>published'], 'T-102 the workout was inserted as a draft and then published');
  return next is((select count(*) from public.workout_release_translations where workout_release_id = v_w), 2::bigint, 'T-102 both workout locales are written');
  return next is((select count(*) from public.program_translations where program_release_id = v_p), 2::bigint, 'T-102 both program locales are written');
  return next is((select d.workout_release_id from public.program_days d where d.program_release_id = v_p), v_w, 'T-102 the day points at the workout release published in the same run');
  return next is((select i.exercise_release_id from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id where b.workout_release_id = v_w), tests.release_squat(),
    'T-102 the item resolves its exercise slug to the published exercise release');
end $$;

-- T-103: the program import is idempotent and its dry run writes nothing -------------------------
create or replace function tests.test_t103_program_import_is_idempotent() returns setof text language plpgsql as $$
declare
  v_payload jsonb := tests.program_payload(
    jsonb_build_array(tests.workout_entry('t103-alpha'), tests.workout_entry('t103-beta')),
    jsonb_build_array(tests.program_entry('t103-program', 't103-alpha')));
  v_w bigint;
  v_p bigint;
  v_summary text;
begin
  select count(*) into v_w from public.workout_releases;
  select count(*) into v_p from public.program_releases;
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_payload, true, false) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=2 updated=0 skipped=0; programs created=1 updated=0 skipped=0; blocked=0', 'T-103 the dry run plans the creations');
  return next is((select count(*) from public.workout_releases), v_w, 'T-103 the dry run wrote no workout release');
  return next is((select count(*) from public.program_releases), v_p, 'T-103 the dry run wrote no program release');
  return next is((select count(*) from public.workouts where slug like 't103-%') + (select count(*) from public.programs where slug like 't103-%'), 0::bigint,
    'T-103 the dry run wrote no identity');
  perform private.import_program_catalog(tests.program_manifest(), v_payload, false, false);
  return next is((select count(*) from public.workout_releases), v_w + 2, 'T-103 the real run created two workout releases');
  return next is((select count(*) from public.program_releases), v_p + 1, 'T-103 the real run created one program release');
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_payload, false, false) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=0 skipped=2; programs created=0 updated=0 skipped=1; blocked=0', 'T-103 replaying the same payload skips everything');
  return next is((select count(*) from public.workout_releases), v_w + 2, 'T-103 the replay created no workout release');
  return next is((select count(*) from public.program_days d join public.program_releases r on r.id = d.program_release_id join public.programs p on p.id = r.program_id where p.slug = 't103-program'), 1::bigint,
    'T-103 the replay duplicated no day');
end $$;

-- T-104: a changed workout supersedes itself and its programs only when the caller asks ----------
create or replace function tests.test_t104_changed_workout_supersedes_with_its_programs() returns setof text language plpgsql as $$
declare
  v_first jsonb := tests.program_payload(jsonb_build_array(tests.workout_entry('t104-workout', 'bodyweight-squat', 10)), jsonb_build_array(tests.program_entry('t104-program', 't104-workout')));
  v_changed jsonb := jsonb_set(v_first, '{workouts,0,blocks,0,items,0,target_min}', '12'::jsonb);
  v_old_w uuid;
  v_old_p uuid;
  v_summary text;
begin
  perform private.import_program_catalog(tests.program_manifest(), v_first, false, false);
  v_old_w := tests.published_workout('t104-workout');
  v_old_p := tests.published_program('t104-program');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb, false, false)$q$, v_changed),
    'CONTENT_IMPORT_BLOCKED%', 'T-104 a changed workout is blocked by default');
  return next is((select status::text from public.workout_releases where id = v_old_w), 'published', 'T-104 the published workout is untouched after the block');
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_changed, false, true) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=1 skipped=0; programs created=0 updated=1 skipped=0; blocked=0',
    'T-104 with allow_new_release the workout and its program are both updated');
  return next is((select status::text from public.workout_releases where id = v_old_w), 'retired', 'T-104 the previous workout release is retired, never rewritten');
  return next is((select status::text from public.program_releases where id = v_old_p), 'retired', 'T-104 the previous program release is retired as well');
  return next is((select i.target_min from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id where b.workout_release_id = v_old_w), 10.00::numeric,
    'T-104 the retired workout keeps its original prescription');
  return next is((select release_number from public.workout_releases where id = tests.published_workout('t104-workout')), 2, 'T-104 the correction is workout release 2');
  return next is((select release_number from public.program_releases where id = tests.published_program('t104-program')), 2, 'T-104 the dependent program is release 2');
  return next is((select d.workout_release_id from public.program_days d where d.program_release_id = tests.published_program('t104-program')), tests.published_workout('t104-workout'),
    'T-104 the new program release schedules the new workout release');
  return next is((select count(*) from public.workout_releases r join public.workouts w on w.id = r.workout_id where w.slug = 't104-workout' and r.status = 'published'), 1::bigint,
    'T-104 exactly one workout release stays published');
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_changed, false, false) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=0 skipped=1; programs created=0 updated=0 skipped=1; blocked=0', 'T-104 the corrected payload is now a no-op');
end $$;

-- T-105: a workout cannot be superseded under a published program that is not in the payload -----
create or replace function tests.test_t105_dependent_program_must_be_in_the_payload() returns setof text language plpgsql as $$
declare
  v_first jsonb := tests.program_payload(jsonb_build_array(tests.workout_entry('t105-workout', 'bodyweight-squat', 10)), jsonb_build_array(tests.program_entry('t105-program', 't105-workout')));
  v_changed jsonb := jsonb_set(jsonb_set(v_first, '{workouts,0,blocks,0,items,0,target_min}', '12'::jsonb), '{programs}', '[]'::jsonb);
  v_old_w uuid;
  v_detail text;
begin
  perform private.import_program_catalog(tests.program_manifest(), v_first, false, false);
  v_old_w := tests.published_workout('t105-workout');
  select detail into v_detail from private.import_program_catalog(tests.program_manifest(), v_changed, true, true) where scope = 'workout' and item = 't105-workout';
  return next alike(v_detail, 'published program(s) t105-program schedule release%', 'T-105 the dry run names the dependent program');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb, false, true)$q$, v_changed),
    'CONTENT_IMPORT_BLOCKED%', 'T-105 the real run is blocked even with allow_new_release');
  return next is((select status::text from public.workout_releases where id = v_old_w), 'published', 'T-105 the workout release is untouched');
  return next is((select count(*) from public.workout_releases r join public.workouts w on w.id = r.workout_id where w.slug = 't105-workout'), 1::bigint, 'T-105 no second release was written');
end $$;

-- T-106: every payload precondition raises before anything is written ----------------------------
create or replace function tests.test_t106_program_import_preconditions() returns setof text language plpgsql as $$
declare
  v_w bigint;
  v_p bigint;
  v_draft_ex uuid := tests.make_exercise_release('t106-draft-exercise');
  v_ok jsonb := tests.program_payload(jsonb_build_array(tests.workout_entry('t106-workout')), jsonb_build_array(tests.program_entry('t106-program', 't106-workout')));
begin
  select count(*) into v_w from public.workout_releases;
  select count(*) into v_p from public.program_releases;
  return next throws_like($q$select private.import_program_catalog(tests.program_manifest(), tests.program_payload('[]'::jsonb, '[]'::jsonb))$q$,
    'CONTENT_IMPORT_INVALID: the workouts payload is empty%', 'T-106 an empty workouts array is refused');
  return next throws_like($q$select private.import_program_catalog(tests.program_manifest(), tests.program_payload(jsonb_build_array(tests.workout_entry('t106-dup'), tests.workout_entry('t106-dup')), '[]'::jsonb))$q$,
    'CONTENT_IMPORT_INVALID: duplicate payload keys%', 'T-106 duplicate workout slugs are refused');
  return next throws_like($q$select private.import_program_catalog(tests.program_manifest(), tests.program_payload(jsonb_build_array(tests.workout_entry('t106-unknown', 'not-an-exercise')), '[]'::jsonb))$q$,
    'CONTENT_REFERENCE_MISSING: exercises without a published release%', 'T-106 an unknown exercise slug is refused');
  return next throws_like($q$select private.import_program_catalog(tests.program_manifest(), tests.program_payload(jsonb_build_array(tests.workout_entry('t106-draft', 't106-draft-exercise')), '[]'::jsonb))$q$,
    'CONTENT_REFERENCE_MISSING: exercises without a published release%', 'T-106 an exercise with only a draft release is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{workouts,0,blocks,0,rounds}', '3'::jsonb)),
    'CONTENT_IMPORT_INVALID: workouts breaking the block or item rules%', 'T-106 rounds > 1 on a non-circuit block is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{workouts,0,translations}', '{"ar": {"title": "x", "notes": null}}'::jsonb)),
    'CONTENT_IMPORT_INVALID: entries without both locales%', 'T-106 a single-locale workout is refused (D-003 needs both approved)');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,goal}', '"invented"'::jsonb)),
    'CONTENT_REFERENCE_MISSING: goal codes%', 'T-106 an invented goal code is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,days,0,workout}', '"not-in-payload"'::jsonb)),
    'CONTENT_IMPORT_INVALID: programs with an invalid schedule%', 'T-106 a day scheduling a workout outside the payload is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,days,0,week_number}', '2'::jsonb)),
    'CONTENT_IMPORT_INVALID: programs with an invalid schedule%', 'T-106 a day beyond duration_weeks is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,sessions_per_week}', '2'::jsonb)),
    'CONTENT_IMPORT_INVALID: programs with an invalid schedule%', 'T-106 a week with fewer days than sessions_per_week is refused');
  return next is((select count(*) from public.workout_releases), v_w, 'T-106 no failed precondition wrote a workout release');
  return next is((select count(*) from public.program_releases), v_p, 'T-106 no failed precondition wrote a program release');
end $$;

-- T-107: the program import is a trusted-admin path only (S04-D02) --------------------------------
create or replace function tests.test_t107_program_import_is_trusted_admin_only() returns setof text language plpgsql as $$
begin
  return next is(has_function_privilege('anon', 'private.import_program_catalog(jsonb, jsonb, boolean, boolean)', 'EXECUTE'), false,
    'T-107 anon cannot execute the program import');
  return next is(has_function_privilege('authenticated', 'private.import_program_catalog(jsonb, jsonb, boolean, boolean)', 'EXECUTE'), false,
    'T-107 authenticated cannot execute the program import');
  return next is((select prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'private' and p.proname = 'import_program_catalog'), false,
    'T-107 the program import is security invoker');
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' and p.proname in ('import_program_catalog', 'workout_release_canonical', 'workout_payload_canonical', 'program_release_canonical', 'program_payload_canonical')
      and coalesce(array_to_string(p.proconfig, ','), '') not like '%search_path=%'), 0::bigint,
    'T-107 the import and its canonical helpers pin an empty search_path');
  perform tests.as_user(tests.user_a());
  return next throws_ok($q$select private.import_program_catalog('{}'::jsonb, '{}'::jsonb)$q$, '42501', null,
    'T-107 an authenticated caller is denied at the schema boundary');
  perform tests.as_postgres();
end $$;

-- T-108: ONBOARDING_INCOMPLETE names what is missing with the contract vocabulary -----------------
create or replace function tests.test_t108_onboarding_incomplete_vocabulary() returns setof text language plpgsql as $$
declare
  v_none uuid := gen_random_uuid();
  v_partial uuid := gen_random_uuid();
  v_unsent uuid := gen_random_uuid();
begin
  perform tests.create_user(v_none, 't108-none@example.test');
  perform tests.create_user(v_partial, 't108-partial@example.test');
  insert into public.profiles (user_id, fitness_level) values (v_partial, 'beginner');
  perform tests.create_user(v_unsent, 't108-unsent@example.test');
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_unsent, v.id from public.legal_document_versions v where v.is_current and v.locale = 'en';
  insert into public.user_goals (user_id, goal_id) values (v_unsent, '10000000-0000-4000-8000-000000000003');
  insert into public.profiles (user_id, fitness_level, training_days_per_week) values (v_unsent, 'beginner', 3);

  perform tests.as_user(v_none);
  return next is(tests.error_detail(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release())),
    '{"missing": ["consents", "goal", "fitness_level", "training_days_per_week"]}'::jsonb,
    'T-108 a user with no profile is missing every prerequisite');
  perform tests.as_user(v_partial);
  return next is(tests.error_detail(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release())),
    '{"missing": ["consents", "goal", "training_days_per_week"]}'::jsonb,
    'T-108 a partial profile is missing exactly what it lacks');
  perform tests.as_user(v_unsent);
  return next is(tests.error_detail(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release())),
    '{"missing": ["onboarding_completed_at"]}'::jsonb,
    'T-108 every prerequisite present but the completion never sent reports onboarding_completed_at');
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release()),
    'PT412', 'ONBOARDING_INCOMPLETE', 'T-108 the code and SQLSTATE are unchanged');
  perform tests.as_postgres();
end $$;

-- T-109: the 24-hour session cap on abandon and on records after a terminal state ------------------
create or replace function tests.test_t109_session_cap_and_terminal_records() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid(), tests.day_1(), now() - interval '26 hours');
  v_se uuid;
  v_set uuid := gen_random_uuid();
  v_payload jsonb;
  a jsonb;
  r jsonb;
begin
  perform tests.as_user(tests.user_a());
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 1;
  v_payload := jsonb_build_array(jsonb_build_object('client_set_id', v_set, 'session_exercise_id', v_se, 'set_number', 1,
    'completion_state', 'completed', 'duration_seconds', 30, 'performed_at', now() - interval '25 hours'));
  perform public.record_set_logs(v_cid, v_payload);
  return next throws_ok(format('select public.abandon_workout(%L, now())', v_cid), 'PT422', 'SESSION_DURATION_INVALID',
    'T-109 abandoning 26 hours after the start is refused, not silently clamped');
  return next throws_ok(format('select public.complete_workout(%L, now(), 0)', v_cid), 'PT422', 'SESSION_DURATION_INVALID',
    'T-109 completing 26 hours after the start is refused for the same reason');
  a := public.abandon_workout(v_cid, now() - interval '2 hours');
  return next is((a ->> 'already_abandoned')::boolean, false, 'T-109 abandoning at start + 24 hours exactly is accepted');
  r := public.record_set_logs(v_cid, v_payload);
  return next is(r -> 'results' -> 0 ->> 'outcome', 'unchanged', 'T-109 an identical set replay on an abandoned session is unchanged');
  return next throws_ok(format('select public.record_set_logs(%L, %L::jsonb)', v_cid,
      jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 2,
        'completion_state', 'skipped', 'performed_at', now() - interval '25 hours'))::text),
    'PT409', 'SESSION_NOT_ACTIVE', 'T-109 a new set on an abandoned session is refused');
  perform tests.as_postgres();
end $$;

-- T-110: a retired pinned release keeps serving its enrollment; the entitlement is still re-checked
create or replace function tests.test_t110_retired_pinned_release_keeps_serving() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
  v_cid uuid := gen_random_uuid();
  s jsonb;
  c jsonb;
  v_gated uuid := tests.make_program_release('t110-gated', tests.workout_release_a());
  v_gated_day uuid;
  v_grant uuid;
  -- CNT6: the fixture helpers resolve the published release, so the pinned ids are read before this test retires it.
  v_release uuid := tests.program_release();
  v_day_1 uuid := tests.day_1();
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), v_release);
  perform tests.as_postgres();
  update public.program_releases set status = 'retired' where id = v_release;
  perform tests.as_user(tests.user_a());
  s := public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, v_day_1, now() - interval '20 minutes');
  return next is((s ->> 'created')::boolean, true, 'T-110 a workout starts on the enrollment''s retired release');
  return next is(jsonb_array_length(s -> 'exercises'), 8, 'T-110 the snapshot is taken from the pinned workout release');
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  c := public.complete_workout(v_cid, now(), 900);
  return next is(c ->> 'status', 'completed', 'T-110 the session completes on the retired release');
  perform tests.as_user(tests.user_b());
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_release),
    'PT404', 'RELEASE_NOT_AVAILABLE', 'T-110 a new enrollment into the retired release is still refused');
  perform tests.as_user(tests.user_a());
  return next is((public.leave_program((v_enr ->> 'enrollment_id')::uuid) ->> 'status'), 'abandoned', 'T-110 leaving the retired release works');
  -- The entitlement re-check on start is unchanged.
  perform tests.as_postgres();
  insert into public.program_release_entitlements (program_release_id, entitlement_id) values (v_gated, tests.entitlement_premium());
  update public.program_releases set status = 'published' where id = v_gated;
  select id into v_gated_day from public.program_days where program_release_id = v_gated;
  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference)
  values (tests.user_a(), tests.entitlement_premium(), 'manual_admin', 'T-110') returning id into v_grant;
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), v_gated);
  perform tests.as_postgres();
  update public.user_entitlement_grants set revoked_at = now(), revoke_reason = 'T-110' where id = v_grant;
  perform tests.as_user(tests.user_a());
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr ->> 'enrollment_id', v_gated_day),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-110 a revoked entitlement still blocks the start');
  perform tests.as_postgres();
end $$;

-- T-111: a multi-week launch program runs end to end through the RPCs ------------------------------
create or replace function tests.test_t111_multi_week_program_lifecycle() returns setof text language plpgsql as $$
declare
  v_release uuid := tests.published_program('bodyweight-foundations');
  v_enr jsonb;
  v_day record;
  v_cid uuid;
  s jsonb;
  c jsonb;
  v_completed integer := 0;
  v_first_blocks int[];
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), v_release);
  for v_day in select d.id, d.week_number, d.day_number from public.program_days d where d.program_release_id = v_release order by d.week_number, d.day_number loop
    v_cid := gen_random_uuid();
    s := public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, v_day.id, now());
    if v_day.week_number = 1 and v_day.day_number = 1 then
      select array_agg((e -> 'prescription' -> 'block' ->> 'sort_order')::int order by (e ->> 'sort_order')::int) into v_first_blocks
      from jsonb_array_elements(s -> 'exercises') e;
      return next is(jsonb_array_length(s -> 'exercises'), 8, 'T-111 week 1 day 1 (lower-body-basics) snapshots eight exercises');
      return next is(v_first_blocks, array[1, 1, 1, 2, 2, 2, 2, 3], 'T-111 the snapshot is flattened in block then item order');
      return next is((s -> 'exercises' -> 0 -> 'prescription' -> 'item' ->> 'target_kind'), 'duration', 'T-111 the warmup item is a duration target');
    end if;
    perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
    c := public.complete_workout(v_cid, now(), 0);
    v_completed := v_completed + 1;
    if v_completed < 12 then
      if c -> 'enrollment' ->> 'status' <> 'active' then
        return next fail(format('T-111 the enrollment left active after %s of 12 days', v_completed));
      end if;
    end if;
  end loop;
  return next is(v_completed, 12, 'T-111 all twelve days were started and completed');
  return next is(c -> 'enrollment' ->> 'status', 'completed', 'T-111 the enrollment completes with the twelfth day');
  return next is((select count(*) from public.workout_sessions where user_id = tests.user_a() and status = 'completed'), 12::bigint, 'T-111 twelve completed sessions exist');
  return next is((select count(distinct program_day_id) from public.workout_sessions where user_id = tests.user_a()), 12::bigint, 'T-111 every day was completed once');
  perform tests.as_postgres();
end $$;

-- T-112: the launch content reads S13 needs are visible to a user and only for released rows --------
create or replace function tests.test_t112_launch_content_read_surface() returns setof text language plpgsql as $$
declare
  v_workout uuid := tests.published_workout('kettlebell-conditioning');
begin
  perform tests.as_user(tests.user_a());
  -- CNT6: content 2.0.0 (RFC-0009 §D.4) publishes 38 programmes and 366 workouts.
  return next is((select count(*) from public.program_releases where status = 'published'), 38::bigint, 'T-112 a user sees all 38 published programs');
  return next is((select count(*) from public.program_translations t join public.program_releases r on r.id = t.program_release_id where r.status = 'published' and t.locale = 'ar'), 38::bigint,
    'T-112 every published program has an Arabic title visible to the user');
  return next is((select count(*) from public.workout_releases where status = 'published'), 366::bigint, 'T-112 a user sees all 366 published workouts');
  return next is((select count(*) from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id where b.workout_release_id = v_workout), 8::bigint,
    'T-112 the items of a launch workout are readable through their blocks');
  return next is((select count(*) from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id
    join public.exercise_releases er on er.id = i.exercise_release_id join public.exercise_translations t on t.exercise_release_id = er.id and t.locale = 'en'
    where b.workout_release_id = v_workout), 8::bigint,
    'T-112 every item resolves to a readable published exercise with its translation');
  return next is((select b.rounds from public.workout_blocks b where b.workout_release_id = v_workout and b.block_kind = 'circuit'), 4::smallint,
    'T-112 the circuit block carries its rounds');
  return next is((select count(*) from public.program_days d join public.program_releases r on r.id = d.program_release_id where r.status = 'published'), 891::bigint,
    'T-112 all 891 days of the published releases are readable (823 from 1.3.0 and the CNT5a-c shards, then DR12I: +92 light days on 11 grids, -24 for 6 thirty-day lists of 26 days)');
  perform tests.as_postgres();
end $$;
