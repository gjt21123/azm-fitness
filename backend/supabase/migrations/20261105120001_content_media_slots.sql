-- MED1, RFC-0011 MED-M1 (§C.3; D-061): media of workouts, programmes and sections bound outside their releases, as
-- RFC-0009 §F and Q-12 bind exercise media (migration 20261029200006).
--
--   1. `public.content_media_role` (hero, card_figure, row_image, banner) and `public.content_media_slots`: one row binds
--      one image to exactly one subject (a workout, a programme or a section, by typed foreign keys as in
--      `content_section_items`) for one role and model variant. One slot per (subject, role, variant): three partial
--      unique indexes, whose leading columns also index the foreign keys; `(media_asset_id)` indexed.
--   2. Check trigger (`MEDIA_SLOT_INVALID`, as `private.exercise_media_slot_check`): the asset is an `azm_proprietary`
--      image with a `rights_reference` at `content/<workout|program|section>/<slug or key>/<variant>/<role>-vNN.webp`
--      of that subject. A programme also accepts its listing's `family_key` as the path segment, so one family hero
--      is bound by every level of the family (RFC-0011 §C.3 "Family heroes"; MED1-D02).
--   3. `media_assets_object_path_convention_ck` is widened once more; the two existing patterns stay valid.
--   4. RLS: `authenticated` (guests included) selects a slot whose subject is visible: a workout with a listed
--      `free_workout_listings` row or scheduled by a published programme release, a programme with a listed
--      `program_listings` row, a listed section. `anon` nothing (P-001); no client write (S04-D03).
--   5. `media_assets_select_visible` is replaced by the same condition plus "bound by a readable content slot" (one
--      permissive policy, so advisor 0006 stays clear, as 20261029200009 decided); the `storage.objects` policy
--      `exercise_media_select_slotted` is recreated with the same added branch (no new policy on Storage).
--   6. `private.import_content_media_slots(manifest, payload, dry_run)`, `security invoker`, reads the `content`
--      block of `backend/content/media-slots.v1.json`: created / updated / skipped / unbound; an unbound asset row
--      stays for audit.
--
-- ADR-0003 reading (RFC-0011 §C.3): heroes, card figures, row images and banners are presentation, not training
-- content, so binding them changes no release. Rollback/forward fix: unbind by re-importing the manifest without the
-- slot; the table, enum and widened check stay (a corrective migration may drop them while no slot exists).
-- Seed/fixture impact: none (the committed manifest has an empty payload).

-- 1. Enum and table --------------------------------------------------------------------------------------------------------
create type public.content_media_role as enum ('hero', 'card_figure', 'row_image', 'banner');

create table public.content_media_slots (
  id uuid primary key default gen_random_uuid(),
  workout_id uuid references public.workouts (id) on delete restrict,
  program_id uuid references public.programs (id) on delete restrict,
  section_id uuid references public.content_sections (id) on delete restrict,
  media_role public.content_media_role not null,
  model_variant public.media_model_variant not null default 'neutral',
  media_asset_id uuid not null references public.media_assets (id) on delete restrict,
  approved_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint content_media_slots_one_subject_ck check (num_nonnulls(workout_id, program_id, section_id) = 1)
);
create unique index content_media_slots_workout_uidx
  on public.content_media_slots (workout_id, media_role, model_variant) where workout_id is not null;
create unique index content_media_slots_program_uidx
  on public.content_media_slots (program_id, media_role, model_variant) where program_id is not null;
create unique index content_media_slots_section_uidx
  on public.content_media_slots (section_id, media_role, model_variant) where section_id is not null;
create index content_media_slots_asset_idx on public.content_media_slots (media_asset_id);

comment on table public.content_media_slots is
  'RFC-0011 §C.3: an approved image bound to one workout, programme or section for a role and model variant, outside '
  'the releases. Written only by private.import_content_media_slots().';

create trigger trg_content_media_slots_updated_at
  before update on public.content_media_slots
  for each row execute function private.set_updated_at();

-- 2. Check trigger -------------------------------------------------------------------------------------------------------------
create or replace function private.content_media_slot_check()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_asset public.media_assets%rowtype;
  v_kind text;
  v_names text[];
  v_segment text;
