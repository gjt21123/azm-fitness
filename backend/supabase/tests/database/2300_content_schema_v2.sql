-- Covers: T-278 to T-286 (CNT3a, RFC-0001 content schema v2 as amended by RFC-0009 §C.1; migration M1,
-- 20261029180001..180004). RFC-0009 reserves T-256..T-277 for CNT3b, so this row numbers after them (CNT3a-D08).
-- Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Runs as postgres unless a test switches role.

-- Payload helpers -----------------------------------------------------------------------------
-- A v2 exercise entry: tests.content_entry() (800) with the RFC-0001 tags, relations and translation fields.
create or replace function tests.v2_entry(
  p_slug text,
  p_difficulty text default 'beginner',
  p_relations jsonb default '{}'::jsonb,
  p_tags jsonb default '{}'::jsonb)
returns jsonb language plpgsql as $$
-- plpgsql, not sql: this file loads before 800_content_import.sql (C order), so the body must not be checked at creation.
begin
  return jsonb_set(jsonb_set(
           (tests.content_entry(p_slug, p_difficulty) - 'alternatives')
             || jsonb_build_object('relations', p_relations) || p_tags,
           '{translations,ar}',
           (tests.content_entry(p_slug, p_difficulty) #> '{translations,ar}')
             || jsonb_build_object('breathing_cue', 'زفير مع الصعود', 'common_mistakes', jsonb_build_array('خطأ أول', 'خطأ ثان'),
                                   'search_aliases', jsonb_build_array('اسم بديل'))),
         '{translations,en}',
         (tests.content_entry(p_slug, p_difficulty) #> '{translations,en}')
           || jsonb_build_object('breathing_cue', 'Breathe out on the way up', 'common_mistakes', jsonb_build_array('First', 'Second'),
                                 'search_aliases', jsonb_build_array('alias one', 'alias two')));
end $$;

-- The published release of an exercise by slug.
create or replace function tests.published_exercise(p_slug text) returns uuid language sql stable as $$
  select r.id from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
  where x.slug = p_slug and r.status = 'published'
$$;

-- T-278: the closed sets, the tag columns and the reference rows ------------------------------------
create or replace function tests.test_t278_schema_and_reference_rows() returns setof text language plpgsql as $$
begin
  return next is(enum_range(null::public.impact_level)::text, '{none,low,high}', 'T-278 impact_level (RFC-0001 §A)');
  return next is(enum_range(null::public.noise_level)::text, '{quiet,moderate,loud}', 'T-278 noise_level');
  return next is(enum_range(null::public.space_need)::text, '{mat,two_metres,large}', 'T-278 space_need');
  return next is(enum_range(null::public.joint_area)::text, '{knee,hip,ankle,lower_back,shoulder,wrist,neck}', 'T-278 joint_area');
  return next is(enum_range(null::public.exercise_relation_kind)::text,
    '{regression,progression,no_equipment_swap,joint_friendly_swap,similar}', 'T-278 exercise_relation_kind with amendment 1 (similar)');
  return next is((select count(*) from information_schema.columns
    where table_schema = 'public' and table_name = 'exercise_releases'
      and column_name in ('impact', 'noise', 'space', 'per_side') and is_nullable = 'NO' and column_default is null), 4::bigint,
    'T-278 impact, noise, space and per_side are not null with no default: new content must state them (RFC-0001 rollout step 2)');
  return next is((select is_nullable from information_schema.columns
    where table_schema = 'public' and table_name = 'exercise_releases' and column_name = 'pregnancy_safe'), 'YES',
    'T-278 pregnancy_safe is nullable: null means not reviewed (RFC-0001 Q-2)');
  return next is((select column_default from information_schema.columns
    where table_schema = 'public' and table_name = 'workout_items' and column_name = 'per_side'), 'false',
    'T-278 workout_items.per_side defaults to false (RFC-0001 §D)');
  return next is((select string_agg(code, ',' order by sort_order) from public.muscle_groups where sort_order > 11),
    'obliques,hip_flexors,adductors,glute_medius,lats,upper_back,lower_back,forearms,neck',
    'T-278 the seven RFC-0001 §C codes and amendment 3 (forearms, neck) follow the eleven launch codes');
  return next is((select count(*) from public.muscle_groups g where g.is_active
    and (select count(*) from public.muscle_group_translations t where t.muscle_group_id = g.id and t.locale in ('ar', 'en')) = 2), 20::bigint,
    'T-278 all twenty muscle codes are active with an Arabic and an English label');
  return next is((select is_active from public.muscle_groups where code = 'back'), true,
    'T-278 back stays active as the parent code (RFC-0001 Q-4)');
  return next is((select name from public.muscle_group_translations t join public.muscle_groups g on g.id = t.muscle_group_id
    where g.code = 'obliques' and t.locale = 'ar'), 'عضلات الخصر الجانبية', 'T-278 the Arabic label is the RFC''s');
end $$;

-- T-279: the 1.1.0 backfill on the development data ---------------------------------------------------
-- CNT6: the v2 import re-released the thirty 1.1.0 entries (RFC-0009 §D.4), so the backfill invariants hold for the 1.1.0
-- releases (published on a database seeded from 1.x, retired on development since CNT6) and the 1.x rows under them.
create or replace function tests.test_t279_backfill_invariants() returns setof text language plpgsql as $$
begin
  return next is((select string_agg(x.slug, ',' order by x.slug) from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where r.published_by = 'content-import 1.1.0' and r.per_side),
    'bird-dog,dead-bug,forward-lunge,reverse-lunge,side-plank,step-up',
    'T-279 per_side is true exactly for the interim PER_SIDE list of programs.mjs');
  return next is((select count(*) from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where r.published_by = 'content-import 1.1.0' and private.exercise_v1_tags(x.slug) is null), 0::bigint, 'T-279 every 1.1.0 exercise has a reviewed v1 mapping');
  return next is((select count(*) from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where r.published_by = 'content-import 1.1.0' and (r.impact::text <> private.exercise_v1_tags(x.slug) ->> 'impact'
       or r.noise::text <> private.exercise_v1_tags(x.slug) ->> 'noise'
       or r.space::text <> private.exercise_v1_tags(x.slug) ->> 'space'
       or r.per_side <> (private.exercise_v1_tags(x.slug) ->> 'per_side')::boolean
       or r.pregnancy_safe is not null)), 0::bigint,
    'T-279 every 1.1.0 release carries the mapped tags, and pregnancy_safe stays null (not reviewed)');
  return next is((select count(*) from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where r.published_by = 'content-import 1.1.0' and (select coalesce(jsonb_agg(j.joint::text order by j.joint::text), '[]'::jsonb) from public.exercise_joint_loads j where j.exercise_release_id = r.id)
          <> (select coalesce(jsonb_agg(v order by v), '[]'::jsonb) from jsonb_array_elements_text(private.exercise_v1_tags(x.slug) -> 'joint_loads') v)),
    0::bigint, 'T-279 joint loads equal the mapping');
  return next ok((select count(*) from public.exercise_joint_loads where joint = 'knee') >= 8,
    'T-279 the knee-loading movements are not marked knee-friendly');
  return next is((select count(*) from public.exercise_relations er join public.exercise_releases r on r.id = er.exercise_release_id
    where r.published_by = 'content-import 1.1.0' and er.relation_kind <> 'similar'), 0::bigint,
    'T-279 the untyped 1.1.0 alternatives became similar relations only (CNT3a-D04)');
  return next is((select count(*) from (
      select a.exercise_release_id, a.alternative_exercise_id, a.sort_order from public.exercise_alternatives a
        join public.exercise_releases r on r.id = a.exercise_release_id where r.published_by = 'content-import 1.1.0'
      except select exercise_release_id, related_exercise_id, sort_order from public.exercise_relations) d), 0::bigint,
    'T-279 every 1.1.0 alternative is a relation at the same position');
  return next is((select count(*) from (
      select exercise_release_id, related_exercise_id from public.exercise_relations
      except select exercise_release_id, alternative_exercise_id from public.exercise_alternatives) d), 0::bigint,
    'T-279 exercise_alternatives equals the distinct union of relations (RFC-0001 §B compatibility)');
  return next is((select count(*) from public.workout_items i join public.exercise_releases er on er.id = i.exercise_release_id
    where i.per_side <> er.per_side), 0::bigint, 'T-279 every workout item took its exercise''s per_side');
  return next ok((select count(*) from public.workout_items where per_side) > 0, 'T-279 the per-leg items now say so in data');
  return next is((select count(*) from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id
    join public.workout_releases wr on wr.id = b.workout_release_id
    where wr.published_by like 'program-import 1.%' and i.target_rpe is not null), 0::bigint, 'T-279 no 1.x item has an effort ceiling');
  return next is((select count(*) from public.exercise_translations t join public.exercise_releases r on r.id = t.exercise_release_id
    where r.published_by = 'content-import 1.1.0' and (t.breathing_cue is not null or t.common_mistakes <> '{}' or t.search_aliases <> '{}'
       or t.coach_reviewed_by is not null or t.physio_reviewed_by is not null)), 0::bigint,
    'T-279 the 1.1.0 translations have no v2 text and no coach or physiotherapist sign-off in data');
end $$;

-- T-280: RLS on the two new children ---------------------------------------------------------------------
create or replace function tests.test_t280_new_children_rls() returns setof text language plpgsql as $$
declare
  v_draft uuid := tests.make_exercise_release('t280-draft');
  v_pub bigint;
begin
  insert into public.exercise_joint_loads (exercise_release_id, joint) values (v_draft, 'knee');
  insert into public.exercise_relations (exercise_release_id, relation_kind, related_exercise_id, sort_order)
  values (v_draft, 'regression', tests.exercise_squat(), 1);
  -- CNT6: retired releases stay readable (pinned enrolments, S14-D06); the policy hides drafts only.
  select count(*) into v_pub from public.exercise_relations er join public.exercise_releases r on r.id = er.exercise_release_id where r.status <> 'draft';

  perform tests.as_user(tests.user_a());
  return next ok((select count(*) from public.exercise_joint_loads) > 0, 'T-280 authenticated reads joint loads of published releases');
  return next is((select count(*) from public.exercise_relations), v_pub, 'T-280 authenticated reads every relation of a published or retired release');
  return next is((select count(*) from public.exercise_joint_loads where exercise_release_id = v_draft), 0::bigint,
    'T-280 a draft release''s joint loads are hidden');
  return next is((select count(*) from public.exercise_relations where exercise_release_id = v_draft), 0::bigint,
    'T-280 a draft release''s relations are hidden');
  return next throws_ok(format($q$insert into public.exercise_joint_loads (exercise_release_id, joint) values (%L, 'hip')$q$, tests.release_squat()),
    '42501', null, 'T-280 authenticated cannot insert a joint load');
  return next throws_ok($q$update public.exercise_relations set sort_order = 9$q$, '42501', null, 'T-280 authenticated cannot update a relation');
  return next throws_ok($q$delete from public.exercise_joint_loads$q$, '42501', null, 'T-280 authenticated cannot delete a joint load');
  return next throws_ok($q$delete from public.exercise_relations$q$, '42501', null, 'T-280 authenticated cannot delete a relation');
  perform tests.as_anon();
  return next throws_ok('select 1 from public.exercise_joint_loads', '42501', null, 'T-280 anon cannot read joint loads');
  return next throws_ok('select 1 from public.exercise_relations', '42501', null, 'T-280 anon cannot read relations');
  perform tests.as_postgres();
end $$;

-- T-281: guards and constraints ------------------------------------------------------------------------
create or replace function tests.test_t281_guards_and_constraints() returns setof text language plpgsql as $$
declare
  v_rel uuid := tests.make_exercise_release('t281-alpha');
  v_w uuid := tests.make_workout_release('t281-workout', tests.release_squat());
begin
  -- While the release is a draft every child may change, but no relation may point at its own exercise.
  return next lives_ok(format($q$insert into public.exercise_joint_loads (exercise_release_id, joint) values (%L, 'wrist')$q$, v_rel),
    'T-281 a draft takes a joint load');
  return next lives_ok(format($q$insert into public.exercise_relations (exercise_release_id, relation_kind, related_exercise_id, sort_order)
      values (%L, 'similar', %L, 1)$q$, v_rel, tests.exercise_squat()), 'T-281 a draft takes a relation');
  return next throws_ok(format($q$insert into public.exercise_relations (exercise_release_id, relation_kind, related_exercise_id, sort_order)
      values (%L, 'regression', (select exercise_id from public.exercise_releases where id = %L), 1)$q$, v_rel, v_rel),
    'P0001', 'ALTERNATIVE_INVALID', 'T-281 a self-referencing relation is refused');
  return next throws_ok(format($q$insert into public.exercise_relations (exercise_release_id, relation_kind, related_exercise_id, sort_order)
      values (%L, 'similar', %L, 1)$q$, v_rel, tests.exercise_plank()),
    '23505', null, 'T-281 one position per kind');
  return next throws_ok(format($q$update public.exercise_translations set common_mistakes = array['1','2','3','4','5','6'] where exercise_release_id = %L$q$, v_rel),
    '23514', null, 'T-281 at most five common mistakes');
  return next throws_ok(format($q$update public.exercise_translations set search_aliases = array['1','2','3','4','5','6'] where exercise_release_id = %L$q$, v_rel),
    '23514', null, 'T-281 at most five search aliases');
  return next throws_ok(format($q$update public.exercise_translations set breathing_cue = repeat('x', 201) where exercise_release_id = %L$q$, v_rel),
    '23514', null, 'T-281 a breathing cue is at most 200 characters (amendment 2)');
  return next throws_ok(format($q$update public.exercise_translations set coach_reviewed_by = 'coach' where exercise_release_id = %L$q$, v_rel),
    '23514', null, 'T-281 a coach reviewer needs a review time');
  return next throws_ok(format($q$update public.exercise_translations set physio_reviewed_at = now() where exercise_release_id = %L$q$, v_rel),
    '23514', null, 'T-281 a physiotherapist review time needs a reviewer');
  return next throws_ok(format($q$update public.workout_items set target_rpe = 11 where workout_block_id in (select id from public.workout_blocks where workout_release_id = %L)$q$, v_w),
    '23514', null, 'T-281 target_rpe above 10 is refused');
  return next throws_ok(format($q$update public.workout_items set target_rpe = 0 where workout_block_id in (select id from public.workout_blocks where workout_release_id = %L)$q$, v_w),
    '23514', null, 'T-281 target_rpe below 1 is refused');
  return next lives_ok(format($q$update public.workout_items set target_rpe = 8, per_side = true where workout_block_id in (select id from public.workout_blocks where workout_release_id = %L)$q$, v_w),
    'T-281 a draft item takes per_side and target_rpe');

  -- Once published, nothing RFC-0001 added can change.
  update public.exercise_releases set status = 'published' where id = v_rel;
  return next throws_ok(format($q$update public.exercise_releases set impact = 'high' where id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published tag is immutable');
  return next throws_ok(format($q$update public.exercise_releases set pregnancy_safe = true where id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 pregnancy_safe of a published release is immutable');
  return next throws_ok(format($q$insert into public.exercise_joint_loads (exercise_release_id, joint) values (%L, 'knee')$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published release takes no new joint load');
  return next throws_ok(format($q$delete from public.exercise_joint_loads where exercise_release_id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published joint load cannot be deleted');
  return next throws_ok(format($q$update public.exercise_relations set relation_kind = 'progression' where exercise_release_id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published relation cannot change kind');
  return next throws_ok(format($q$delete from public.exercise_relations where exercise_release_id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published relation cannot be deleted');
  return next throws_ok(format($q$update public.exercise_translations set common_mistakes = array['x'] where exercise_release_id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 published common mistakes are immutable');
  return next throws_ok(format($q$update public.exercise_translations set coach_reviewed_by = 'coach', coach_reviewed_at = now() where exercise_release_id = %L$q$, v_rel),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a sign-off cannot be stamped on a published release; it is a new release');
  return next throws_ok(format($q$update public.workout_items set per_side = not per_side where workout_block_id in (select id from public.workout_blocks where workout_release_id = %L)$q$, tests.workout_release_a()),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published item''s per_side is immutable');
  return next throws_ok(format($q$update public.workout_items set target_rpe = 7 where workout_block_id in (select id from public.workout_blocks where workout_release_id = %L)$q$, tests.workout_release_a()),
    'P0001', 'RELEASE_IMMUTABLE', 'T-281 a published item''s target_rpe is immutable');
end $$;

-- T-282: a v2 payload is imported with every RFC-0001 field, is idempotent and re-releases on change ------
create or replace function tests.test_t282_v2_import_writes_every_field() returns setof text language plpgsql as $$
declare
  v_wall jsonb := tests.v2_entry('t282-wall', 'beginner', '{}'::jsonb, '{"joint_loads": ["knee"]}'::jsonb);
  v_main jsonb := tests.v2_entry('t282-main', 'intermediate',
    '{"regression": ["t282-wall"], "progression": [], "joint_friendly_swap": ["t282-wall"], "similar": ["bodyweight-squat"]}'::jsonb,
    '{"impact": "low", "noise": "moderate", "space": "two_metres", "per_side": true, "joint_loads": ["knee", "hip"]}'::jsonb);
  v_rel uuid;
  v_summary text;
begin
  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(v_main, v_wall), false, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=2 updated=0 skipped=0 blocked=0 variant=placeholder', 'T-282 both v2 entries are created (payload order does not matter)');
  v_rel := tests.published_exercise('t282-main');
  return next is((select impact::text || '/' || noise::text || '/' || space::text || '/' || per_side::text || '/' || coalesce(pregnancy_safe::text, 'null')
    from public.exercise_releases where id = v_rel), 'low/moderate/two_metres/true/null', 'T-282 the tags are stored on the release');
  return next is((select string_agg(joint::text, ',' order by joint) from public.exercise_joint_loads where exercise_release_id = v_rel),
    'knee,hip', 'T-282 the joint loads are stored');
  return next is((select string_agg(er.relation_kind::text || ':' || x.slug || ':' || er.sort_order, ',' order by er.relation_kind, er.sort_order)
    from public.exercise_relations er join public.exercises x on x.id = er.related_exercise_id where er.exercise_release_id = v_rel),
    'regression:t282-wall:1,joint_friendly_swap:t282-wall:1,similar:bodyweight-squat:1',
    'T-282 a pair may carry several kinds, and a published exercise outside the payload is a valid target');
  return next is((select string_agg(x.slug || ':' || a.sort_order, ',' order by a.sort_order)
    from public.exercise_alternatives a join public.exercises x on x.id = a.alternative_exercise_id where a.exercise_release_id = v_rel),
    't282-wall:1,bodyweight-squat:2', 'T-282 exercise_alternatives is the distinct union ordered by kind then sort_order');
  return next is((select breathing_cue || '|' || array_to_string(common_mistakes, ';') || '|' || array_to_string(search_aliases, ';')
    from public.exercise_translations where exercise_release_id = v_rel and locale = 'en'),
    'Breathe out on the way up|First;Second|alias one;alias two', 'T-282 the translation fields are stored');
  return next is((select count(*) from public.exercise_translations where exercise_release_id = v_rel
    and coach_reviewed_by = 'tests-coach' and coach_reviewed_at is not null and physio_reviewed_by is null and physio_reviewed_at is null), 2::bigint,
    'T-282 the coach review is recorded in data on both locales; no physiotherapist review is invented');

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(v_main, v_wall), false, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=0 updated=0 skipped=2 blocked=0 variant=placeholder', 'T-282 an unchanged v2 payload is skipped');

  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_main || '{"noise": "quiet"}'::jsonb, v_wall)),
    'CONTENT_IMPORT_BLOCKED%', 'T-282 a changed tag is part of the fingerprint');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_main, '{joint_loads}', '["knee"]'), v_wall)),
    'CONTENT_IMPORT_BLOCKED%', 'T-282 a changed joint load is part of the fingerprint');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_main, '{relations,similar}', '["wall-sit"]'), v_wall)),
    'CONTENT_IMPORT_BLOCKED%', 'T-282 a changed relation is part of the fingerprint');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_main, '{translations,ar,breathing_cue}', '"شهيق"'), v_wall)),
    'CONTENT_IMPORT_BLOCKED%', 'T-282 a changed breathing cue is part of the fingerprint');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_main, '{review,coach_reviewed_by}', '"another-coach"'), v_wall)),
    'CONTENT_IMPORT_BLOCKED%', 'T-282 a sign-off is part of the fingerprint, so signing is a new release');

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(),
    jsonb_build_array(v_main || '{"noise": "quiet"}'::jsonb, v_wall), false, true)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=0 updated=1 skipped=1 blocked=0 variant=placeholder', 'T-282 allow_new_release supersedes only the changed entry');
  return next is((select noise::text || '/' || release_number from public.exercise_releases where id = tests.published_exercise('t282-main')),
    'quiet/2', 'T-282 release 2 carries the new tag');
  return next is((select noise::text from public.exercise_releases where id = v_rel), 'moderate', 'T-282 the retired release keeps its tag');
  return next is((select count(*) from public.exercise_relations where exercise_release_id = tests.published_exercise('t282-main')), 3::bigint,
    'T-282 release 2 carries its own relations');
