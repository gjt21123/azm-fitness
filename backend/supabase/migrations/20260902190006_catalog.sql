-- AZM catalog: exercises, immutable releases, translations, relations and media
-- (ADR-0003; S04-D03, S04-D04, S04-D05, S04-D12, S04-D14, S04-D15).

create table public.exercises (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) <= 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.exercise_releases (
  id uuid primary key default gen_random_uuid(),
  exercise_id uuid not null references public.exercises (id) on delete restrict,
  release_number integer not null check (release_number >= 1),
  status public.release_status not null default 'draft',
  difficulty public.fitness_level not null,
  published_at timestamptz,
  retired_at timestamptz,
  published_by text,
  change_note text check (change_note is null or char_length(change_note) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (exercise_id, release_number),
  check (
    (status = 'draft' and published_at is null and retired_at is null)
    or (status = 'published' and published_at is not null and retired_at is null)
    or (status = 'retired' and published_at is not null and retired_at is not null))
);
create unique index exercise_releases_one_published_uidx
  on public.exercise_releases (exercise_id) where status = 'published';
create index exercise_releases_exercise_status_idx on public.exercise_releases (exercise_id, status);

create table public.exercise_translations (
  id uuid primary key default gen_random_uuid(),
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  locale public.locale_code not null,
  name text not null check (char_length(name) between 1 and 120),
  summary text check (summary is null or char_length(summary) <= 300),
  instruction_steps text[] not null check (cardinality(instruction_steps) between 1 and 20),
  coaching_cues text[] not null default '{}'::text[] check (cardinality(coaching_cues) <= 10),
  source_kind public.translation_source_kind not null,
  source_reference text,
  reviewed_by text,
  reviewed_at timestamptz,
  approved_by text,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (exercise_release_id, locale)
);

create table public.exercise_equipment (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  equipment_id uuid not null references public.equipment (id) on delete restrict,
  requirement public.equipment_requirement not null,
  primary key (exercise_release_id, equipment_id)
);
create index exercise_equipment_equipment_idx on public.exercise_equipment (equipment_id);

create table public.exercise_muscles (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  muscle_group_id uuid not null references public.muscle_groups (id) on delete restrict,
  role public.muscle_role not null,
  primary key (exercise_release_id, muscle_group_id)
);
create index exercise_muscles_muscle_idx on public.exercise_muscles (muscle_group_id);

create table public.exercise_alternatives (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  alternative_exercise_id uuid not null references public.exercises (id) on delete restrict,
  sort_order smallint not null check (sort_order >= 1),
  primary key (exercise_release_id, alternative_exercise_id)
);
create index exercise_alternatives_alternative_idx on public.exercise_alternatives (alternative_exercise_id);

create table public.media_assets (
  id uuid primary key default gen_random_uuid(),
  storage_provider public.storage_provider not null,
  bucket_id text,
  object_path text,
  placeholder_key text,
  media_kind public.media_kind not null,
  mime_type text not null check (mime_type in ('image/jpeg', 'image/png', 'image/webp', 'video/mp4')),
  byte_size bigint check (byte_size is null or byte_size > 0),
  width_px integer check (width_px is null or width_px > 0),
  height_px integer check (height_px is null or height_px > 0),
  duration_seconds numeric(8, 2) check (duration_seconds is null or duration_seconds > 0),
  license_kind public.media_license_kind not null,
  rights_reference text,
  checksum_sha256 text check (checksum_sha256 is null or checksum_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  unique (bucket_id, object_path),
  unique (placeholder_key),
  check (object_path is null or (object_path ~ '^[a-z0-9][a-z0-9/_.-]{0,254}$' and position('..' in object_path) = 0)),
  check (placeholder_key is null or placeholder_key ~ '^[a-z0-9_]{1,80}$'),
  check (
    (storage_provider = 'supabase_storage' and bucket_id = 'exercise-media' and object_path is not null
      and placeholder_key is null and license_kind = 'azm_proprietary')
    or (storage_provider = 'bundled_placeholder' and bucket_id is null and object_path is null
      and placeholder_key is not null and license_kind = 'development_placeholder'))
);

create table public.exercise_media (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  media_asset_id uuid not null references public.media_assets (id) on delete restrict,
  media_role public.media_role not null,
  primary key (exercise_release_id, media_role),
  unique (exercise_release_id, media_asset_id)
);
create index exercise_media_asset_idx on public.exercise_media (media_asset_id);

-- Append-only review/publish log (D-003 review record).
create table private.release_events (
  id bigint generated always as identity primary key,
  release_kind text not null check (release_kind in ('exercise', 'program', 'workout')),
  release_id uuid not null,
  from_status public.release_status,
  to_status public.release_status not null,
  actor text not null default current_user,
  note text,
  created_at timestamptz not null default now()
);
alter table private.release_events enable row level security;
revoke all on table private.release_events from public, anon, authenticated;
create index release_events_release_idx on private.release_events (release_kind, release_id);

-- Guards (docs/architecture/DATA_MODEL.md, "Private schema objects").
create or replace function private.child_release_status(p_table text, p_row jsonb)
returns public.release_status
language plpgsql
stable
set search_path = ''
as $$
declare
  v_status public.release_status;
begin
  if p_table in ('exercise_translations', 'exercise_equipment', 'exercise_muscles', 'exercise_alternatives', 'exercise_media') then
    select r.status into v_status from public.exercise_releases r where r.id = (p_row ->> 'exercise_release_id')::uuid;
  elsif p_table in ('program_translations', 'program_days', 'program_release_entitlements') then
    select r.status into v_status from public.program_releases r where r.id = (p_row ->> 'program_release_id')::uuid;
  elsif p_table in ('workout_release_translations', 'workout_blocks') then
    select r.status into v_status from public.workout_releases r where r.id = (p_row ->> 'workout_release_id')::uuid;
  elsif p_table = 'workout_items' then
    select r.status into v_status
    from public.workout_blocks b
    join public.workout_releases r on r.id = b.workout_release_id
    where b.id = (p_row ->> 'workout_block_id')::uuid;
  else
    raise exception 'guard_release_child: unsupported table %', p_table;
  end if;
  return v_status;
end $$;

-- A child row may be inserted, updated or deleted only while its parent release is a draft.
-- A missing parent means the cascade of a draft deletion and is allowed.
create or replace function private.guard_release_child()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_status public.release_status;
begin
  if tg_op in ('UPDATE', 'DELETE') then
    v_status := private.child_release_status(tg_table_name, to_jsonb(old));
    if v_status is not null and v_status <> 'draft' then
      perform private.api_error('RELEASE_IMMUTABLE', 'P0001', jsonb_build_object('table', tg_table_name, 'op', tg_op));
    end if;
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    v_status := private.child_release_status(tg_table_name, to_jsonb(new));
    if v_status is not null and v_status <> 'draft' then
      perform private.api_error('RELEASE_IMMUTABLE', 'P0001', jsonb_build_object('table', tg_table_name, 'op', tg_op));
    end if;
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end $$;

-- Release state machine: draft -> published -> retired (S04-D04).
create or replace function private.guard_release_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_old jsonb;
  v_new jsonb;
begin
  if tg_op = 'DELETE' then
    if old.status <> 'draft' then
      perform private.api_error('RELEASE_IMMUTABLE', 'P0001',
        jsonb_build_object('table', tg_table_name, 'id', old.id, 'status', old.status, 'op', 'DELETE'));
    end if;
    return old;
  end if;

  if old.status = 'draft' then
    if new.status = 'draft' then
      return new;
    elsif new.status = 'published' then
      if tg_table_name = 'exercise_releases' then
        perform private.validate_exercise_release_publish(old.id);
      elsif tg_table_name = 'program_releases' then
        perform private.validate_program_release_publish(old.id);
      elsif tg_table_name = 'workout_releases' then
        perform private.validate_workout_release_publish(old.id);
      end if;
      new.published_at := now();
      new.retired_at := null;
      new.published_by := coalesce(new.published_by, current_user);
      return new;
    else
      perform private.api_error('RELEASE_TRANSITION_INVALID', 'P0001',
        jsonb_build_object('table', tg_table_name, 'id', old.id, 'from', old.status, 'to', new.status));
    end if;
  elsif old.status = 'published' then
    v_old := to_jsonb(old) - 'status' - 'retired_at' - 'updated_at';
    v_new := to_jsonb(new) - 'status' - 'retired_at' - 'updated_at';
    if new.status = 'retired' then
      if v_old <> v_new then
        perform private.api_error('RELEASE_IMMUTABLE', 'P0001',
          jsonb_build_object('table', tg_table_name, 'id', old.id, 'status', old.status, 'op', 'retire_with_changes'));
      end if;
      new.retired_at := now();
      return new;
    elsif new.status = 'published' and v_old = v_new and new.retired_at is null then
      return new;
    end if;
    perform private.api_error('RELEASE_IMMUTABLE', 'P0001',
      jsonb_build_object('table', tg_table_name, 'id', old.id, 'status', old.status, 'op', 'UPDATE'));
  else
    perform private.api_error('RELEASE_IMMUTABLE', 'P0001',
      jsonb_build_object('table', tg_table_name, 'id', old.id, 'status', old.status, 'op', 'UPDATE'));
  end if;
  return new;
end $$;

create or replace function private.log_release_event()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    insert into private.release_events (release_kind, release_id, from_status, to_status, actor, note)
    values (replace(tg_table_name, '_releases', ''), new.id, null, new.status, current_user, new.change_note);
  elsif old.status is distinct from new.status then
    insert into private.release_events (release_kind, release_id, from_status, to_status, actor, note)
    values (replace(tg_table_name, '_releases', ''), new.id, old.status, new.status, current_user, new.change_note);
  end if;
  return null;
end $$;

create or replace function private.validate_exercise_release_publish(p_release uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_env text := private.environment();
begin
  if (select count(distinct t.locale) from public.exercise_translations t
      where t.exercise_release_id = p_release and t.approved_at is not null and t.approved_by is not null) < 2 then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'translations_approved_ar_en', 'release_id', p_release));
  end if;
  if not exists (select 1 from public.exercise_muscles m where m.exercise_release_id = p_release and m.role = 'primary') then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'primary_muscle', 'release_id', p_release));
  end if;
  if not exists (select 1 from public.exercise_media em
                 where em.exercise_release_id = p_release and em.media_role in ('primary_image', 'primary_video')) then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'primary_media', 'release_id', p_release));
  end if;
  if v_env not in ('local', 'development') and exists (
      select 1 from public.exercise_media em
      join public.media_assets ma on ma.id = em.media_asset_id
      where em.exercise_release_id = p_release and ma.storage_provider = 'bundled_placeholder') then
    perform private.api_error('PLACEHOLDER_MEDIA_FORBIDDEN', 'P0001',
      jsonb_build_object('environment', v_env, 'release_id', p_release));
  end if;