begin
  if num_nonnulls(new.workout_id, new.program_id, new.section_id) <> 1 then
    return new;  -- content_media_slots_one_subject_ck refuses it with 23514
  end if;
  select * into v_asset from public.media_assets ma where ma.id = new.media_asset_id;
  if v_asset.license_kind is distinct from 'azm_proprietary' or coalesce(v_asset.rights_reference, '') = '' then
    raise exception 'MEDIA_SLOT_INVALID: a slot binds only an azm_proprietary asset with a rights reference' using errcode = 'P0001';
  end if;
  if v_asset.media_kind is distinct from 'image' then
    raise exception 'MEDIA_SLOT_INVALID: role % binds an image, not a %', new.media_role, v_asset.media_kind using errcode = 'P0001';
  end if;
  if new.workout_id is not null then
    v_kind := 'workout';
    v_names := array(select w.slug from public.workouts w where w.id = new.workout_id);
  elsif new.program_id is not null then
    v_kind := 'program';
    v_names := array(select p.slug from public.programs p where p.id = new.program_id
                     union all
                     select l.family_key from public.program_listings l where l.program_id = new.program_id);
  else
    v_kind := 'section';
    v_names := array(select s.key from public.content_sections s where s.id = new.section_id);
  end if;
  v_segment := substring(v_asset.object_path from '^content/' || v_kind || '/([a-z0-9]+(?:-[a-z0-9]+)*)/'
                                                   || new.model_variant::text || '/' || new.media_role::text || '-v[0-9]{2}\.webp$');
  if v_segment is null or not (v_segment = any (v_names)) then
    raise exception 'MEDIA_SLOT_INVALID: object path % is not content/%/<%>/%/%-vNN.webp',
      v_asset.object_path, v_kind, array_to_string(v_names, '|'), new.model_variant, new.media_role using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger trg_content_media_slots_check
  before insert or update on public.content_media_slots
  for each row execute function private.content_media_slot_check();

-- 3. Object path convention --------------------------------------------------------------------------------------------------
alter table public.media_assets drop constraint media_assets_object_path_convention_ck;
alter table public.media_assets
  add constraint media_assets_object_path_convention_ck
  check (
    object_path is null
    or object_path ~ '^exercises/[a-z0-9]+(-[a-z0-9]+)*/[1-9][0-9]{0,8}/(primary_image|primary_video|thumbnail)\.(jpg|jpeg|png|webp|mp4)$'
    or object_path ~ '^exercises/ex-[0-9]{4}/(neutral|male|female)/(primary_image|primary_video|thumbnail|poster)-v[0-9]{2}\.(jpg|jpeg|png|webp|mp4)$'
    or object_path ~ '^content/(workout|program|section)/[a-z0-9]+(-[a-z0-9]+)*/(neutral|male|female)/(hero|card_figure|row_image|banner)-v[0-9]{2}\.webp$');

-- 4. RLS ---------------------------------------------------------------------------------------------------------------------------
alter table public.content_media_slots enable row level security;
revoke all on table public.content_media_slots from public, anon, authenticated;
grant select on table public.content_media_slots to authenticated;

-- The subqueries run under the caller's RLS on the listing, section, day and release tables, whose policies admit
-- exactly the listed and non-draft rows, so the condition is the RFC's visibility rule.
create policy content_media_slots_select_visible on public.content_media_slots
  for select to authenticated using (
    (workout_id is not null and (
      exists (select 1 from public.free_workout_listings l
              where l.workout_id = content_media_slots.workout_id and l.unlisted_at is null)
      or exists (select 1 from public.program_days d
                 join public.program_releases pr on pr.id = d.program_release_id and pr.status = 'published'
                 join public.workout_releases wr on wr.id = d.workout_release_id
                 where wr.workout_id = content_media_slots.workout_id)))
    or (program_id is not null and exists (
      select 1 from public.program_listings l where l.program_id = content_media_slots.program_id and l.unlisted_at is null))
    or (section_id is not null and exists (
      select 1 from public.content_sections s where s.id = content_media_slots.section_id and s.unlisted_at is null)));

-- 5. Read policies for content-slotted assets -------------------------------------------------------------------------------
-- The content branch relies on content_media_slots' own policy above (the caller's RLS applies inside a policy).
drop policy media_assets_select_visible on public.media_assets;
create policy media_assets_select_visible on public.media_assets
  for select to authenticated using (
    exists (
      select 1 from public.exercise_media em
      join public.exercise_releases r on r.id = em.exercise_release_id
      where em.media_asset_id = media_assets.id and r.status <> 'draft')
    or exists (
      select 1 from public.exercise_media_slots s
      join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
      where s.media_asset_id = media_assets.id)
    or exists (
      select 1 from public.content_media_slots c where c.media_asset_id = media_assets.id));

drop policy if exists exercise_media_select_slotted on storage.objects;
create policy exercise_media_select_slotted on storage.objects
  for select to authenticated using (
    bucket_id = 'exercise-media'
    and exists (
      select 1
      from public.media_assets ma
      where ma.storage_provider = 'supabase_storage'
        and ma.bucket_id = storage.objects.bucket_id
        and ma.object_path = storage.objects.name
        and (exists (
               select 1 from public.exercise_media_slots s
               join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
               where s.media_asset_id = ma.id)
             or exists (
               select 1 from public.content_media_slots c where c.media_asset_id = ma.id))));

