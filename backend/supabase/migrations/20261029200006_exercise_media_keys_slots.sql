-- CNT3b, RFC-0009 M7 (§F; RFC-0001 §E as amended by RFC-0009 §C.1 amendment 4; D-056): stable media keys and
-- media bound to the stable exercise, so a video arrives without a release or a content migration.
--
--   1. `exercises.media_key` (`ex-NNNN`), backfilled `ex-0001`..`ex-0030` from the 1.1.0 ids, then `not null`,
--      `unique` and checked. The key is the 4-digit suffix of the stable exercise id (RFC-0009 §D.1 id rule), so a
--      `before insert` trigger derives it when the writer does not state it; an id outside the
--      `60000000-0000-4000-8000-00000000NNNN` pattern must state one (CNT3b-D06). This keeps the exercise import's
--      body unchanged. An `before update` trigger makes the key immutable (`MEDIA_KEY_IMMUTABLE`).
--   2. `public.media_model_variant` (neutral, male, female; RFC-0001 §E, Q-1 recommendation: modest wear first) and
--      `public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at)`, primary
--      key `(exercise_id, model_variant, media_role)`, index `(media_asset_id)`.
--      * A slot binds only an `azm_proprietary` Storage asset with a `rights_reference` (S11-D06) whose object path
--        is `exercises/<media_key>/<variant>/<media_role>-vNN.<ext>` of that exercise, and a video role to a video
--        (trigger, `MEDIA_SLOT_INVALID`).
--      * RFC-0001 §E's poster rule as amended (CNT3a-D01 moved it here): every variant of an exercise that has a
--        `primary_video` slot also has a `poster` slot, checked at commit by a deferred constraint trigger
--        (`MEDIA_POSTER_MISSING`). `exercise_media` keeps exactly one development placeholder per release, which
--        still satisfies the publish precondition ("a primary image during the transition"), so the release publish
--        guard is unchanged (CNT3b-D07).
--      * RLS: `authenticated` (guests included) selects a slot when its exercise has a published release; `anon`
--        nothing (P-001, CNT3a-D14); no client write (S04-D03).
--   3. `media_assets_object_path_convention_ck` is widened: the S11 pattern
--      `exercises/<slug>/<release_number>/<role>.<ext>` stays valid, and the §F pattern
--      `exercises/<media_key>/<variant>/<role>-vNN.<ext>` is added.
--   4. `media_assets` and `storage.objects` gain a second select policy for `authenticated`: an asset (and its file)
--      bound by a slot of an exercise with a published release. An unbound asset, or one bound to an exercise with
--      only a draft, stays unreadable.
--   5. `private.import_media_slots(manifest, payload, dry_run)`, `security invoker`: creates the Storage asset rows
--      it needs (or reuses one by path), binds slots (`created`/`updated`/`skipped`) and unbinds the slots absent
--      from the payload (`unbound`; the asset row stays for audit, RFC-0009 §H).
--
-- ADR-0003 reading (RFC-0009 Q-12): media show a movement; they never define the prescription or the history,
-- because a snapshot records the release, not the pixels. Binding them outside the release follows ADR-0003's own
-- exception for things that are not training content; the coach approves every file before it is bound.
-- Rollback/forward fix: rebind or unbind by re-importing media-slots.v1.json; the key column and enum stay.

-- 1. Media keys ------------------------------------------------------------------------------------------------------------
alter table public.exercises add column media_key text;

update public.exercises x
set media_key = 'ex-' || substring(x.id::text from '^60000000-0000-4000-8000-00000000([0-9]{4})$')
where x.id::text ~ '^60000000-0000-4000-8000-00000000[0-9]{4}$';

do $$
declare
  v_bad text;
begin
  select string_agg(x.slug, ', ') into v_bad from public.exercises x where x.media_key is null;
  if v_bad is not null then
    raise exception 'CNT3b M7: exercises whose id carries no media key suffix: %', v_bad;
  end if;
end $$;

alter table public.exercises
  alter column media_key set not null,
  add constraint exercises_media_key_key unique (media_key),
  add constraint exercises_media_key_ck check (media_key ~ '^ex-[0-9]{4}$');