end $$;

-- T-283: every RFC-0001 import precondition raises before a row is written ----------------------------
create or replace function tests.test_t283_v2_import_preconditions() returns setof text language plpgsql as $$
declare
  v_before bigint;
  v_ok jsonb := tests.v2_entry('t283-ok');
begin
  select count(*) into v_before from public.exercise_releases;
  return next lives_ok(format($q$select * from private.import_exercise_catalog(tests.content_manifest(), %L::jsonb, true)$q$, jsonb_build_array(v_ok)),
    'T-283 the base entry passes every precondition');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$, jsonb_build_array(v_ok - 'impact')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-283 a missing tag is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$, jsonb_build_array(v_ok - 'joint_loads')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-283 missing joint loads are refused (an empty list must be stated)');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$, jsonb_build_array(v_ok || '{"noise": "silent"}')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-283 a value outside the closed set is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$, jsonb_build_array(v_ok || '{"per_side": "yes"}')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-283 a non-boolean per_side is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$, jsonb_build_array(v_ok || '{"joint_loads": ["elbow"]}')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-283 an unknown joint is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$, jsonb_build_array(v_ok || '{"joint_loads": ["knee", "knee"]}')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-283 a duplicate joint is refused');
  update public.muscle_groups set is_active = false where code = 'neck';
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"muscles": [{"code": "neck", "role": "primary"}]}')),
    'CONTENT_REFERENCE_MISSING: muscle group codes%', 'T-283 an inactive muscle code is refused (S04-D18)');
  update public.muscle_groups set is_active = true where code = 'neck';
  return next lives_ok(format($q$select * from private.import_exercise_catalog(tests.content_manifest(), %L::jsonb, true)$q$,
      jsonb_build_array(v_ok || '{"muscles": [{"code": "neck", "role": "primary"}, {"code": "forearms", "role": "secondary"}]}')),
    'T-283 the amendment-3 codes are accepted while active');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"relations": {"regression": ["t283-ok"]}}')),
    'CONTENT_IMPORT_INVALID: unresolved or self-referencing alternatives or relations%', 'T-283 a self relation is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"relations": {"similar": ["no-such-exercise"]}}')),
    'CONTENT_IMPORT_INVALID: unresolved or self-referencing alternatives or relations%', 'T-283 a dangling relation is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"relations": {"harder": ["push-up"]}}')),
    'CONTENT_IMPORT_INVALID: entries with malformed relations%', 'T-283 an unknown relation kind is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"relations": {"similar": ["push-up", "push-up"]}}')),
    'CONTENT_IMPORT_INVALID: entries with malformed relations%', 'T-283 a duplicate target inside a kind is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"relations": {"similar": ["push-up"]}, "alternatives": ["plank"]}')),
    'CONTENT_IMPORT_INVALID: entries with malformed relations%', 'T-283 alternatives and relations together are refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"relations": {"regression": ["push-up"]}}')),
    'CONTENT_IMPORT_INVALID: relations breaking the difficulty or equipment rule%', 'T-283 a regression to a harder exercise is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_ok, '{difficulty}', '"advanced"') || '{"relations": {"progression": ["bodyweight-squat"]}}')),
    'CONTENT_IMPORT_INVALID: relations breaking the difficulty or equipment rule%', 'T-283 a progression to an easier exercise is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_ok, '{difficulty}', '"advanced"') || '{"relations": {"no_equipment_swap": ["kettlebell-swing"]}}')),
    'CONTENT_IMPORT_INVALID: relations breaking the difficulty or equipment rule%', 'T-283 a no-equipment swap that needs equipment is refused');
  return next lives_ok(format($q$select * from private.import_exercise_catalog(tests.content_manifest(), %L::jsonb, true)$q$,
      jsonb_build_array(v_ok || '{"relations": {"progression": ["push-up"], "no_equipment_swap": ["wall-sit"], "joint_friendly_swap": ["glute-bridge"]}}')),
    'T-283 a harder progression and an equipment-free swap are accepted');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"pregnancy_safe": true}')),
    'CONTENT_IMPORT_INVALID: pregnancy_safe stated without a physiotherapist review%', 'T-283 pregnancy_safe without physiotherapist provenance is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok || '{"pregnancy_safe": false}')),
    'CONTENT_IMPORT_INVALID: pregnancy_safe stated without a physiotherapist review%', 'T-283 false needs the same provenance as true');
  return next lives_ok(format($q$select * from private.import_exercise_catalog(tests.content_manifest(), %L::jsonb, true)$q$,
      jsonb_build_array(v_ok || '{"pregnancy_safe": false, "review": {"coach_reviewed_by": "tests-coach", "physio_reviewed_by": "tests-physio"}}')),
    'T-283 a physiotherapist review allows pregnancy_safe');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_ok, '{translations,en,common_mistakes}', '["only one"]'))),
    'CONTENT_IMPORT_INVALID: translations breaking the v2 limits or locale parity%', 'T-283 common mistakes must match across locales');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok #- '{translations,ar,breathing_cue}')),
    'CONTENT_IMPORT_INVALID: translations breaking the v2 limits or locale parity%', 'T-283 a breathing cue in one locale only is refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_ok, '{translations,en,search_aliases}', '["1","2","3","4","5","6"]'))),
    'CONTENT_IMPORT_INVALID: translations breaking the v2 limits or locale parity%', 'T-283 more than five aliases are refused');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_ok, '{translations,en,breathing_cue}', to_jsonb(repeat('x', 201))))),
    'CONTENT_IMPORT_INVALID: translations breaking the v2 limits or locale parity%', 'T-283 a breathing cue over 200 characters is refused');
  update private.runtime_config set value = 'staging' where key = 'environment';
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_ok #- '{review,coach_reviewed_by}')),
    'CONTENT_IMPORT_INVALID: entries without a coach review%', 'T-283 outside development an unsigned entry is refused (RFC-0001 §F)');
  update private.runtime_config set value = 'development' where key = 'environment';
  return next lives_ok(format($q$select * from private.import_exercise_catalog(tests.content_manifest(), %L::jsonb, true)$q$,
      jsonb_build_array(v_ok #- '{review,coach_reviewed_by}')),
    'T-283 development accepts an unsigned (AI-drafted) entry');
  return next is((select count(*) from public.exercise_releases), v_before, 'T-283 no refused or dry-run import wrote a row');
end $$;

-- T-284: the v1 path is normalised, so 1.1.0 payloads keep replaying ----------------------------------
create or replace function tests.test_t284_v1_normalisation() returns setof text language plpgsql as $$
declare
  v_n jsonb := private.exercise_entry_normalized('{"slug": "plank", "alternatives": ["dead-bug", "side-plank"]}'::jsonb, true);
begin
  return next is(v_n ->> 'impact', 'none', 'T-284 a v1 entry takes its mapped impact');
  return next is(v_n -> 'joint_loads', '["shoulder"]'::jsonb, 'T-284 a v1 entry takes its mapped joint loads');
  return next is(v_n -> 'pregnancy_safe', 'null'::jsonb, 'T-284 the mapping never sets pregnancy_safe');
  return next is(v_n -> 'relations', '{"similar": ["dead-bug", "side-plank"]}'::jsonb, 'T-284 v1 alternatives become similar relations in order');
  return next is(private.exercise_entry_normalized('{"slug": "plank", "alternatives": []}'::jsonb, false) ? 'impact', false,
    'T-284 a non-1.x payload is never backfilled');
  return next is(private.exercise_entry_normalized('{"slug": "plank", "impact": "low"}'::jsonb, true) ->> 'impact', 'low',
    'T-284 a tag stated in a v1 entry wins over the mapping');
  return next is(private.exercise_entry_normalized('{"slug": "t284-unknown"}'::jsonb, true) ? 'impact', false,
    'T-284 an unmapped slug gets no tags');
  return next throws_like(format($q$select private.import_exercise_catalog(%L::jsonb, %L::jsonb)$q$,
      tests.content_manifest() || '{"content_version": "1.2.0"}', jsonb_build_array(tests.content_entry('t284-unknown') - 'impact')),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-284 a v1 entry outside the mapping must state its tags');
  -- Every published 1.1.0 release equals its normalised v1 form, which is why the seed 010 replay is skipped.
  return next is((select count(*) from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where r.published_by = 'content-import 1.1.0' -- CNT6: the 1.1.0 releases; the v2 releases carry their shard tags
      and (private.exercise_release_canonical(r.id) -> 'tags')
          <> (private.exercise_payload_canonical(private.exercise_entry_normalized(jsonb_build_object('slug', x.slug, 'difficulty', r.difficulty), true), '[]'::jsonb) -> 'tags')),
    0::bigint, 'T-284 the stored tags of every 1.1.0 release equal the canonical v1 mapping');
end $$;

-- T-285: the program import's per-side and effort rules (RFC-0001 §D) -----------------------------------
create or replace function tests.test_t285_program_import_per_side_rpe() returns setof text language plpgsql as $$
declare
  v_lunge jsonb := jsonb_set(tests.workout_entry('t285-lunge', 'forward-lunge'), '{blocks,0,items,0,target_rpe}', '8');
  v_summary text;
begin
  perform private.import_program_catalog(tests.program_manifest(), tests.program_payload(jsonb_build_array(v_lunge), '[]'::jsonb), false, false);
  return next is((select i.per_side::text || '/' || i.target_rpe from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id
    where b.workout_release_id = tests.published_workout('t285-lunge')), 'true/8',
    'T-285 an unstated per_side takes the exercise''s (forward-lunge), and target_rpe is stored');
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), tests.program_payload(jsonb_build_array(v_lunge), '[]'::jsonb), true, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=0 skipped=1; programs created=0 updated=0 skipped=0; blocked=0',
    'T-285 the replay is skipped: the derived per_side is in the fingerprint on both sides');
  return next is((select action from private.import_program_catalog(tests.program_manifest(),
      tests.program_payload(jsonb_build_array(jsonb_set(v_lunge, '{blocks,0,items,0,per_side}', 'true')), '[]'::jsonb), true, false)
    where scope = 'workout'), 'skipped', 'T-285 stating the same per_side changes nothing');
  return next is((select action from private.import_program_catalog(tests.program_manifest(),
      tests.program_payload(jsonb_build_array(jsonb_set(v_lunge, '{blocks,0,items,0,target_rpe}', '9')), '[]'::jsonb), true, false)
    where scope = 'workout'), 'blocked', 'T-285 a changed target_rpe is a new workout release');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$,
      tests.program_payload(jsonb_build_array(jsonb_set(tests.workout_entry('t285-squat'), '{blocks,0,items,0,per_side}', 'true')), '[]'::jsonb)),
    'CONTENT_IMPORT_INVALID: items whose per_side differs from their exercise without per_side_override%',
    'T-285 a per_side that differs from the exercise is refused');
  return next lives_ok(format($q$select * from private.import_program_catalog(tests.program_manifest(), %L::jsonb, true)$q$,
      tests.program_payload(jsonb_build_array(jsonb_set(jsonb_set(tests.workout_entry('t285-squat'), '{blocks,0,items,0,per_side}', 'true'),
        '{blocks,0,items,0,per_side_override}', 'true')), '[]'::jsonb)),
    'T-285 per_side_override makes the difference deliberate');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$,
      tests.program_payload(jsonb_build_array(jsonb_set(tests.workout_entry('t285-rpe'), '{blocks,0,items,0,target_rpe}', '11')), '[]'::jsonb)),
    'CONTENT_IMPORT_INVALID: workouts with an invalid per_side, per_side_override or target_rpe%', 'T-285 target_rpe 11 is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$,
      tests.program_payload(jsonb_build_array(jsonb_set(tests.workout_entry('t285-rpe'), '{blocks,0,items,0,target_rpe}', '7.5')), '[]'::jsonb)),
    'CONTENT_IMPORT_INVALID: workouts with an invalid per_side, per_side_override or target_rpe%', 'T-285 a fractional target_rpe is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$,
      tests.program_payload(jsonb_build_array(jsonb_set(tests.workout_entry('t285-rpe'), '{blocks,0,items,0,target_rpe}', '"8"')), '[]'::jsonb)),
    'CONTENT_IMPORT_INVALID: workouts with an invalid per_side, per_side_override or target_rpe%', 'T-285 a string target_rpe is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$,
      tests.program_payload(jsonb_build_array(jsonb_set(tests.workout_entry('t285-rpe'), '{blocks,0,items,0,per_side}', '"left"')), '[]'::jsonb)),
    'CONTENT_IMPORT_INVALID: workouts with an invalid per_side, per_side_override or target_rpe%', 'T-285 a non-boolean per_side is refused');
  return next is((select count(*) from public.workouts where slug in ('t285-squat', 't285-rpe')), 0::bigint, 'T-285 no refused import wrote a workout');
