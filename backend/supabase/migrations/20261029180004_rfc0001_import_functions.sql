-- CNT3a, migration M1 part 4 of 4: the two import functions learn the RFC-0001 fields (§A, §B, §D, §F with the
-- RFC-0009 §C.1 amendments 1–3). Both stay `security invoker`, `set search_path = ''`, unreachable by any Data
-- API role (S04-D02, S11-D02), with the same signatures, report rows and summary formats.
--
-- private.import_exercise_catalog() — payload entry, v2 fields (RFC-0009 §D.1 names):
--   impact, noise, space, per_side, pregnancy_safe, joint_loads[], relations{kind: [slug]},
--   review{coach_reviewed_by, physio_reviewed_by}, translations.<locale>{breathing_cue, common_mistakes[],
--   search_aliases[]}.
-- A v1 entry (content_version 1.x, e.g. seed 010) is normalised first (CNT3a-D03/D04): missing tags come from
-- private.exercise_v1_tags() by slug, and `alternatives` become `similar` relations in order. Any other version
-- must state every tag. New preconditions, all raising before a row is written:
--   * tags present and inside their closed sets; joint loads unique and valid;
--   * `pregnancy_safe` non-null only with `review.physio_reviewed_by`;
--   * outside `local`/`development`, every entry carries `review.coach_reviewed_by`;
--   * relations: known kinds, no self-reference, no duplicate inside a kind, every target in the payload or
--     already published; a `regression` never harder and a `progression` never easier than the entry; a
--     `no_equipment_swap` target with no `required` equipment; `alternatives` and `relations` not both given;
--   * translations: at most 5 common mistakes and aliases, the same number of common mistakes in both locales,
--     a breathing cue in both locales or in neither, at most 200 characters (RFC-0001 §F; aliases are
--     language-specific and need no parity, as in the RFC-0009 §D.1 example: CNT3a-D05).
-- Writes: tags on the release; joint loads; relations; `exercise_alternatives` as the distinct union of the
-- relations ordered by kind then sort_order (RFC-0001 §B compatibility); the translation fields and review
-- provenance stamped `now()` when named. The fingerprint (private.exercise_release_canonical() /
-- private.exercise_payload_canonical()) covers every new field, including the reviewer names, so a sign-off is a
-- new release; a normalised v1 entry equals its backfilled release, so the seed replay stays `skipped`.
--
-- private.import_program_catalog() — items gain optional `per_side`, `per_side_override` and `target_rpe`.
-- An unstated `per_side` takes the exercise's published `per_side`; a stated one that differs needs
-- `per_side_override: true` (not stored: the stored flag is the decision). `target_rpe` is an integer 1..10 or
-- null. Both enter private.workout_release_canonical() / private.workout_payload_canonical() (which becomes
-- `stable`, because the default reads the exercise), and therefore the programme fingerprints.
--
-- Not here: RFC-0001 §E and its poster publish rule (amendment 4 moves media to RFC-0009 M7, CNT3b), and the
-- DOC7-F01 fingerprint fix (M8, CNT3b).
--
-- Rollback/forward fix: a broken import function gets a corrective migration that restores the previous body
-- (RFC-0009 §H); data written by an import is corrected by a new release.