create or replace function private.exercise_media_key()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.media_key is null then
      if new.id::text !~ '^60000000-0000-4000-8000-00000000[0-9]{4}$' then
        raise exception 'MEDIA_KEY_REQUIRED: exercise % has no media key and its id % carries no ex-NNNN suffix', new.slug, new.id
          using errcode = 'P0001';
      end if;
      new.media_key := 'ex-' || right(new.id::text, 4);
    end if;
  elsif new.media_key is distinct from old.media_key then
    raise exception 'MEDIA_KEY_IMMUTABLE: the media key of % never changes (%)', old.slug, old.media_key using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger trg_exercises_media_key
  before insert or update on public.exercises
  for each row execute function private.exercise_media_key();

-- 2. Slots ---------------------------------------------------------------------------------------------------------------------
create type public.media_model_variant as enum ('neutral', 'male', 'female');

create table public.exercise_media_slots (
  exercise_id uuid not null references public.exercises (id) on delete restrict,
  model_variant public.media_model_variant not null,
  media_role public.media_role not null,
  media_asset_id uuid not null references public.media_assets (id) on delete restrict,
  approved_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (exercise_id, model_variant, media_role)
);
create index exercise_media_slots_asset_idx on public.exercise_media_slots (media_asset_id);

create trigger trg_exercise_media_slots_updated_at
  before update on public.exercise_media_slots
  for each row execute function private.set_updated_at();

create or replace function private.exercise_media_slot_check()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_asset public.media_assets%rowtype;
  v_key text;
begin
  select * into v_asset from public.media_assets ma where ma.id = new.media_asset_id;
  select x.media_key into v_key from public.exercises x where x.id = new.exercise_id;
  if v_asset.license_kind is distinct from 'azm_proprietary' or coalesce(v_asset.rights_reference, '') = '' then
    raise exception 'MEDIA_SLOT_INVALID: a slot binds only an azm_proprietary asset with a rights reference' using errcode = 'P0001';
  end if;
  if v_asset.object_path !~ ('^exercises/' || v_key || '/' || new.model_variant::text || '/' || new.media_role::text
                            || '-v[0-9]{2}\.(jpg|jpeg|png|webp|mp4)$') then
    raise exception 'MEDIA_SLOT_INVALID: object path % is not exercises/%/%/%-vNN.<ext>',
      v_asset.object_path, v_key, new.model_variant, new.media_role using errcode = 'P0001';
  end if;
  if (new.media_role = 'primary_video') <> (v_asset.media_kind = 'video') then
    raise exception 'MEDIA_SLOT_INVALID: role % does not match media kind %', new.media_role, v_asset.media_kind using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger trg_exercise_media_slots_check
  before insert or update on public.exercise_media_slots
  for each row execute function private.exercise_media_slot_check();

-- RFC-0001 §E as amended: a variant with a looping video has a poster, checked once the transaction's slots are in.
create or replace function private.exercise_media_poster_check()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_row record;
begin
  if tg_op = 'DELETE' then
    v_row := old;
  else
    v_row := new;
  end if;
  if exists (select 1 from public.exercise_media_slots s
             where s.exercise_id = v_row.exercise_id and s.model_variant = v_row.model_variant and s.media_role = 'primary_video')
     and not exists (select 1 from public.exercise_media_slots s
                     where s.exercise_id = v_row.exercise_id and s.model_variant = v_row.model_variant and s.media_role = 'poster') then
    raise exception 'MEDIA_POSTER_MISSING: variant % of exercise % has a primary_video slot but no poster slot',
      v_row.model_variant, v_row.exercise_id using errcode = 'P0001';
  end if;
  return null;
end $$;

create constraint trigger trg_exercise_media_slots_poster
  after insert or update or delete on public.exercise_media_slots
  deferrable initially deferred
  for each row execute function private.exercise_media_poster_check();

alter table public.exercise_media_slots enable row level security;
revoke all on table public.exercise_media_slots from public, anon, authenticated;
grant select on table public.exercise_media_slots to authenticated;

create policy exercise_media_slots_select_published on public.exercise_media_slots
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.exercise_id = exercise_media_slots.exercise_id and r.status = 'published'));

-- 3. Object path convention --------------------------------------------------------------------------------------------------
alter table public.media_assets drop constraint media_assets_object_path_convention_ck;
alter table public.media_assets
  add constraint media_assets_object_path_convention_ck
  check (
    object_path is null
    or object_path ~ '^exercises/[a-z0-9]+(-[a-z0-9]+)*/[1-9][0-9]{0,8}/(primary_image|primary_video|thumbnail)\.(jpg|jpeg|png|webp|mp4)$'
    or object_path ~ '^exercises/ex-[0-9]{4}/(neutral|male|female)/(primary_image|primary_video|thumbnail|poster)-v[0-9]{2}\.(jpg|jpeg|png|webp|mp4)$');

