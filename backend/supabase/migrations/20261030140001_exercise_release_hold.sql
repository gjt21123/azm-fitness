-- CNT8 (D-058, an RFC-0009 amendment accepted 2026-10-30; CNT7-D01): the shards' `hold` flag becomes a stored
-- `exercise_releases.hold`. A movement property that the player and the replacement sheet read (CL1a-F01, PF1-F02), so
-- it lives on the immutable release: `guard_release_transition()` already compares the whole published row, so the
-- column is immutable without a new guard, and changing it is a new release.
--
-- 1. `hold boolean not null default false`. The default keeps every v1 payload, test fixture and existing caller
--    valid: an entry that does not state `hold` is not a static hold.
-- 2. Backfill (CNT8-D01, the CNT3a 20261029180002 method): the 84 slugs whose shard says `hold: true` (generated from
--    backend/content/exercises/*.v2.json at 2026-10-30) are set on the published release of that exercise, by the
--    migration owner, with the release guard and the `updated_at` trigger disabled for that one statement and
--    re-enabled in the same transaction. No content field changes; the flag was already authored in the shard each
--    release was imported from. So the fingerprint can include `hold` without re-releasing any exercise, workout or programme: the
--    development import of seed 010 must replay all `skipped`, which is the check that the list equals the shards. On
--    a database that lacks a slug the row is simply absent (the update touches nothing). Retired releases keep `false`:
--    they are history that no import compares, and the 1.1.0 ones came from v1 payloads that state no hold, so they
--    still equal their normalised v1 form (T-284).
-- 3. `private.exercise_payload_canonical()` / `private.exercise_release_canonical()` gain `tags.hold`, so a changed
--    flag is a new release (RFC-0009 §D.4 step 1, `azm.import_allow_new_release`), and through 20261029200007 a new
--    release of its workouts and programmes (M8).
-- 4. `private.import_exercise_catalog()`: the 20261029180004 body with two changes only: the tag check refuses a
--    `hold` that is neither absent, null nor a boolean, and the release insert writes `coalesce(hold, false)`.
--
-- Grants: `exercise_releases` is granted to `authenticated` at table level (20260902190006), so the column is
-- readable through the existing RLS policy (non-draft releases); `anon` holds nothing (P-001). data-access 1.11.0.
--
-- Rollback/forward fix: forward only (ADR-0006, never edit an applied migration). A wrong flag is corrected by a new
-- release from the shard, never by an update. Removing the column needs a corrective migration that first restores
-- the 20261029180004 canonical bodies and a data-access major version.

-- 1. The column -------------------------------------------------------------------------------------------------
alter table public.exercise_releases
  add column hold boolean not null default false;

comment on column public.exercise_releases.hold is
  'D-058 (RFC-0009 amendment): true = a static hold, timed in seconds (never a warm-up item); from the shard''s hold flag, part of the release fingerprint.';

-- 2. Backfill from the shards -----------------------------------------------------------------------------------
alter table public.exercise_releases disable trigger trg_exercise_releases_guard;
alter table public.exercise_releases disable trigger trg_exercise_releases_updated_at;
update public.exercise_releases r
set hold = true
from public.exercises x
where x.id = r.exercise_id
  and r.status = 'published'
  and x.slug in (select h.slug from (values
    ('bear-plank-hold'), ('behind-back-biceps-stretch'), ('behind-back-shoulder-stretch'), ('bent-knee-calf-stretch'),
    ('butterfly-stretch'), ('childs-pose'), ('chin-to-chest-stretch'), ('clasped-hands-chest-opener'),
    ('cobra-stretch'), ('crocodile-breathing'), ('cross-body-glute-stretch'), ('cross-body-shoulder-stretch'),
    ('dead-hang'), ('diaphragmatic-breathing'), ('doorframe-upper-back-stretch'), ('doorway-chest-stretch'),
    ('eagle-arms-stretch'), ('figure-four-glute-stretch'), ('fingertip-plank-hold'), ('frog-stretch'),
    ('glute-bridge-hold'), ('hollow-body-hold'), ('hollow-body-tuck-hold'), ('isometric-wall-lateral-press'),
    ('knee-plank'), ('knee-push-up-hold'), ('knee-side-plank'), ('kneeling-hip-flexor-stretch'),
    ('kneeling-overhead-shoulder-stretch'), ('kneeling-wrist-stretch'), ('knees-to-chest-stretch'),
    ('long-lever-plank'), ('low-push-up-hold'), ('neck-diagonal-stretch'), ('neck-side-stretch'),
    ('ninety-ninety-hip-stretch'), ('overhead-triceps-stretch'), ('pigeon-stretch'), ('planche-lean'), ('plank'),
    ('prayer-wrist-stretch'), ('prone-chest-stretch-roll'), ('prone-cobra-hold'), ('puppy-pose'),
    ('ragdoll-forward-hang'), ('reverse-plank'), ('reverse-tabletop-hold'), ('seated-elbow-opener-stretch'),
    ('seated-floor-biceps-stretch'), ('seated-forward-fold'), ('seated-glute-stretch'), ('seated-spinal-twist'),
    ('seated-towel-row-hold'), ('shoulder-drop-breathing'), ('side-lying-quad-stretch'), ('side-plank'),
    ('side-reach-childs-pose'), ('sleeper-stretch'), ('sofa-kneeling-chest-stretch'),
    ('sofa-thoracic-extension-stretch'), ('sphinx-stretch'), ('standing-backbend-stretch'),
    ('standing-hamstring-stretch'), ('standing-quad-stretch'), ('standing-side-stretch'), ('star-side-plank'),
    ('superman-hold'), ('supine-full-body-reach'), ('supine-hamstring-stretch'), ('supine-spinal-twist'),
    ('supine-towel-chest-opener'), ('table-edge-biceps-hold'), ('table-row-top-hold'),
    ('towel-shoulder-rotation-stretch'), ('towel-squeeze-hold'), ('wall-biceps-stretch'), ('wall-calf-stretch'),
    ('wall-chest-stretch'), ('wall-handstand-hold'), ('wall-lat-stretch'), ('wall-sit'), ('wide-leg-forward-fold'),
    ('wrist-extensor-stretch'), ('wrist-flexor-stretch')
  ) as h(slug));
alter table public.exercise_releases enable trigger trg_exercise_releases_guard;
alter table public.exercise_releases enable trigger trg_exercise_releases_updated_at;

-- 3. Canonical shapes (20261029180004 bodies plus `tags.hold`) --------------------------------------------------
create or replace function private.exercise_payload_canonical(p_entry jsonb, p_media jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'difficulty', p_entry ->> 'difficulty',
    'tags', jsonb_build_object(
      'impact', p_entry ->> 'impact',
      'noise', p_entry ->> 'noise',
      'space', p_entry ->> 'space',
      'per_side', (p_entry ->> 'per_side')::boolean,
      'hold', coalesce((p_entry ->> 'hold')::boolean, false),
      'pregnancy_safe', (p_entry ->> 'pregnancy_safe')::boolean,
      'joint_loads', (select coalesce(jsonb_agg(s.j order by s.j), '[]'::jsonb)
                      from (select distinct jsonb_array_elements_text(coalesce(p_entry -> 'joint_loads', '[]'::jsonb)) as j) s)),
    'translations', (select jsonb_object_agg(t.key, jsonb_build_object(
                        'name', t.value ->> 'name',
                        'summary', t.value ->> 'summary',
                        'instruction_steps', t.value -> 'instruction_steps',
                        'coaching_cues', coalesce(t.value -> 'coaching_cues', '[]'::jsonb),
                        'breathing_cue', t.value ->> 'breathing_cue',
                        'common_mistakes', coalesce(t.value -> 'common_mistakes', '[]'::jsonb),
                        'search_aliases', coalesce(t.value -> 'search_aliases', '[]'::jsonb)))
                      from jsonb_each(p_entry -> 'translations') t),
    'review', jsonb_build_object(
      'coach_reviewed_by', p_entry #>> '{review,coach_reviewed_by}',
      'physio_reviewed_by', p_entry #>> '{review,physio_reviewed_by}'),
    'muscles', p_entry -> 'muscles',
    'equipment', p_entry -> 'equipment',
    'relations', (select coalesce(jsonb_agg(jsonb_build_object('kind', k.key, 'slug', a.slug, 'sort_order', a.ord)
                                  order by k.key, a.ord), '[]'::jsonb)
                  from jsonb_each(coalesce(p_entry -> 'relations', '{}'::jsonb)) k
                  cross join lateral jsonb_array_elements_text(k.value) with ordinality as a(slug, ord)),
    'media', (select coalesce(jsonb_agg(jsonb_build_object(
                'media_role', m ->> 'media_role',
                'storage_provider', m ->> 'storage_provider',
                'media_kind', m ->> 'media_kind',
                'mime_type', m ->> 'mime_type',
                'license_kind', m ->> 'license_kind',
                'placeholder_key', m ->> 'placeholder_key',
                'bucket_id', m ->> 'bucket_id',
                'object_path', m ->> 'object_path',
                'rights_reference', m ->> 'rights_reference') order by m ->> 'media_role'), '[]'::jsonb)
              from jsonb_array_elements(coalesce(p_media, '[]'::jsonb)) m))
$$;

create or replace function private.exercise_release_canonical(p_release uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'difficulty', r.difficulty::text,
    'tags', jsonb_build_object(
      'impact', r.impact::text,
      'noise', r.noise::text,
      'space', r.space::text,
      'per_side', r.per_side,
      'hold', r.hold,
      'pregnancy_safe', r.pregnancy_safe,
      'joint_loads', (select coalesce(jsonb_agg(j.joint::text order by j.joint::text), '[]'::jsonb)
                      from public.exercise_joint_loads j where j.exercise_release_id = r.id)),
    'translations', (select jsonb_object_agg(t.locale::text, jsonb_build_object(
                        'name', t.name, 'summary', t.summary,
                        'instruction_steps', to_jsonb(t.instruction_steps),
                        'coaching_cues', to_jsonb(t.coaching_cues),
                        'breathing_cue', t.breathing_cue,
                        'common_mistakes', to_jsonb(t.common_mistakes),
                        'search_aliases', to_jsonb(t.search_aliases)))
                      from public.exercise_translations t where t.exercise_release_id = r.id),
    'review', (select jsonb_build_object('coach_reviewed_by', max(t.coach_reviewed_by), 'physio_reviewed_by', max(t.physio_reviewed_by))
               from public.exercise_translations t where t.exercise_release_id = r.id),
    'muscles', (select coalesce(jsonb_agg(jsonb_build_object('code', g.code, 'role', em.role::text)
                        order by g.code, em.role::text), '[]'::jsonb)
                from public.exercise_muscles em
                join public.muscle_groups g on g.id = em.muscle_group_id
                where em.exercise_release_id = r.id),
    'equipment', (select coalesce(jsonb_agg(jsonb_build_object('code', q.code, 'requirement', ee.requirement::text)
                          order by q.code), '[]'::jsonb)
                  from public.exercise_equipment ee
                  join public.equipment q on q.id = ee.equipment_id
                  where ee.exercise_release_id = r.id),
    'relations', (select coalesce(jsonb_agg(jsonb_build_object('kind', er.relation_kind::text, 'slug', x.slug, 'sort_order', er.sort_order)
                          order by er.relation_kind::text, er.sort_order), '[]'::jsonb)
                  from public.exercise_relations er
                  join public.exercises x on x.id = er.related_exercise_id
                  where er.exercise_release_id = r.id),
    'media', (select coalesce(jsonb_agg(jsonb_build_object(
                  'media_role', xm.media_role::text,
                  'storage_provider', ma.storage_provider::text,
                  'media_kind', ma.media_kind::text,
                  'mime_type', ma.mime_type,
                  'license_kind', ma.license_kind::text,
                  'placeholder_key', ma.placeholder_key,
                  'bucket_id', ma.bucket_id,
                  'object_path', ma.object_path,
                  'rights_reference', ma.rights_reference) order by xm.media_role::text), '[]'::jsonb)
              from public.exercise_media xm
              join public.media_assets ma on ma.id = xm.media_asset_id
              where xm.exercise_release_id = r.id))
  from public.exercise_releases r
  where r.id = p_release
$$;

-- 4. The import (20261029180004 body; the tag check and the release insert learn `hold`) ---------------------
create or replace function private.import_exercise_catalog(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false,
  p_allow_new_release boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_entry jsonb;
  v_media jsonb;
  v_m jsonb;
  v_env text;
  v_variant text;
  v_actor text;
  v_change_note text;
  v_bad text;
  v_v1 boolean;
  v_plan jsonb := '[]'::jsonb;
  v_step jsonb;
  v_slug text;
  v_exercise_id uuid;
  v_release_id uuid;
  v_release_number integer;
  v_current_release uuid;
  v_current_fp text;
  v_desired_fp text;
  v_asset uuid;
  v_blocked text[] := '{}'::text[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload array are required';
  end if;
  if jsonb_array_length(p_payload) = 0 then
    raise exception 'CONTENT_IMPORT_INVALID: the payload is empty';
  end if;
  if not has_table_privilege(current_user, 'public.exercise_releases', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write content; run the import as postgres (S04-D02)', current_user;
  end if;

  v_env := private.environment();
  v_variant := case when v_env in ('local', 'development') then 'placeholder' else 'proprietary' end;
  v_actor := coalesce(p_manifest ->> 'published_by', current_user);
  v_change_note := p_manifest ->> 'change_note';
  v_v1 := coalesce(split_part(p_manifest ->> 'content_version', '.', 1), '') = '1';

  -- Every rule below reads the normalised entries (CNT3a-D03/D04).
  select jsonb_agg(private.exercise_entry_normalized(e.value, v_v1) order by e.ordinality)
  into p_payload
  from jsonb_array_elements(p_payload) with ordinality as e(value, ordinality);

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'environment'; detail := format('private.environment()=%s, media variant=%s', v_env, v_variant); return next;
  item := 'payload';
  detail := format('content_version=%s, entries=%s, dry_run=%s, allow_new_release=%s',
                   p_manifest ->> 'content_version', jsonb_array_length(p_payload), p_dry_run, p_allow_new_release);
  return next;

  -- Uniqueness inside the payload.
  select string_agg(d.dup, ', ') into v_bad from (
    select 'slug ' || (e ->> 'slug') as dup from jsonb_array_elements(p_payload) e group by 1 having count(*) > 1
    union all
    select 'exercise_id ' || (e ->> 'exercise_id') from jsonb_array_elements(p_payload) e group by 1 having count(*) > 1
    union all
    select 'release_id ' || (e ->> 'release_id') from jsonb_array_elements(p_payload) e group by 1 having count(*) > 1
  ) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate payload keys: %', v_bad;
  end if;
  item := 'payload_unique'; detail := 'slugs, exercise ids and release ids are unique'; return next;

  -- Both approved locales (D-003 provenance; also a publish precondition).
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where not (e -> 'translations' ? 'ar' and e -> 'translations' ? 'en');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries without both locales: %', v_bad;
  end if;
  item := 'translations_ar_en'; detail := 'every entry carries ar and en'; return next;

  -- Reference codes are not invented by an import (S04-D18).
  select string_agg(distinct t.code, ', ') into v_bad from (
    select m ->> 'code' as code
    from jsonb_array_elements(p_payload) e, lateral jsonb_array_elements(e -> 'muscles') m
    where not exists (select 1 from public.muscle_groups g where g.code = m ->> 'code' and g.is_active)
  ) t;
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: muscle group codes %', v_bad;
  end if;
  select string_agg(distinct t.code, ', ') into v_bad from (
    select q ->> 'code' as code
    from jsonb_array_elements(p_payload) e, lateral jsonb_array_elements(e -> 'equipment') q
    where not exists (select 1 from public.equipment eq where eq.code = q ->> 'code' and eq.is_active)
  ) t;
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: equipment codes %', v_bad;
  end if;
  item := 'reference_codes'; detail := 'every muscle and equipment code exists and is active'; return next;

  -- RFC-0001 §A: every tag is stated and inside its closed set.
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where coalesce(e ->> 'impact', '') not in (select unnest(enum_range(null::public.impact_level))::text)
     or coalesce(e ->> 'noise', '') not in (select unnest(enum_range(null::public.noise_level))::text)
     or coalesce(e ->> 'space', '') not in (select unnest(enum_range(null::public.space_need))::text)
     or coalesce(jsonb_typeof(e -> 'per_side'), 'null') <> 'boolean'
     or coalesce(jsonb_typeof(e -> 'hold'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(e -> 'pregnancy_safe'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(e -> 'joint_loads'), 'null') <> 'array'
     or exists (select 1 from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'joint_loads')) j
                where jsonb_typeof(j) <> 'string'
                   or j #>> '{}' not in (select unnest(enum_range(null::public.joint_area))::text))
     or (select count(*) from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'joint_loads')))
        <> (select count(distinct j) from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'joint_loads')) j);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries with missing or invalid tags (impact, noise, space, per_side, hold, pregnancy_safe, joint_loads): %', v_bad;
  end if;
  item := 'tags'; detail := 'impact, noise, space, per_side and joint loads are stated and valid; hold is absent or a boolean'; return next;

  -- RFC-0001 §A and §F: only a physiotherapist review sets pregnancy_safe; outside development a coach signs.
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where jsonb_typeof(e -> 'pregnancy_safe') = 'boolean' and coalesce(e #>> '{review,physio_reviewed_by}', '') = '';
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: pregnancy_safe stated without a physiotherapist review (review.physio_reviewed_by): %', v_bad;
  end if;
  if v_env not in ('local', 'development') then
    select string_agg(e ->> 'slug', ', ') into v_bad
    from jsonb_array_elements(p_payload) e
    where coalesce(e #>> '{review,coach_reviewed_by}', '') = '';
    if v_bad is not null then
      raise exception 'CONTENT_IMPORT_INVALID: entries without a coach review (review.coach_reviewed_by) cannot be published in %: %', v_env, v_bad;
    end if;
  end if;
  item := 'review_provenance';
  detail := format('pregnancy_safe only with a physiotherapist review; coach review %s',
                   case when v_env in ('local', 'development') then 'optional in ' || v_env else 'present for every entry' end);
  return next;

  -- RFC-0001 §B: relations (and v1 alternatives, normalised to `similar`) resolve and never point at themselves.
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where jsonb_typeof(e -> 'relations') <> 'object'
     or (e ? 'relations' and jsonb_array_length(coalesce(e -> 'alternatives', '[]'::jsonb)) > 0
         and e -> 'relations' <> jsonb_build_object('similar', e -> 'alternatives'))
     or exists (select 1 from jsonb_each(private.jsonb_object_or_empty(e -> 'relations')) k
                where k.key not in (select unnest(enum_range(null::public.exercise_relation_kind))::text)
                   or jsonb_typeof(k.value) <> 'array'
                   or exists (select 1 from jsonb_array_elements(private.jsonb_array_or_empty(k.value)) a where jsonb_typeof(a) <> 'string')
                   or jsonb_array_length(private.jsonb_array_or_empty(k.value))
                      <> (select count(distinct a) from jsonb_array_elements(private.jsonb_array_or_empty(k.value)) a));
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries with malformed relations (unknown kind, duplicate target, or both alternatives and relations): %', v_bad;
  end if;
  select string_agg(distinct t.bad, ', ') into v_bad from (
    select (e ->> 'slug') || ' -> ' || a.slug as bad
    from jsonb_array_elements(p_payload) e
    cross join lateral jsonb_each(e -> 'relations') k
    cross join lateral jsonb_array_elements_text(k.value) a(slug)
    where a.slug = e ->> 'slug'
       or (not exists (select 1 from jsonb_array_elements(p_payload) o where o ->> 'slug' = a.slug)
           and not exists (select 1 from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
                           where x.slug = a.slug and r.status = 'published'))
  ) t;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: unresolved or self-referencing alternatives or relations: %', v_bad;
  end if;
  -- Direction and equipment rules read the target from the payload first, then its published release.
  select string_agg(distinct t.bad, ', ') into v_bad from (
    select (e ->> 'slug') || ' -' || k.key || '-> ' || a.slug as bad
    from jsonb_array_elements(p_payload) e
    cross join lateral jsonb_each(e -> 'relations') k
    cross join lateral jsonb_array_elements_text(k.value) a(slug)
    cross join lateral (
      select coalesce(
        (select (o ->> 'difficulty')::public.fitness_level from jsonb_array_elements(p_payload) o where o ->> 'slug' = a.slug),
        (select r.difficulty from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
         where x.slug = a.slug and r.status = 'published')) as difficulty,
      coalesce(
        (select exists (select 1 from jsonb_array_elements(o -> 'equipment') q where q ->> 'requirement' = 'required')
         from jsonb_array_elements(p_payload) o where o ->> 'slug' = a.slug),
        (select exists (select 1 from public.exercise_equipment ee where ee.exercise_release_id = r.id and ee.requirement = 'required')
         from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
         where x.slug = a.slug and r.status = 'published')) as needs_equipment
    ) target
    where (k.key = 'regression' and target.difficulty > (e ->> 'difficulty')::public.fitness_level)
       or (k.key = 'progression' and target.difficulty < (e ->> 'difficulty')::public.fitness_level)
       or (k.key = 'no_equipment_swap' and target.needs_equipment)
  ) t;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: relations breaking the difficulty or equipment rule (regression not harder, progression not easier, no_equipment_swap without required equipment): %', v_bad;
  end if;
  item := 'alternatives'; detail := 'every relation resolves, is not self-referencing and respects difficulty and equipment'; return next;

  -- RFC-0001 §F with amendment 2: translation limits and locale parity.
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where exists (select 1 from jsonb_each(e -> 'translations') t
                where coalesce(jsonb_typeof(t.value -> 'common_mistakes'), 'array') <> 'array'
                   or coalesce(jsonb_typeof(t.value -> 'search_aliases'), 'array') <> 'array'
                   or coalesce(jsonb_typeof(t.value -> 'breathing_cue'), 'null') not in ('null', 'string')
                   or jsonb_array_length(private.jsonb_array_or_empty(t.value -> 'common_mistakes')) > 5
                   or jsonb_array_length(private.jsonb_array_or_empty(t.value -> 'search_aliases')) > 5
                   or char_length(coalesce(t.value ->> 'breathing_cue', '')) > 200
                   or t.value ->> 'breathing_cue' = '')
     or jsonb_array_length(private.jsonb_array_or_empty(e #> '{translations,ar,common_mistakes}'))
        <> jsonb_array_length(private.jsonb_array_or_empty(e #> '{translations,en,common_mistakes}'))
     or (e #>> '{translations,ar,breathing_cue}' is null) <> (e #>> '{translations,en,breathing_cue}' is null);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: translations breaking the v2 limits or locale parity (common_mistakes, search_aliases, breathing_cue): %', v_bad;
  end if;
  item := 'translation_fields'; detail := 'common mistakes, aliases and breathing cues within limits and in locale parity'; return next;

  -- Publish preconditions, checked up front so the report names the entry rather than the trigger.
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where not exists (select 1 from jsonb_array_elements(e -> 'muscles') m where m ->> 'role' = 'primary');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries without a primary muscle: %', v_bad;
  end if;
  select string_agg(e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(p_payload) e
  where not exists (
    select 1 from jsonb_array_elements(e -> 'media' -> v_variant) m
    where m ->> 'media_role' in ('primary_image', 'primary_video'));
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries without primary media in the % variant: %', v_variant, v_bad;
  end if;
  item := 'publish_rules'; detail := 'primary muscle and primary media present for every entry'; return next;

  -- The placeholder boundary and the proprietary rights gate (S04-D15, D-003).
  if v_variant = 'proprietary' then
    select string_agg(distinct e ->> 'slug', ', ') into v_bad
    from jsonb_array_elements(p_payload) e, lateral jsonb_array_elements(e -> 'media' -> 'proprietary') m
    where coalesce(m ->> 'rights_reference', '') = ''
       or coalesce(m ->> 'object_path', '') = ''
       or coalesce(m ->> 'bucket_id', '') <> 'exercise-media';
    if v_bad is not null then
      raise exception 'CONTENT_MEDIA_RIGHTS_MISSING: %', v_bad;
    end if;
    item := 'media_rights'; detail := 'every proprietary asset carries a rights reference and a bucket path'; return next;
  else
    item := 'media_rights';
    detail := 'placeholder variant: no proprietary asset is imported and no file is uploaded';
    return next;
  end if;

  -- Plan: decide per entry, write nothing.
  for v_entry in select value from jsonb_array_elements(p_payload) loop
    v_slug := v_entry ->> 'slug';
    v_media := v_entry -> 'media' -> v_variant;

    select x.id into v_exercise_id from public.exercises x where x.slug = v_slug;
    if v_exercise_id is null then
      v_exercise_id := (v_entry ->> 'exercise_id')::uuid;
      if exists (select 1 from public.exercises x where x.id = v_exercise_id) then
        v_exercise_id := gen_random_uuid();
      end if;
    end if;

    if exists (select 1 from public.exercise_releases r where r.exercise_id = v_exercise_id and r.status = 'draft') then
      v_blocked := v_blocked || v_slug;
      scope := 'exercise'; item := v_slug; action := 'blocked';
      detail := 'a draft release already exists; finish or delete it before importing';
      return next;
      continue;
    end if;

    v_desired_fp := md5(private.exercise_payload_canonical(v_entry, v_media)::text);

    select r.id into v_current_release
    from public.exercise_releases r
    where r.exercise_id = v_exercise_id and r.status = 'published';

    v_current_fp := case when v_current_release is null then null
                         else md5(private.exercise_release_canonical(v_current_release)::text) end;

    scope := 'exercise'; item := v_slug;
    if v_current_release is null then
      v_plan := v_plan || jsonb_build_object('slug', v_slug, 'exercise_id', v_exercise_id);
      v_created := v_created + 1;
      action := 'created'; detail := format('new release, fingerprint %s', left(v_desired_fp, 12));
    elsif v_current_fp = v_desired_fp then
      v_skipped := v_skipped + 1;
      action := 'skipped';
      detail := format('published release %s already matches fingerprint %s', v_current_release, left(v_desired_fp, 12));
    elsif p_allow_new_release then
      v_plan := v_plan || jsonb_build_object('slug', v_slug, 'exercise_id', v_exercise_id, 'supersede', v_current_release);
      v_updated := v_updated + 1;
      action := 'updated';
      detail := format('release %s is retired and superseded (%s -> %s)',
                       v_current_release, left(coalesce(v_current_fp, 'none'), 12), left(v_desired_fp, 12));
    else
      v_blocked := v_blocked || v_slug;
      action := 'blocked';
      detail := format('published release %s differs (%s -> %s); rerun with p_allow_new_release => true',
                       v_current_release, left(coalesce(v_current_fp, 'none'), 12), left(v_desired_fp, 12));
    end if;
    return next;
  end loop;

  scope := 'summary'; item := 'plan';
  action := case when p_dry_run then 'dry_run' else 'apply' end;
  detail := format('created=%s updated=%s skipped=%s blocked=%s variant=%s',
                   v_created, v_updated, v_skipped, cardinality(v_blocked), v_variant);
  return next;

  if p_dry_run then
    return;
  end if;
  if cardinality(v_blocked) > 0 then
    raise exception 'CONTENT_IMPORT_BLOCKED: nothing was written; blocked entries: %', array_to_string(v_blocked, ', ');
  end if;
  if v_created = 0 and v_updated = 0 then
    return;
  end if;

  -- Apply, phase 1: identities first, so relations resolve whatever the payload order is.
  for v_step in select value from jsonb_array_elements(v_plan) loop
    if not exists (select 1 from public.exercises x where x.slug = v_step ->> 'slug') then
      insert into public.exercises (id, slug) values ((v_step ->> 'exercise_id')::uuid, v_step ->> 'slug');
    end if;
  end loop;

  -- Apply, phase 2: one draft release with every child row, then the guarded publish.
  for v_step in select value from jsonb_array_elements(v_plan) loop
    v_slug := v_step ->> 'slug';
    select value into v_entry from jsonb_array_elements(p_payload) where value ->> 'slug' = v_slug;
    v_media := v_entry -> 'media' -> v_variant;
    select x.id into v_exercise_id from public.exercises x where x.slug = v_slug;

    if v_step ? 'supersede' then
      update public.exercise_releases set status = 'retired' where id = (v_step ->> 'supersede')::uuid;
    end if;

    select coalesce(max(r.release_number), 0) + 1 into v_release_number
    from public.exercise_releases r where r.exercise_id = v_exercise_id;

    v_release_id := (v_entry ->> 'release_id')::uuid;
    if exists (select 1 from public.exercise_releases r where r.id = v_release_id) then
      v_release_id := gen_random_uuid();
    end if;

    insert into public.exercise_releases (
      id, exercise_id, release_number, difficulty, change_note, impact, noise, space, per_side, pregnancy_safe, hold)
    values (v_release_id, v_exercise_id, v_release_number,
            (v_entry ->> 'difficulty')::public.fitness_level, v_change_note,
            (v_entry ->> 'impact')::public.impact_level, (v_entry ->> 'noise')::public.noise_level,
            (v_entry ->> 'space')::public.space_need, (v_entry ->> 'per_side')::boolean,
            (v_entry ->> 'pregnancy_safe')::boolean, coalesce((v_entry ->> 'hold')::boolean, false));

    insert into public.exercise_translations (
      exercise_release_id, locale, name, summary, instruction_steps, coaching_cues,
      breathing_cue, common_mistakes, search_aliases,
      source_kind, source_reference, reviewed_by, reviewed_at, approved_by, approved_at,
      coach_reviewed_by, coach_reviewed_at, physio_reviewed_by, physio_reviewed_at)
    select v_release_id, t.key::public.locale_code, t.value ->> 'name', t.value ->> 'summary',
           array(select jsonb_array_elements_text(t.value -> 'instruction_steps')),
           array(select jsonb_array_elements_text(coalesce(t.value -> 'coaching_cues', '[]'::jsonb))),
           t.value ->> 'breathing_cue',
           array(select jsonb_array_elements_text(coalesce(t.value -> 'common_mistakes', '[]'::jsonb))),
           array(select jsonb_array_elements_text(coalesce(t.value -> 'search_aliases', '[]'::jsonb))),
           (p_manifest ->> 'source_kind')::public.translation_source_kind,
           p_manifest ->> 'source_reference',
           p_manifest ->> 'reviewed_by', now(), p_manifest ->> 'approved_by', now(),
           nullif(v_entry #>> '{review,coach_reviewed_by}', ''),
           case when coalesce(v_entry #>> '{review,coach_reviewed_by}', '') <> '' then now() end,
           nullif(v_entry #>> '{review,physio_reviewed_by}', ''),
           case when coalesce(v_entry #>> '{review,physio_reviewed_by}', '') <> '' then now() end
    from jsonb_each(v_entry -> 'translations') t;

    insert into public.exercise_muscles (exercise_release_id, muscle_group_id, role)
    select v_release_id, g.id, (m ->> 'role')::public.muscle_role
    from jsonb_array_elements(v_entry -> 'muscles') m
    join public.muscle_groups g on g.code = m ->> 'code';

    insert into public.exercise_equipment (exercise_release_id, equipment_id, requirement)
    select v_release_id, q.id, (e ->> 'requirement')::public.equipment_requirement
    from jsonb_array_elements(v_entry -> 'equipment') e
    join public.equipment q on q.code = e ->> 'code';

    insert into public.exercise_joint_loads (exercise_release_id, joint)
    select v_release_id, j::public.joint_area
    from jsonb_array_elements_text(v_entry -> 'joint_loads') j;

    insert into public.exercise_relations (exercise_release_id, relation_kind, related_exercise_id, sort_order)
    select v_release_id, k.key::public.exercise_relation_kind, x.id, a.ord::smallint
    from jsonb_each(v_entry -> 'relations') k
    cross join lateral jsonb_array_elements_text(k.value) with ordinality as a(slug, ord)
    join public.exercises x on x.slug = a.slug;

    -- RFC-0001 §B compatibility: the distinct union of the relations, ordered by kind then sort_order.
    insert into public.exercise_alternatives (exercise_release_id, alternative_exercise_id, sort_order)
    select v_release_id, u.related_exercise_id, row_number() over (order by u.relation_kind, u.sort_order)::smallint
    from (select distinct on (er.related_exercise_id) er.related_exercise_id, er.relation_kind, er.sort_order
          from public.exercise_relations er
          where er.exercise_release_id = v_release_id
          order by er.related_exercise_id, er.relation_kind, er.sort_order) u;

    for v_m in select value from jsonb_array_elements(v_media) loop
      v_asset := null;
      if v_m ->> 'storage_provider' = 'bundled_placeholder' then
        select ma.id into v_asset from public.media_assets ma where ma.placeholder_key = v_m ->> 'placeholder_key';
      else
        select ma.id into v_asset from public.media_assets ma
        where ma.bucket_id = v_m ->> 'bucket_id' and ma.object_path = v_m ->> 'object_path';
      end if;
      if v_asset is null then
        v_asset := (v_m ->> 'media_asset_id')::uuid;
        if exists (select 1 from public.media_assets ma where ma.id = v_asset) then
          v_asset := gen_random_uuid();
        end if;
        insert into public.media_assets (
          id, storage_provider, bucket_id, object_path, placeholder_key,
          media_kind, mime_type, license_kind, rights_reference)
        values (v_asset,
                (v_m ->> 'storage_provider')::public.storage_provider,
                v_m ->> 'bucket_id', v_m ->> 'object_path', v_m ->> 'placeholder_key',
                (v_m ->> 'media_kind')::public.media_kind, v_m ->> 'mime_type',
                (v_m ->> 'license_kind')::public.media_license_kind, v_m ->> 'rights_reference');
      end if;
      insert into public.exercise_media (exercise_release_id, media_asset_id, media_role)
      values (v_release_id, v_asset, (v_m ->> 'media_role')::public.media_role);
    end loop;

    update public.exercise_releases
    set status = 'published', published_by = v_actor
    where id = v_release_id;
  end loop;

  scope := 'summary'; item := 'applied'; action := 'ok';
  detail := format('%s releases published as %s', v_created + v_updated, v_actor);
  return next;
end $$;

revoke all on function private.exercise_payload_canonical(jsonb, jsonb) from public, anon, authenticated;
revoke all on function private.exercise_release_canonical(uuid) from public, anon, authenticated;
revoke all on function private.import_exercise_catalog(jsonb, jsonb, boolean, boolean) from public, anon, authenticated;