-- Shape guards: the validation queries below evaluate every OR branch, so a scalar where an array or object is
-- expected must read as empty instead of raising a set-returning-function error.
create or replace function private.jsonb_array_or_empty(p_value jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when jsonb_typeof(p_value) = 'array' then p_value else '[]'::jsonb end
$$;

create or replace function private.jsonb_object_or_empty(p_value jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when jsonb_typeof(p_value) = 'object' then p_value else '{}'::jsonb end
$$;

-- Tag and relation normalisation for v1 payloads ---------------------------------------------------------------
create or replace function private.exercise_entry_normalized(p_entry jsonb, p_v1 boolean)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select p_entry
    || case when p_v1 and not (p_entry ? 'impact') then coalesce(private.exercise_v1_tags(p_entry ->> 'slug'), '{}'::jsonb)
            else '{}'::jsonb end
    || case when not (p_entry ? 'relations')
            then jsonb_build_object('relations', jsonb_build_object('similar', coalesce(p_entry -> 'alternatives', '[]'::jsonb)))
            else '{}'::jsonb end
$$;

-- Canonical content shapes. The database side and the payload side must build the same jsonb, because the import
-- compares md5 of their text (S11-D04).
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

-- The 20260905120002 (S11) body with the RFC-0001 preconditions and writes added.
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
     or coalesce(jsonb_typeof(e -> 'pregnancy_safe'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(e -> 'joint_loads'), 'null') <> 'array'
     or exists (select 1 from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'joint_loads')) j
                where jsonb_typeof(j) <> 'string'
                   or j #>> '{}' not in (select unnest(enum_range(null::public.joint_area))::text))
     or (select count(*) from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'joint_loads')))
        <> (select count(distinct j) from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'joint_loads')) j);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries with missing or invalid tags (impact, noise, space, per_side, pregnancy_safe, joint_loads): %', v_bad;
  end if;
  item := 'tags'; detail := 'impact, noise, space, per_side and joint loads are stated and valid'; return next;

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
      id, exercise_id, release_number, difficulty, change_note, impact, noise, space, per_side, pregnancy_safe)
    values (v_release_id, v_exercise_id, v_release_number,
            (v_entry ->> 'difficulty')::public.fitness_level, v_change_note,
            (v_entry ->> 'impact')::public.impact_level, (v_entry ->> 'noise')::public.noise_level,
            (v_entry ->> 'space')::public.space_need, (v_entry ->> 'per_side')::boolean,
            (v_entry ->> 'pregnancy_safe')::boolean);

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

-- Workout canonical shapes: the 20260905180001 (S14) bodies plus `per_side` and `target_rpe` on items. The
-- payload side becomes `stable`, because an unstated `per_side` is the exercise's published value.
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

create or replace function private.workout_item_per_side(p_item jsonb)
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(
    (p_item ->> 'per_side')::boolean,
    (select er.per_side from public.exercise_releases er join public.exercises x on x.id = er.exercise_id
     where x.slug = p_item ->> 'exercise' and er.status = 'published'),
    false)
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