-- 4. Read policies for slotted assets -------------------------------------------------------------------------------------------
create policy media_assets_select_slotted on public.media_assets
  for select to authenticated using (exists (
    select 1 from public.exercise_media_slots s
    join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
    where s.media_asset_id = media_assets.id));

drop policy if exists exercise_media_select_slotted on storage.objects;
create policy exercise_media_select_slotted on storage.objects
  for select to authenticated using (
    bucket_id = 'exercise-media'
    and exists (
      select 1
      from public.media_assets ma
      join public.exercise_media_slots s on s.media_asset_id = ma.id
      join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
      where ma.storage_provider = 'supabase_storage'
        and ma.bucket_id = storage.objects.bucket_id
        and ma.object_path = storage.objects.name));

-- 5. Slot import --------------------------------------------------------------------------------------------------------------
-- Contract with the payload (backend/content/media-slots.v1.json, first written by ART2/SF4i):
--   manifest: {content_version, change_note, ...}
--   payload:  {slots: [{exercise (slug), model_variant, media_role, approved_at (ISO timestamp),
--                       asset: {object_path, media_kind, mime_type, rights_reference,
--                               byte_size?, width_px?, height_px?, duration_seconds?, checksum_sha256?}}]}
create or replace function private.import_media_slots(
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
  v_exercise uuid;
  v_variant public.media_model_variant;
  v_role public.media_role;
  v_asset uuid;
  v_row public.exercise_media_slots%rowtype;
  v_keep text[] := '{}'::text[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unbound integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object' or jsonb_typeof(p_payload -> 'slots') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with a slots array are required';
  end if;
  v_slots := p_payload -> 'slots';
  if not has_table_privilege(current_user, 'public.exercise_media_slots', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not bind media; run the import as postgres (S04-D02)', current_user;
  end if;

  select string_agg(coalesce(e ->> 'exercise', '(unnamed)') || '/' || coalesce(e ->> 'model_variant', '?') || '/' || coalesce(e ->> 'media_role', '?'), ', ')
  into v_bad
  from (select e from jsonb_array_elements(v_slots) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'exercise', '') = ''
           or coalesce(e ->> 'model_variant', '') not in (select unnest(enum_range(null::public.media_model_variant))::text)
           or coalesce(e ->> 'media_role', '') not in (select unnest(enum_range(null::public.media_role))::text)
           or coalesce(e ->> 'approved_at', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
           or jsonb_typeof(e -> 'asset') is distinct from 'object'
           or coalesce(e #>> '{asset,object_path}', '') = ''
           or coalesce(e #>> '{asset,rights_reference}', '') = ''
           or coalesce(e #>> '{asset,media_kind}', '') not in (select unnest(enum_range(null::public.media_kind))::text)
           or coalesce(e #>> '{asset,mime_type}', '') = '') x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed slots (variant, role, approval date, asset path, rights and kind are required): %', v_bad;
  end if;
  select string_agg(s, ', ') into v_bad
  from (select concat_ws('/', e ->> 'exercise', e ->> 'model_variant', e ->> 'media_role') as s
        from jsonb_array_elements(v_slots) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate slot: %', v_bad;
  end if;
  select string_agg(distinct e ->> 'exercise', ', ') into v_bad
  from jsonb_array_elements(v_slots) e
  where not exists (select 1 from public.exercises x join public.exercise_releases r on r.exercise_id = x.id and r.status = 'published'
                    where x.slug = e ->> 'exercise');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published release for exercise: %', v_bad;
  end if;
  select string_agg(concat_ws('/', e ->> 'exercise', e ->> 'model_variant', e ->> 'media_role') || ' ' || (e #>> '{asset,object_path}'), ', ')
  into v_bad
  from jsonb_array_elements(v_slots) e
  join public.exercises x on x.slug = e ->> 'exercise'
  where (e #>> '{asset,object_path}') !~ ('^exercises/' || x.media_key || '/' || (e ->> 'model_variant') || '/' || (e ->> 'media_role')
                                         || '-v[0-9]{2}\.(jpg|jpeg|png|webp|mp4)$')
     or ((e ->> 'media_role') = 'primary_video') <> ((e #>> '{asset,media_kind}') = 'video');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: slots whose asset path or kind does not match exercises/<media_key>/<variant>/<role>-vNN.<ext>: %', v_bad;
  end if;
  select string_agg(distinct (e ->> 'exercise') || '/' || (e ->> 'model_variant'), ', ') into v_bad
  from jsonb_array_elements(v_slots) e
  where e ->> 'media_role' = 'primary_video'
    and not exists (select 1 from jsonb_array_elements(v_slots) p
                    where p ->> 'exercise' = e ->> 'exercise' and p ->> 'model_variant' = e ->> 'model_variant'
                      and p ->> 'media_role' = 'poster');
  if v_bad is not null then
    raise exception 'MEDIA_POSTER_MISSING: variants with a primary_video and no poster: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s slots, content %s', jsonb_array_length(v_slots), coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  scope := 'slot';
  for v_entry in select e from jsonb_array_elements(v_slots) e loop
    select x.id into v_exercise from public.exercises x where x.slug = v_entry ->> 'exercise';
    v_variant := (v_entry ->> 'model_variant')::public.media_model_variant;
    v_role := (v_entry ->> 'media_role')::public.media_role;
    v_keep := v_keep || concat_ws('/', v_exercise::text, v_variant::text, v_role::text);
    item := concat_ws('/', v_entry ->> 'exercise', v_variant::text, v_role::text);
    detail := v_entry #>> '{asset,object_path}';

    select ma.id into v_asset from public.media_assets ma
    where ma.bucket_id = 'exercise-media' and ma.object_path = v_entry #>> '{asset,object_path}';
    if v_asset is null and not p_dry_run then
      insert into public.media_assets (
        storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference,
        byte_size, width_px, height_px, duration_seconds, checksum_sha256)
      values ('supabase_storage', 'exercise-media', v_entry #>> '{asset,object_path}',
              (v_entry #>> '{asset,media_kind}')::public.media_kind, v_entry #>> '{asset,mime_type}', 'azm_proprietary',
              v_entry #>> '{asset,rights_reference}', (v_entry #>> '{asset,byte_size}')::bigint,
              (v_entry #>> '{asset,width_px}')::integer, (v_entry #>> '{asset,height_px}')::integer,
              (v_entry #>> '{asset,duration_seconds}')::numeric, v_entry #>> '{asset,checksum_sha256}')
      returning id into v_asset;
    end if;

    select * into v_row from public.exercise_media_slots s
    where s.exercise_id = v_exercise and s.model_variant = v_variant and s.media_role = v_role;
    if not found then
      action := 'created'; v_created := v_created + 1;
      if not p_dry_run then
        insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at)
        values (v_exercise, v_variant, v_role, v_asset, (v_entry ->> 'approved_at')::timestamptz);
      end if;
    elsif v_row.media_asset_id = v_asset and v_row.approved_at = (v_entry ->> 'approved_at')::timestamptz then
      action := 'skipped'; v_skipped := v_skipped + 1;
    else
      action := 'updated'; v_updated := v_updated + 1;
      if not p_dry_run then
        update public.exercise_media_slots s
        set media_asset_id = v_asset, approved_at = (v_entry ->> 'approved_at')::timestamptz
        where s.exercise_id = v_exercise and s.model_variant = v_variant and s.media_role = v_role;
      end if;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.exercise_media_slots s
    where not (concat_ws('/', s.exercise_id::text, s.model_variant::text, s.media_role::text) = any (v_keep))
    order by s.exercise_id, s.model_variant, s.media_role
  loop
    item := concat_ws('/', (select x.slug from public.exercises x where x.id = v_row.exercise_id),
                      v_row.model_variant::text, v_row.media_role::text);
    action := 'unbound';
    detail := 'absent from the payload; the slot is removed and the asset row is kept for audit';
    v_unbound := v_unbound + 1;
    if not p_dry_run then
      delete from public.exercise_media_slots s
      where s.exercise_id = v_row.exercise_id and s.model_variant = v_row.model_variant and s.media_role = v_row.media_role;
    end if;
    return next;
  end loop;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('slots created=%s updated=%s skipped=%s unbound=%s', v_created, v_updated, v_skipped, v_unbound);
  return next;
end $$;

revoke all on function private.exercise_media_key() from public, anon, authenticated;
revoke all on function private.exercise_media_slot_check() from public, anon, authenticated;
revoke all on function private.exercise_media_poster_check() from public, anon, authenticated;
revoke all on function private.import_media_slots(jsonb, jsonb, boolean) from public, anon, authenticated;
