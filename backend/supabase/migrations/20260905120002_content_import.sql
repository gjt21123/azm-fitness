-- S11: the reviewed exercise-catalog import path as a database object.
--
-- Why a function and not a script: D-005 requires the single-editor content workflow to be
-- reviewable and repeatable, and S04-D02 restricts content writes to the trusted `postgres` role.
-- A `private` function is reviewed once as a migration, cannot be reached by any Data API role
-- (no role has `USAGE` on `private`, S04-D01), can be exercised by pgTAP with small synthetic
-- payloads, and is called identically by the development seed and by a staging/production import.
--
-- Security: `security invoker` on purpose. The caller needs the content-table privileges itself,
-- so `authenticated` could not use this even if it could see it. `set search_path = ''` keeps it
-- off the S06 advisor list, and the revoke sweep at the end of the file keeps `P-005` true.
--
-- Contract with the payload (backend/content/exercise-catalog.v1.json, rendered by
-- backend/scripts/catalog.mjs into backend/supabase/seed/010_exercise_catalog.sql):
--   manifest: {content_version, change_note, source_kind, source_reference, reviewed_by,
--              approved_by, published_by}
--   payload:  [{slug, exercise_id, release_id, difficulty, translations{ar,en},
--              muscles[{code,role}], equipment[{code,requirement}], alternatives[slug],
--              media{placeholder[],proprietary[]}}]
--
-- Behaviour:
--   * preconditions raise and write nothing: trusted role, non-empty payload, unique keys, both
--     locales, existing and active reference codes, resolvable alternatives, a primary muscle and
--     primary media per entry, and a rights reference on every proprietary asset;
--   * the media variant follows `private.environment()` (S04-D15): `local`/`development` import the
--     bundled placeholders, every other environment imports the Storage metadata;
--   * `p_dry_run` analyses and reports without writing a single row;
--   * an entry whose published release already matches its content fingerprint is `skipped`, which
--     makes the whole import idempotent;
--   * an entry that differs from its published release is `blocked` unless `p_allow_new_release`,
--     in which case the published release is retired and a new `release_number` supersedes it;
--   * a release is only ever published with `update ... set status = 'published'`, so
--     `private.guard_release_transition()` and `private.validate_exercise_release_publish()` decide
--     whether it may go live. This function never stamps `published_at` and never touches a
--     published or retired row's content.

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

  -- Alternatives resolve inside the payload and never point at themselves (ALTERNATIVE_INVALID).
  select string_agg(distinct t.bad, ', ') into v_bad from (
    select (e ->> 'slug') || ' -> ' || (a #>> '{}') as bad
    from jsonb_array_elements(p_payload) e, lateral jsonb_array_elements(e -> 'alternatives') a
    where a #>> '{}' = e ->> 'slug'
       or not exists (select 1 from jsonb_array_elements(p_payload) o where o ->> 'slug' = a #>> '{}')
  ) t;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: unresolved or self-referencing alternatives: %', v_bad;
  end if;
  item := 'alternatives'; detail := 'every alternative resolves inside the payload'; return next;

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

    v_desired_fp := md5(jsonb_build_object(
      'difficulty', v_entry ->> 'difficulty',
      'translations', v_entry -> 'translations',
      'muscles', v_entry -> 'muscles',
      'equipment', v_entry -> 'equipment',
      'alternatives', v_entry -> 'alternatives',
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
                from jsonb_array_elements(v_media) m))::text);

    select r.id into v_current_release
    from public.exercise_releases r
    where r.exercise_id = v_exercise_id and r.status = 'published';

    v_current_fp := null;
    if v_current_release is not null then
      select md5(jsonb_build_object(
        'difficulty', r.difficulty::text,
        'translations', (select jsonb_object_agg(t.locale::text, jsonb_build_object(
                            'name', t.name, 'summary', t.summary,
                            'instruction_steps', to_jsonb(t.instruction_steps),
                            'coaching_cues', to_jsonb(t.coaching_cues)))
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
        'alternatives', (select coalesce(jsonb_agg(x.slug order by a.sort_order), '[]'::jsonb)
                          from public.exercise_alternatives a
                          join public.exercises x on x.id = a.alternative_exercise_id
                          where a.exercise_release_id = r.id),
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
                   where xm.exercise_release_id = r.id))::text)
      into v_current_fp
      from public.exercise_releases r where r.id = v_current_release;
    end if;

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

  -- Apply, phase 1: identities first, so alternatives resolve whatever the payload order is.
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

    insert into public.exercise_releases (id, exercise_id, release_number, difficulty, change_note)
    values (v_release_id, v_exercise_id, v_release_number,
            (v_entry ->> 'difficulty')::public.fitness_level, v_change_note);

    insert into public.exercise_translations (
      exercise_release_id, locale, name, summary, instruction_steps, coaching_cues,
      source_kind, source_reference, reviewed_by, reviewed_at, approved_by, approved_at)
    select v_release_id, t.key::public.locale_code, t.value ->> 'name', t.value ->> 'summary',
           array(select jsonb_array_elements_text(t.value -> 'instruction_steps')),
           array(select jsonb_array_elements_text(t.value -> 'coaching_cues')),
           (p_manifest ->> 'source_kind')::public.translation_source_kind,
           p_manifest ->> 'source_reference',
           p_manifest ->> 'reviewed_by', now(), p_manifest ->> 'approved_by', now()
    from jsonb_each(v_entry -> 'translations') t;

    insert into public.exercise_muscles (exercise_release_id, muscle_group_id, role)
    select v_release_id, g.id, (m ->> 'role')::public.muscle_role
    from jsonb_array_elements(v_entry -> 'muscles') m
    join public.muscle_groups g on g.code = m ->> 'code';

    insert into public.exercise_equipment (exercise_release_id, equipment_id, requirement)
    select v_release_id, q.id, (e ->> 'requirement')::public.equipment_requirement
    from jsonb_array_elements(v_entry -> 'equipment') e
    join public.equipment q on q.code = e ->> 'code';

    insert into public.exercise_alternatives (exercise_release_id, alternative_exercise_id, sort_order)
    select v_release_id, x.id, a.ord::smallint
    from jsonb_array_elements_text(v_entry -> 'alternatives') with ordinality as a(slug, ord)
    join public.exercises x on x.slug = a.slug;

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