end $$;

-- T-286: snapshot version 3 and substitution through every relation kind --------------------------------
create or replace function tests.test_t286_snapshot_v3_and_substitutions() returns setof text language plpgsql as $$
declare
  v_main jsonb := tests.v2_entry('t286-main', 'beginner',
    '{"progression": ["push-up"], "joint_friendly_swap": ["wall-sit"], "similar": []}'::jsonb);
  v_workout jsonb := tests.workout_entry('t286-workout', 't286-main');
  v_item uuid;
  v_lunge_item uuid := gen_random_uuid();
  v_rel uuid;
  v_s jsonb;
begin
  perform private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(v_main), false, false);
  v_workout := jsonb_set(v_workout, '{blocks,0,items}', (v_workout #> '{blocks,0,items}') || jsonb_build_array(jsonb_build_object(
    'id', v_lunge_item, 'sort_order', 2, 'exercise', 'reverse-lunge', 'target_kind', 'reps',
    'target_min', 8, 'target_max', null, 'sets', 2, 'rest_seconds', 30, 'tempo', null, 'target_rpe', 7)));
  v_item := (v_workout #>> '{blocks,0,items,0,id}')::uuid;
  perform private.import_program_catalog(tests.program_manifest(), tests.program_payload(jsonb_build_array(v_workout), '[]'::jsonb), false, false);
  v_rel := tests.published_workout('t286-workout');
  insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order)
  select r.workout_id, 'core', 'advanced',
         (select coalesce(max(l.sort_order), 0) + 1 from public.free_workout_listings l where l.focus = 'core' and l.difficulty = 'advanced')
  from public.workout_releases r where r.id = v_rel;

  perform tests.as_user(tests.user_a());
  return next throws_like(format($q$select public.start_free_workout(gen_random_uuid(), %L, now() - interval '5 minutes', %L::jsonb)$q$,
      v_rel, jsonb_build_array(jsonb_build_object('workout_item_id', v_item, 'exercise_id', tests.exercise_glute_bridge()))),
    '%SUBSTITUTION_INVALID%', 'T-286 a substitution that is no relation of the exercise is refused');
  v_s := public.start_free_workout(gen_random_uuid(), v_rel, now() - interval '5 minutes',
    jsonb_build_array(jsonb_build_object('workout_item_id', v_item,
      'exercise_id', (select id from public.exercises where slug = 'push-up'))));
  perform tests.as_postgres();
  return next is((select x.slug from public.session_exercises e join public.exercise_releases r on r.id = e.exercise_release_id
    join public.exercises x on x.id = r.exercise_id
    where e.session_id = (v_s ->> 'session_id')::uuid and e.workout_item_id = v_item), 'push-up',
    'T-286 a progression is an accepted substitution (alternatives are the union of every relation kind)');
  return next is((select prescription -> 'item' from public.session_exercises
    where session_id = (v_s ->> 'session_id')::uuid and workout_item_id = v_lunge_item),
    '{"sort_order": 2, "target_kind": "reps", "target_min": 8.00, "target_max": null, "sets": 2, "rest_seconds": 30, "tempo": null, "per_side": true, "target_rpe": 7}'::jsonb,
    'T-286 the snapshot item carries per_side and target_rpe');
  return next is((select count(*) from public.session_exercises
    where session_id = (v_s ->> 'session_id')::uuid and (prescription ->> 'snapshot_version')::int <> 3), 0::bigint,
    'T-286 every row of a new catalog session is snapshot version 3');
  return next is((select prescription -> 'item' ->> 'per_side' from public.session_exercises
    where session_id = (v_s ->> 'session_id')::uuid and workout_item_id = v_item), 'false',
    'T-286 a substituted item keeps the prescription''s per_side');
end $$;
