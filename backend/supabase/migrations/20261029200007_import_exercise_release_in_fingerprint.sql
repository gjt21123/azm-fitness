-- CNT3b, RFC-0009 M8 (§A finding 3, §C.3, Q-14; D-056): DOC7-F01, workouts pinned to retired exercise releases.
--
-- private.workout_release_canonical() fingerprinted an item by its exercise slug only. When an exercise was
-- re-released (`p_allow_new_release`), its old release was retired, yet the programme import reported every workout
-- naming it `skipped`, so the workout kept pointing at the retired release and its preview and player showed the old
-- name, steps and media while the catalog showed the new ones.
--
-- Fix: both canonical shapes add the item's **exercise release number**:
--   * the database side, the release number of the exercise release the stored item references;
--   * the payload side, the release number of the exercise's current published release (the one an import would
--     write).
-- A re-released exercise therefore changes the fingerprint of every workout that uses it: under
-- `p_allow_new_release` the workout is `updated` (a new release pointing at the new exercise release) and, because
-- a programme's fingerprint carries its workouts' fingerprints, so are the programmes that schedule it; without the
-- flag they are `blocked`. Unchanged content still replays `skipped`, because every stored item references its
-- exercise's published release (T-275, T-276). Enrolled users keep their pinned programme release (S14-D06).
-- The bodies are 20261029180004's with the one added key; nothing else changes. Published releases are never
-- edited. This lands before any exercise is re-released on development (Q-14): none has been.
--
-- Rollback/forward fix: a corrective migration restoring 20261029180004's bodies (re-opening DOC7-F01).

create or replace function private.workout_release_canonical(p_release uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'estimated_duration_seconds', r.estimated_duration_seconds,
    'translations', (select jsonb_object_agg(t.locale::text, jsonb_build_object('title', t.title, 'notes', t.notes))
                     from public.workout_release_translations t where t.workout_release_id = r.id),
    'blocks', (select coalesce(jsonb_agg(jsonb_build_object(
                 'sort_order', b.sort_order,
                 'block_kind', b.block_kind::text,
                 'rounds', b.rounds,
                 'rest_between_rounds_seconds', b.rest_between_rounds_seconds,
                 'items', (select coalesce(jsonb_agg(jsonb_build_object(
                             'sort_order', i.sort_order,
                             'exercise', x.slug,
                             'exercise_release_number', er.release_number,
                             'target_kind', i.target_kind::text,
                             'target_min', i.target_min,
                             'target_max', i.target_max,
                             'sets', i.sets,
                             'rest_seconds', i.rest_seconds,
                             'tempo', i.tempo,
                             'per_side', i.per_side,
                             'target_rpe', i.target_rpe) order by i.sort_order), '[]'::jsonb)
                           from public.workout_items i
                           join public.exercise_releases er on er.id = i.exercise_release_id
                           join public.exercises x on x.id = er.exercise_id
                           where i.workout_block_id = b.id)) order by b.sort_order), '[]'::jsonb)
               from public.workout_blocks b where b.workout_release_id = r.id))
  from public.workout_releases r
  where r.id = p_release;
$$;

create or replace function private.workout_payload_canonical(p_entry jsonb)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'estimated_duration_seconds', (p_entry ->> 'estimated_duration_seconds')::integer,
    'translations', jsonb_build_object(
      'ar', jsonb_build_object('title', p_entry #>> '{translations,ar,title}', 'notes', p_entry #>> '{translations,ar,notes}'),
      'en', jsonb_build_object('title', p_entry #>> '{translations,en,title}', 'notes', p_entry #>> '{translations,en,notes}')),
    'blocks', (select coalesce(jsonb_agg(jsonb_build_object(
                 'sort_order', (b ->> 'sort_order')::smallint,
                 'block_kind', b ->> 'block_kind',
                 'rounds', (b ->> 'rounds')::smallint,
                 'rest_between_rounds_seconds', (b ->> 'rest_between_rounds_seconds')::integer,
                 'items', (select coalesce(jsonb_agg(jsonb_build_object(
                             'sort_order', (i ->> 'sort_order')::smallint,
                             'exercise', i ->> 'exercise',
                             'exercise_release_number', (select er.release_number
                                                         from public.exercise_releases er
                                                         join public.exercises x on x.id = er.exercise_id
                                                         where x.slug = i ->> 'exercise' and er.status = 'published'),
                             'target_kind', i ->> 'target_kind',
                             'target_min', (i ->> 'target_min')::numeric(8, 2),
                             'target_max', (i ->> 'target_max')::numeric(8, 2),
                             'sets', (i ->> 'sets')::smallint,
                             'rest_seconds', (i ->> 'rest_seconds')::integer,
                             'tempo', i ->> 'tempo',
                             'per_side', private.workout_item_per_side(i),
                             'target_rpe', (i ->> 'target_rpe')::smallint) order by (i ->> 'sort_order')::smallint), '[]'::jsonb)
                           from jsonb_array_elements(b -> 'items') i)) order by (b ->> 'sort_order')::smallint), '[]'::jsonb)
               from jsonb_array_elements(p_entry -> 'blocks') b));
$$;

revoke all on function private.workout_release_canonical(uuid) from public, anon, authenticated;
revoke all on function private.workout_payload_canonical(jsonb) from public, anon, authenticated;