-- 6. Content slot import ----------------------------------------------------------------------------------------------------
-- Contract with the payload (the `content` block of backend/content/media-slots.v1.json):
--   manifest: {content_version, change_note, ...}
--   payload:  {content: [{workout: slug} | {program: slug} | {section: key},
--                        model_variant, media_role, approved_at (ISO timestamp),
--                        asset: {object_path, media_kind ('image'), mime_type ('image/webp'), rights_reference,
--                                byte_size?, width_px?, height_px?, checksum_sha256?}}]}
-- A workout or programme must have a published release; a section must exist. Slots absent from the payload are
-- unbound (the asset row stays). The `slots` block of the same file is private.import_media_slots()'s.
create or replace function private.import_content_media_slots(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_slots jsonb;
  v_entry jsonb;
  v_bad text;
  v_kind text;
  v_name text;
  v_workout uuid;
  v_program uuid;
  v_section uuid;
  v_variant public.media_model_variant;
  v_role public.content_media_role;
  v_asset uuid;
  v_row public.content_media_slots%rowtype;
  v_keep uuid[] := '{}'::uuid[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unbound integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) is distinct from 'object'
     or jsonb_typeof(p_payload -> 'content') is distinct from 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with a content array are required';
  end if;
  v_slots := p_payload -> 'content';
  if not has_table_privilege(current_user, 'public.content_media_slots', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not bind media; run the import as postgres (S04-D02)', current_user;
  end if;

  -- Shape: exactly one subject key, a variant, a role, an approval date and an image asset with its rights.
  select string_agg(coalesce(e ->> 'workout', e ->> 'program', e ->> 'section', '(no subject)') || '/'
                    || coalesce(e ->> 'model_variant', '?') || '/' || coalesce(e ->> 'media_role', '?'), ', ')
  into v_bad
  from (select e from jsonb_array_elements(v_slots) e
        where jsonb_typeof(e) <> 'object'
           or ((e ? 'workout')::int + (e ? 'program')::int + (e ? 'section')::int) <> 1
           or coalesce(e ->> 'workout', e ->> 'program', e ->> 'section', '') = ''
           or coalesce(e ->> 'model_variant', '') not in (select unnest(enum_range(null::public.media_model_variant))::text)
           or coalesce(e ->> 'media_role', '') not in (select unnest(enum_range(null::public.content_media_role))::text)
           or coalesce(e ->> 'approved_at', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
           or jsonb_typeof(e -> 'asset') is distinct from 'object'
           or coalesce(e #>> '{asset,object_path}', '') = ''
           or coalesce(e #>> '{asset,rights_reference}', '') = ''
           or coalesce(e #>> '{asset,media_kind}', '') <> 'image'
           or coalesce(e #>> '{asset,mime_type}', '') <> 'image/webp') x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed content slots (one subject, variant, role, approval date, a webp image path and rights are required): %', v_bad;
  end if;
  select string_agg(s, ', ') into v_bad
  from (select concat_ws('/', case when e ? 'workout' then 'workout' when e ? 'program' then 'program' else 'section' end,
                         coalesce(e ->> 'workout', e ->> 'program', e ->> 'section'), e ->> 'model_variant', e ->> 'media_role') as s
        from jsonb_array_elements(v_slots) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate content slot: %', v_bad;
  end if;
  select string_agg(distinct coalesce(e ->> 'workout', e ->> 'program', e ->> 'section'), ', ') into v_bad
  from jsonb_array_elements(v_slots) e
  where (e ? 'workout' and not exists (
           select 1 from public.workouts w join public.workout_releases r on r.workout_id = w.id and r.status = 'published'
           where w.slug = e ->> 'workout'))
     or (e ? 'program' and not exists (
           select 1 from public.programs p join public.program_releases r on r.program_id = p.id and r.status = 'published'
           where p.slug = e ->> 'program'))
     or (e ? 'section' and not exists (select 1 from public.content_sections s where s.key = e ->> 'section'));
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published workout or programme, or no section, for: %', v_bad;
  end if;
  -- The path names the subject (a programme may use its listing's family key, MED1-D02).
  select string_agg(coalesce(e ->> 'workout', e ->> 'program', e ->> 'section') || '/' || (e ->> 'model_variant') || '/'
                    || (e ->> 'media_role') || ' ' || (e #>> '{asset,object_path}'), ', ')
  into v_bad
  from jsonb_array_elements(v_slots) e
  where not exists (
    select 1
    from (select 'workout' as kind, e ->> 'workout' as name where e ? 'workout'
          union all select 'program', e ->> 'program' where e ? 'program'
          union all select 'program', l.family_key from public.program_listings l join public.programs p on p.id = l.program_id
                    where e ? 'program' and p.slug = e ->> 'program'
          union all select 'section', e ->> 'section' where e ? 'section') n
    where (e #>> '{asset,object_path}') ~ ('^content/' || n.kind || '/' || n.name || '/' || (e ->> 'model_variant') || '/'
                                           || (e ->> 'media_role') || '-v[0-9]{2}\.webp$'));
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: content slots whose asset path is not content/<kind>/<slug>/<variant>/<role>-vNN.webp: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s content slots, content %s', jsonb_array_length(v_slots), coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  scope := 'content_slot';
  for v_entry in select e from jsonb_array_elements(v_slots) e loop
    v_workout := null; v_program := null; v_section := null;
    if v_entry ? 'workout' then
      v_kind := 'workout'; v_name := v_entry ->> 'workout';
      select w.id into v_workout from public.workouts w where w.slug = v_name;
    elsif v_entry ? 'program' then
      v_kind := 'program'; v_name := v_entry ->> 'program';
      select p.id into v_program from public.programs p where p.slug = v_name;
    else
      v_kind := 'section'; v_name := v_entry ->> 'section';
      select s.id into v_section from public.content_sections s where s.key = v_name;
    end if;
    v_variant := (v_entry ->> 'model_variant')::public.media_model_variant;
    v_role := (v_entry ->> 'media_role')::public.content_media_role;
    item := concat_ws('/', v_kind, v_name, v_variant::text, v_role::text);
    detail := v_entry #>> '{asset,object_path}';

    v_asset := null;
    select ma.id into v_asset from public.media_assets ma
    where ma.bucket_id = 'exercise-media' and ma.object_path = v_entry #>> '{asset,object_path}';
    if v_asset is null and not p_dry_run then
      insert into public.media_assets (
        storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference,
        byte_size, width_px, height_px, checksum_sha256)
      values ('supabase_storage', 'exercise-media', v_entry #>> '{asset,object_path}', 'image', 'image/webp', 'azm_proprietary',
              v_entry #>> '{asset,rights_reference}', (v_entry #>> '{asset,byte_size}')::bigint,
              (v_entry #>> '{asset,width_px}')::integer, (v_entry #>> '{asset,height_px}')::integer,
              v_entry #>> '{asset,checksum_sha256}')
      returning id into v_asset;
    end if;

    select * into v_row from public.content_media_slots c
    where c.workout_id is not distinct from v_workout and c.program_id is not distinct from v_program
      and c.section_id is not distinct from v_section and c.model_variant = v_variant and c.media_role = v_role;
    if not found then
      action := 'created'; v_created := v_created + 1;
      if not p_dry_run then
        insert into public.content_media_slots (workout_id, program_id, section_id, media_role, model_variant, media_asset_id, approved_at)
        values (v_workout, v_program, v_section, v_role, v_variant, v_asset, (v_entry ->> 'approved_at')::timestamptz)
        returning * into v_row;
      end if;
    elsif v_row.media_asset_id = v_asset and v_row.approved_at = (v_entry ->> 'approved_at')::timestamptz then
      action := 'skipped'; v_skipped := v_skipped + 1;
    else
      action := 'updated'; v_updated := v_updated + 1;
      if not p_dry_run then
        update public.content_media_slots c
        set media_asset_id = v_asset, approved_at = (v_entry ->> 'approved_at')::timestamptz
        where c.id = v_row.id;
      end if;
    end if;
    if v_row.id is not null then
      v_keep := v_keep || v_row.id;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.content_media_slots c where not (c.id = any (v_keep))
    order by c.workout_id, c.program_id, c.section_id, c.model_variant, c.media_role
  loop
    item := concat_ws('/',
      case when v_row.workout_id is not null then 'workout' when v_row.program_id is not null then 'program' else 'section' end,
      coalesce((select w.slug from public.workouts w where w.id = v_row.workout_id),
               (select p.slug from public.programs p where p.id = v_row.program_id),
               (select s.key from public.content_sections s where s.id = v_row.section_id)),
      v_row.model_variant::text, v_row.media_role::text);
    action := 'unbound';
    detail := 'absent from the payload; the slot is removed and the asset row is kept for audit';
    v_unbound := v_unbound + 1;
    if not p_dry_run then
      delete from public.content_media_slots c where c.id = v_row.id;
    end if;
    return next;
  end loop;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('content slots created=%s updated=%s skipped=%s unbound=%s', v_created, v_updated, v_skipped, v_unbound);
  return next;
end $$;

revoke all on function private.content_media_slot_check() from public, anon, authenticated;
revoke all on function private.import_content_media_slots(jsonb, jsonb, boolean) from public, anon, authenticated;