end $$;

create or replace function private.validate_exercise_alternative()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.alternative_exercise_id = (select r.exercise_id from public.exercise_releases r where r.id = new.exercise_release_id) then
    perform private.api_error('ALTERNATIVE_INVALID', 'P0001',
      jsonb_build_object('exercise_release_id', new.exercise_release_id, 'alternative_exercise_id', new.alternative_exercise_id));
  end if;
  return new;
end $$;

-- Triggers.
create trigger trg_exercises_updated_at
  before update on public.exercises
  for each row execute function private.set_updated_at();
create trigger trg_exercise_releases_guard
  before update or delete on public.exercise_releases
  for each row execute function private.guard_release_transition();
create trigger trg_exercise_releases_updated_at
  before update on public.exercise_releases
  for each row execute function private.set_updated_at();
create trigger trg_exercise_releases_log
  after insert or update of status on public.exercise_releases
  for each row execute function private.log_release_event();
create trigger trg_exercise_translations_guard
  before insert or update or delete on public.exercise_translations
  for each row execute function private.guard_release_child();
create trigger trg_exercise_translations_updated_at
  before update on public.exercise_translations
  for each row execute function private.set_updated_at();
create trigger trg_exercise_equipment_guard
  before insert or update or delete on public.exercise_equipment
  for each row execute function private.guard_release_child();