-- The 20261021150001 (SE1b) body with the RFC-0001 §D item rules and columns added.
create or replace function private.import_program_catalog(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false,
  p_allow_new_release boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_workouts jsonb;
  v_programs jsonb;
  v_entry jsonb;
  v_block jsonb;
  v_item jsonb;
  v_day jsonb;
  v_step jsonb;
  v_actor text;
  v_change_note text;
  v_bad text;
  v_slug text;
  v_identity uuid;
  v_release_id uuid;
  v_release_number integer;
  v_current uuid;
  v_current_fp text;
  v_desired_fp text;
  v_block_id uuid;
  v_item_id uuid;
  v_day_id uuid;
  v_ref uuid;
  v_wfp jsonb := '{}'::jsonb;
  v_wplan jsonb := '[]'::jsonb;
  v_pplan jsonb := '[]'::jsonb;
  v_blocked text[] := '{}'::text[];
  v_wcreated integer := 0;
  v_wupdated integer := 0;
  v_wskipped integer := 0;
  v_pcreated integer := 0;
  v_pupdated integer := 0;
  v_pskipped integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object'
     or jsonb_typeof(p_payload -> 'workouts') <> 'array' or jsonb_typeof(p_payload -> 'programs') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with workouts and programs arrays are required';
  end if;
  v_workouts := p_payload -> 'workouts';
  v_programs := p_payload -> 'programs';
  if jsonb_array_length(v_workouts) = 0 then
    raise exception 'CONTENT_IMPORT_INVALID: the workouts payload is empty';
  end if;
  if not has_table_privilege(current_user, 'public.workout_releases', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write content; run the import as postgres (S04-D02)', current_user;
  end if;

  v_actor := coalesce(p_manifest ->> 'published_by', current_user);
  v_change_note := p_manifest ->> 'change_note';

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('content_version=%s, workouts=%s, programs=%s, dry_run=%s, allow_new_release=%s',
                   p_manifest ->> 'content_version', jsonb_array_length(v_workouts), jsonb_array_length(v_programs),
                   p_dry_run, p_allow_new_release);
  return next;

  -- Uniqueness inside the payload.
  select string_agg(d.dup, ', ') into v_bad from (
    select 'workout slug ' || (e ->> 'slug') as dup from jsonb_array_elements(v_workouts) e group by 1 having count(*) > 1
    union all
    select 'workout_id ' || (e ->> 'workout_id') from jsonb_array_elements(v_workouts) e group by 1 having count(*) > 1
    union all
    select 'workout release_id ' || (e ->> 'release_id') from jsonb_array_elements(v_workouts) e group by 1 having count(*) > 1
    union all
    select 'block id ' || (b ->> 'id')
    from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b group by 1 having count(*) > 1
    union all
    select 'item id ' || (i ->> 'id')
    from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
    group by 1 having count(*) > 1
    union all
    select 'program slug ' || (e ->> 'slug') from jsonb_array_elements(v_programs) e group by 1 having count(*) > 1
    union all
    select 'program_id ' || (e ->> 'program_id') from jsonb_array_elements(v_programs) e group by 1 having count(*) > 1
    union all
    select 'program release_id ' || (e ->> 'release_id') from jsonb_array_elements(v_programs) e group by 1 having count(*) > 1
    union all
    select 'day id ' || (d ->> 'id')
    from jsonb_array_elements(v_programs) e, lateral jsonb_array_elements(e -> 'days') d group by 1 having count(*) > 1
  ) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate payload keys: %', v_bad;
  end if;
  item := 'payload_unique'; detail := 'slugs, identity ids, release ids, block ids, item ids and day ids are unique'; return next;

  -- Both approved locales (D-003; also a publish precondition).
  select string_agg(s.e ->> 'slug', ', ') into v_bad
  from (select e from jsonb_array_elements(v_workouts) e union all select e from jsonb_array_elements(v_programs) e) s
  where not (s.e -> 'translations' ? 'ar' and s.e -> 'translations' ? 'en');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries without both locales: %', v_bad;
  end if;
  item := 'translations_ar_en'; detail := 'every workout and program carries ar and en'; return next;

  -- Every item names an exercise that has a published release right now.
  select string_agg(distinct i ->> 'exercise', ', ') into v_bad
  from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
  where not exists (
    select 1 from public.exercise_releases er join public.exercises x on x.id = er.exercise_id
    where x.slug = i ->> 'exercise' and er.status = 'published');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: exercises without a published release: %', v_bad;
  end if;
  item := 'exercises_published'; detail := 'every item resolves to a published exercise release'; return next;

  -- Block and item rules, checked up front so the report names the workout rather than a constraint.
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_workouts) e
  where jsonb_typeof(e -> 'blocks') <> 'array' or jsonb_array_length(e -> 'blocks') = 0
     or exists (
       select 1 from jsonb_array_elements(e -> 'blocks') b
       where jsonb_typeof(b -> 'items') <> 'array' or jsonb_array_length(b -> 'items') = 0
          or (b ->> 'sort_order')::integer < 1
          or (b ->> 'rounds')::integer < 1
          or ((b ->> 'rounds')::integer > 1 and b ->> 'block_kind' <> 'circuit')
          or (b ->> 'rest_between_rounds_seconds')::integer < 0
          or exists (
            select 1 from jsonb_array_elements(b -> 'items') i
            where (i ->> 'sort_order')::integer < 1
               or (i ->> 'target_min')::numeric < 0
               or ((i ->> 'target_max') is not null and (i ->> 'target_max')::numeric < (i ->> 'target_min')::numeric)
               or (i ->> 'sets')::integer < 1
               or (i ->> 'rest_seconds')::integer < 0));
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: workouts breaking the block or item rules: %', v_bad;
  end if;
  item := 'block_rules'; detail := 'every block has items, rounds > 1 only for circuits, targets and sets are sane'; return next;

  -- RFC-0001 §D: optional per_side, per_side_override and target_rpe on items. A stated per_side that differs
  -- from the exercise's published per_side needs per_side_override (alternating prescriptions are deliberate).
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
  where coalesce(jsonb_typeof(i -> 'per_side'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(i -> 'per_side_override'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(i -> 'target_rpe'), 'null') not in ('null', 'number')
     or case when jsonb_typeof(i -> 'target_rpe') = 'number'
             then (i ->> 'target_rpe')::numeric <> trunc((i ->> 'target_rpe')::numeric)
                  or (i ->> 'target_rpe')::numeric not between 1 and 10
             else false end;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: workouts with an invalid per_side, per_side_override or target_rpe (an integer 1..10 or null): %', v_bad;
  end if;
  select string_agg(distinct (e ->> 'slug') || ' item ' || (b ->> 'sort_order') || '.' || (i ->> 'sort_order') || ' ' || (i ->> 'exercise'), ', ')
  into v_bad
  from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
  join public.exercises x on x.slug = i ->> 'exercise'
  join public.exercise_releases er on er.exercise_id = x.id and er.status = 'published'
  where case when jsonb_typeof(i -> 'per_side') = 'boolean' then (i ->> 'per_side')::boolean <> er.per_side else false end
    and not coalesce((i ->> 'per_side_override')::boolean, false);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: items whose per_side differs from their exercise without per_side_override: %', v_bad;
  end if;
  item := 'item_per_side_rpe';
  detail := 'per_side matches the exercise or names per_side_override; target_rpe is null or 1..10'; return next;

  -- Goal codes are not invented by an import (S04-D18).
  select string_agg(distinct e ->> 'goal', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where not exists (select 1 from public.goals g where g.code = e ->> 'goal' and g.is_active);
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: goal codes %', v_bad;
  end if;
  item := 'goal_codes'; detail := 'every program goal exists and is active'; return next;

  -- An entitlement requirement is optional; when present it names an existing, active definition
  -- (ADR-0005: an import never invents an entitlement).
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where coalesce(jsonb_typeof(e -> 'entitlement'), 'null') not in ('null', 'string');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: programs whose entitlement is not null or a key: %', v_bad;
  end if;
  select string_agg(distinct e ->> 'entitlement', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where e ->> 'entitlement' is not null
    and not exists (select 1 from public.entitlement_definitions d where d.key = e ->> 'entitlement' and d.is_active);
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: entitlement keys %', v_bad;
  end if;
  item := 'entitlements';
  detail := format('every program entitlement is absent or an active definition; gated=%s',
                   (select count(*) from jsonb_array_elements(v_programs) e where e ->> 'entitlement' is not null));
  return next;

  -- Schedule: days resolve inside the payload, sit inside the duration, and every week has exactly
  -- sessions_per_week days at distinct positions.
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where jsonb_typeof(e -> 'days') <> 'array' or jsonb_array_length(e -> 'days') = 0
     or exists (
       select 1 from jsonb_array_elements(e -> 'days') d
       where not exists (select 1 from jsonb_array_elements(v_workouts) w where w ->> 'slug' = d ->> 'workout')
          or (d ->> 'week_number')::integer < 1
          or (d ->> 'week_number')::integer > (e ->> 'duration_weeks')::integer
          or (d ->> 'day_number')::integer not between 1 and 7)
     or exists (
       select 1 from jsonb_array_elements(e -> 'days') d
       group by d ->> 'week_number', d ->> 'day_number' having count(*) > 1)
     or exists (
       select 1 from generate_series(1, (e ->> 'duration_weeks')::integer) wk
       where (select count(*) from jsonb_array_elements(e -> 'days') d where (d ->> 'week_number')::integer = wk)
             <> (e ->> 'sessions_per_week')::integer);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: programs with an invalid schedule: %', v_bad;
  end if;
  item := 'schedule';
  detail := 'every day resolves to a payload workout, sits inside the duration, and every week carries sessions_per_week days';
  return next;

  -- Plan workouts: decide per entry, write nothing.
  for v_entry in select value from jsonb_array_elements(v_workouts) loop
    v_slug := v_entry ->> 'slug';
    v_desired_fp := md5(private.workout_payload_canonical(v_entry)::text);
    v_wfp := v_wfp || jsonb_build_object(v_slug, v_desired_fp);

    select w.id into v_identity from public.workouts w where w.slug = v_slug;
    if v_identity is null then
      v_identity := (v_entry ->> 'workout_id')::uuid;
      if exists (select 1 from public.workouts w where w.id = v_identity) then
        v_identity := gen_random_uuid();
      end if;
    end if;

    scope := 'workout'; item := v_slug;
    if exists (select 1 from public.workout_releases r where r.workout_id = v_identity and r.status = 'draft') then
      v_blocked := v_blocked || v_slug;
      action := 'blocked'; detail := 'a draft release already exists; finish or delete it before importing';
      return next;
      continue;
    end if;

    select r.id into v_current from public.workout_releases r where r.workout_id = v_identity and r.status = 'published';
    v_current_fp := case when v_current is null then null else md5(private.workout_release_canonical(v_current)::text) end;

    if v_current is null then
      v_wplan := v_wplan || jsonb_build_object('slug', v_slug, 'identity', v_identity);
      v_wcreated := v_wcreated + 1;
      action := 'created'; detail := format('new release, fingerprint %s', left(v_desired_fp, 12));
    elsif v_current_fp = v_desired_fp then
      v_wskipped := v_wskipped + 1;
      action := 'skipped';
      detail := format('published release %s already matches fingerprint %s', v_current, left(v_desired_fp, 12));
    elsif p_allow_new_release then
      -- A published program that schedules this workout must be in the payload, so it is superseded too.
      select string_agg(distinct p.slug, ', ') into v_bad
      from public.program_days d
      join public.program_releases pr on pr.id = d.program_release_id and pr.status = 'published'
      join public.programs p on p.id = pr.program_id
      where d.workout_release_id = v_current
        and not exists (select 1 from jsonb_array_elements(v_programs) pe where pe ->> 'slug' = p.slug);
      if v_bad is not null then
        v_blocked := v_blocked || v_slug;
        action := 'blocked';
        detail := format('published program(s) %s schedule release %s and are not in the payload; include them so they are superseded too', v_bad, v_current);
      else
        v_wplan := v_wplan || jsonb_build_object('slug', v_slug, 'identity', v_identity, 'supersede', v_current);
        v_wupdated := v_wupdated + 1;
        action := 'updated';
        detail := format('release %s is retired and superseded (%s -> %s)', v_current, left(v_current_fp, 12), left(v_desired_fp, 12));
      end if;
    else
      v_blocked := v_blocked || v_slug;
      action := 'blocked';
      detail := format('published release %s differs (%s -> %s); rerun with p_allow_new_release => true',
                       v_current, left(v_current_fp, 12), left(v_desired_fp, 12));
    end if;
    return next;
  end loop;

  -- Plan programs. The fingerprint carries every scheduled workout's fingerprint, so a changed
  -- workout changes the program as well, and the entitlement key when there is one (SE1b).
  for v_entry in select value from jsonb_array_elements(v_programs) loop
    v_slug := v_entry ->> 'slug';
    v_desired_fp := md5(private.program_payload_canonical(v_entry, v_wfp)::text);

    select p.id into v_identity from public.programs p where p.slug = v_slug;
    if v_identity is null then
      v_identity := (v_entry ->> 'program_id')::uuid;
      if exists (select 1 from public.programs p where p.id = v_identity) then
        v_identity := gen_random_uuid();
      end if;
    end if;

    scope := 'program'; item := v_slug;
    if exists (select 1 from public.program_releases r where r.program_id = v_identity and r.status = 'draft') then
      v_blocked := v_blocked || v_slug;
      action := 'blocked'; detail := 'a draft release already exists; finish or delete it before importing';
      return next;
      continue;
    end if;

    select r.id into v_current from public.program_releases r where r.program_id = v_identity and r.status = 'published';
    v_current_fp := case when v_current is null then null else md5(private.program_release_canonical(v_current)::text) end;

    if v_current is null then
      v_pplan := v_pplan || jsonb_build_object('slug', v_slug, 'identity', v_identity);
      v_pcreated := v_pcreated + 1;
      action := 'created';
      detail := format('new release, fingerprint %s, requires %s', left(v_desired_fp, 12), coalesce(v_entry ->> 'entitlement', 'nothing (free)'));
    elsif v_current_fp = v_desired_fp then
      v_pskipped := v_pskipped + 1;
      action := 'skipped';
      detail := format('published release %s already matches fingerprint %s', v_current, left(v_desired_fp, 12));
    elsif p_allow_new_release then
      v_pplan := v_pplan || jsonb_build_object('slug', v_slug, 'identity', v_identity, 'supersede', v_current);
      v_pupdated := v_pupdated + 1;
      action := 'updated';
      detail := format('release %s is retired and superseded (%s -> %s), new release requires %s; existing enrollments keep it',
                       v_current, left(v_current_fp, 12), left(v_desired_fp, 12), coalesce(v_entry ->> 'entitlement', 'nothing (free)'));
    else
      v_blocked := v_blocked || v_slug;
      action := 'blocked';
      detail := format('published release %s differs (%s -> %s); rerun with p_allow_new_release => true',
                       v_current, left(v_current_fp, 12), left(v_desired_fp, 12));
    end if;
    return next;
  end loop;

  scope := 'summary'; item := 'plan';
  action := case when p_dry_run then 'dry_run' else 'apply' end;
  detail := format('workouts created=%s updated=%s skipped=%s; programs created=%s updated=%s skipped=%s; blocked=%s',
                   v_wcreated, v_wupdated, v_wskipped, v_pcreated, v_pupdated, v_pskipped, cardinality(v_blocked));
  return next;

  if p_dry_run then
    return;
  end if;
  if cardinality(v_blocked) > 0 then
    raise exception 'CONTENT_IMPORT_BLOCKED: nothing was written; blocked entries: %', array_to_string(v_blocked, ', ');
  end if;
  if v_wcreated + v_wupdated + v_pcreated + v_pupdated = 0 then
    return;
  end if;

  -- Apply, phase 1: workouts. One draft release with every child row, then the guarded publish.
  for v_step in select value from jsonb_array_elements(v_wplan) loop
    v_slug := v_step ->> 'slug';
    v_identity := (v_step ->> 'identity')::uuid;
    select value into v_entry from jsonb_array_elements(v_workouts) where value ->> 'slug' = v_slug;

    if not exists (select 1 from public.workouts w where w.id = v_identity) then
      insert into public.workouts (id, slug) values (v_identity, v_slug);
    end if;
    if v_step ? 'supersede' then
      update public.workout_releases set status = 'retired' where id = (v_step ->> 'supersede')::uuid;
    end if;

    select coalesce(max(r.release_number), 0) + 1 into v_release_number
    from public.workout_releases r where r.workout_id = v_identity;
    v_release_id := (v_entry ->> 'release_id')::uuid;
    if exists (select 1 from public.workout_releases r where r.id = v_release_id) then
      v_release_id := gen_random_uuid();
    end if;

    insert into public.workout_releases (id, workout_id, release_number, estimated_duration_seconds, change_note)
    values (v_release_id, v_identity, v_release_number, (v_entry ->> 'estimated_duration_seconds')::integer, v_change_note);

    insert into public.workout_release_translations (
      workout_release_id, locale, title, notes,
      source_kind, source_reference, reviewed_by, reviewed_at, approved_by, approved_at)
    select v_release_id, t.key::public.locale_code, t.value ->> 'title', t.value ->> 'notes',
           (p_manifest ->> 'source_kind')::public.translation_source_kind,
           p_manifest ->> 'source_reference',
           p_manifest ->> 'reviewed_by', now(), p_manifest ->> 'approved_by', now()
    from jsonb_each(v_entry -> 'translations') t;

    for v_block in select value from jsonb_array_elements(v_entry -> 'blocks') loop
      v_block_id := (v_block ->> 'id')::uuid;
      if v_block_id is null or exists (select 1 from public.workout_blocks b where b.id = v_block_id) then
        v_block_id := gen_random_uuid();
      end if;
      insert into public.workout_blocks (id, workout_release_id, sort_order, block_kind, rounds, rest_between_rounds_seconds)
      values (v_block_id, v_release_id, (v_block ->> 'sort_order')::smallint, (v_block ->> 'block_kind')::public.block_kind,
              (v_block ->> 'rounds')::smallint, (v_block ->> 'rest_between_rounds_seconds')::integer);

      for v_item in select value from jsonb_array_elements(v_block -> 'items') loop
        v_item_id := (v_item ->> 'id')::uuid;
        if v_item_id is null or exists (select 1 from public.workout_items i where i.id = v_item_id) then
          v_item_id := gen_random_uuid();
        end if;
        select er.id into v_ref
        from public.exercise_releases er join public.exercises x on x.id = er.exercise_id
        where x.slug = v_item ->> 'exercise' and er.status = 'published';
        insert into public.workout_items (
          id, workout_block_id, sort_order, exercise_release_id, target_kind, target_min, target_max, sets, rest_seconds, tempo,
          per_side, target_rpe)
        values (
          v_item_id, v_block_id, (v_item ->> 'sort_order')::smallint, v_ref,
          (v_item ->> 'target_kind')::public.target_kind,
          (v_item ->> 'target_min')::numeric(8, 2), (v_item ->> 'target_max')::numeric(8, 2),
          (v_item ->> 'sets')::smallint, (v_item ->> 'rest_seconds')::integer, v_item ->> 'tempo',
          private.workout_item_per_side(v_item), (v_item ->> 'target_rpe')::smallint);
      end loop;
    end loop;

    update public.workout_releases
    set status = 'published', published_by = v_actor
    where id = v_release_id;
  end loop;

  -- Apply, phase 2: programs, whose days point at the workout releases published above or before.
  for v_step in select value from jsonb_array_elements(v_pplan) loop
    v_slug := v_step ->> 'slug';
    v_identity := (v_step ->> 'identity')::uuid;
    select value into v_entry from jsonb_array_elements(v_programs) where value ->> 'slug' = v_slug;

    if not exists (select 1 from public.programs p where p.id = v_identity) then
      insert into public.programs (id, slug) values (v_identity, v_slug);
    end if;
    if v_step ? 'supersede' then
      update public.program_releases set status = 'retired' where id = (v_step ->> 'supersede')::uuid;
    end if;

    select coalesce(max(r.release_number), 0) + 1 into v_release_number
    from public.program_releases r where r.program_id = v_identity;
    v_release_id := (v_entry ->> 'release_id')::uuid;
    if exists (select 1 from public.program_releases r where r.id = v_release_id) then
      v_release_id := gen_random_uuid();
    end if;

    insert into public.program_releases (id, program_id, release_number, goal_id, difficulty, duration_weeks, sessions_per_week, change_note)
    select v_release_id, v_identity, v_release_number, g.id, (v_entry ->> 'difficulty')::public.fitness_level,
           (v_entry ->> 'duration_weeks')::smallint, (v_entry ->> 'sessions_per_week')::smallint, v_change_note
    from public.goals g where g.code = v_entry ->> 'goal';

    insert into public.program_translations (
      program_release_id, locale, title, description,
      source_kind, source_reference, reviewed_by, reviewed_at, approved_by, approved_at)
    select v_release_id, t.key::public.locale_code, t.value ->> 'title', t.value ->> 'description',
           (p_manifest ->> 'source_kind')::public.translation_source_kind,
           p_manifest ->> 'source_reference',
           p_manifest ->> 'reviewed_by', now(), p_manifest ->> 'approved_by', now()
    from jsonb_each(v_entry -> 'translations') t;

    for v_day in select value from jsonb_array_elements(v_entry -> 'days') loop
      v_day_id := (v_day ->> 'id')::uuid;
      if v_day_id is null or exists (select 1 from public.program_days d where d.id = v_day_id) then
        v_day_id := gen_random_uuid();
      end if;
      select r.id into v_ref
      from public.workout_releases r join public.workouts w on w.id = r.workout_id
      where w.slug = v_day ->> 'workout' and r.status = 'published';
      insert into public.program_days (id, program_release_id, week_number, day_number, workout_release_id)
      values (v_day_id, v_release_id, (v_day ->> 'week_number')::smallint, (v_day ->> 'day_number')::smallint, v_ref);
    end loop;

    -- The requirement is a child of the draft, written before the publish (ADR-0009 §1); once the
    -- release is published the guard refuses any change to it.
    if v_entry ->> 'entitlement' is not null then
      insert into public.program_release_entitlements (program_release_id, entitlement_id)
      select v_release_id, d.id from public.entitlement_definitions d where d.key = v_entry ->> 'entitlement';
    end if;

    update public.program_releases
    set status = 'published', published_by = v_actor
    where id = v_release_id;
  end loop;

  scope := 'summary'; item := 'applied'; action := 'ok';
  detail := format('%s workout and %s program releases published as %s', v_wcreated + v_wupdated, v_pcreated + v_pupdated, v_actor);
  return next;
end $$;

-- Per-schema default privileges cannot remove the built-in PUBLIC EXECUTE grant (S06-D06).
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