create trigger trg_exercise_muscles_guard
  before insert or update or delete on public.exercise_muscles
  for each row execute function private.guard_release_child();
create trigger trg_exercise_alternatives_guard
  before insert or update or delete on public.exercise_alternatives
  for each row execute function private.guard_release_child();
create trigger trg_exercise_alternatives_validate
  before insert or update on public.exercise_alternatives
  for each row execute function private.validate_exercise_alternative();
create trigger trg_exercise_media_guard
  before insert or update or delete on public.exercise_media
  for each row execute function private.guard_release_child();

-- RLS, grants and policies (docs/architecture/ACCESS_MATRIX.md): read-only, non-draft only.
alter table public.exercises enable row level security;
alter table public.exercise_releases enable row level security;
alter table public.exercise_translations enable row level security;
alter table public.exercise_equipment enable row level security;
alter table public.exercise_muscles enable row level security;
alter table public.exercise_alternatives enable row level security;
alter table public.media_assets enable row level security;
alter table public.exercise_media enable row level security;

revoke all on table public.exercises, public.exercise_releases, public.exercise_translations, public.exercise_equipment,
  public.exercise_muscles, public.exercise_alternatives, public.media_assets, public.exercise_media
  from public, anon, authenticated;
grant select on table public.exercises, public.exercise_releases, public.exercise_translations, public.exercise_equipment,
  public.exercise_muscles, public.exercise_alternatives, public.media_assets, public.exercise_media
  to authenticated;

create policy exercises_select_released on public.exercises
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.exercise_id = exercises.id and r.status <> 'draft'));
create policy exercise_releases_select_released on public.exercise_releases
  for select to authenticated using (status <> 'draft');
create policy exercise_translations_select_released on public.exercise_translations
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_translations.exercise_release_id and r.status <> 'draft'));
create policy exercise_equipment_select_released on public.exercise_equipment
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_equipment.exercise_release_id and r.status <> 'draft'));
create policy exercise_muscles_select_released on public.exercise_muscles
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_muscles.exercise_release_id and r.status <> 'draft'));
create policy exercise_alternatives_select_released on public.exercise_alternatives
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_alternatives.exercise_release_id and r.status <> 'draft'));
create policy media_assets_select_released on public.media_assets
  for select to authenticated using (exists (
    select 1 from public.exercise_media em
    join public.exercise_releases r on r.id = em.exercise_release_id
    where em.media_asset_id = media_assets.id and r.status <> 'draft'));
create policy exercise_media_select_released on public.exercise_media
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_media.exercise_release_id and r.status <> 'draft'));

-- Revoke the built-in PUBLIC EXECUTE from every private function (per-schema default privileges cannot do this).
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
