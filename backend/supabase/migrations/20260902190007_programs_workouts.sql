-- AZM programs and workout prescriptions: stable identities, immutable releases, translations,
-- blocks, items, schedule days and the program-release entitlement mapping (ADR-0003, ADR-0005).

create table public.workouts (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) <= 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.workout_releases (
  id uuid primary key default gen_random_uuid(),
  workout_id uuid not null references public.workouts (id) on delete restrict,
  release_number integer not null check (release_number >= 1),
  status public.release_status not null default 'draft',
  estimated_duration_seconds integer
    check (estimated_duration_seconds is null or estimated_duration_seconds between 60 and 14400),
  published_at timestamptz,
  retired_at timestamptz,
  published_by text,
  change_note text check (change_note is null or char_length(change_note) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workout_id, release_number),
  check (
    (status = 'draft' and published_at is null and retired_at is null)
    or (status = 'published' and published_at is not null and retired_at is null)
    or (status = 'retired' and published_at is not null and retired_at is not null))
);
create unique index workout_releases_one_published_uidx
  on public.workout_releases (workout_id) where status = 'published';
create index workout_releases_workout_status_idx on public.workout_releases (workout_id, status);

create table public.workout_release_translations (
  id uuid primary key default gen_random_uuid(),
  workout_release_id uuid not null references public.workout_releases (id) on delete cascade,
  locale public.locale_code not null,
  title text not null check (char_length(title) between 1 and 120),
  notes text check (notes is null or char_length(notes) <= 1000),
  source_kind public.translation_source_kind not null,
  source_reference text,
  reviewed_by text,
  reviewed_at timestamptz,
  approved_by text,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workout_release_id, locale)
);

create table public.workout_blocks (
  id uuid primary key default gen_random_uuid(),
  workout_release_id uuid not null references public.workout_releases (id) on delete cascade,
  sort_order smallint not null check (sort_order >= 1),
  block_kind public.block_kind not null,
  rounds smallint not null default 1 check (rounds >= 1),
  rest_between_rounds_seconds integer not null default 0 check (rest_between_rounds_seconds >= 0),
  created_at timestamptz not null default now(),
  unique (workout_release_id, sort_order),
  check (rounds = 1 or block_kind = 'circuit')
);

create table public.workout_items (
  id uuid primary key default gen_random_uuid(),
  workout_block_id uuid not null references public.workout_blocks (id) on delete cascade,
  sort_order smallint not null check (sort_order >= 1),
  exercise_release_id uuid not null references public.exercise_releases (id) on delete restrict,
  target_kind public.target_kind not null,
  target_min numeric(8, 2) not null check (target_min >= 0),
  target_max numeric(8, 2) check (target_max is null or target_max >= target_min),
  sets smallint not null default 1 check (sets >= 1),
  rest_seconds integer not null default 0 check (rest_seconds >= 0),
  tempo text check (tempo is null or tempo ~ '^[0-9X]{4}$'),
  created_at timestamptz not null default now(),
  unique (workout_block_id, sort_order)
);
create index workout_items_exercise_release_idx on public.workout_items (exercise_release_id);

create table public.programs (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) <= 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.program_releases (
  id uuid primary key default gen_random_uuid(),
  program_id uuid not null references public.programs (id) on delete restrict,
  release_number integer not null check (release_number >= 1),
  status public.release_status not null default 'draft',
  goal_id uuid not null references public.goals (id) on delete restrict,
  difficulty public.fitness_level not null,
  duration_weeks smallint not null check (duration_weeks between 1 and 52),
  sessions_per_week smallint not null check (sessions_per_week between 1 and 7),
  published_at timestamptz,
  retired_at timestamptz,
  published_by text,
  change_note text check (change_note is null or char_length(change_note) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (program_id, release_number),
  check (
    (status = 'draft' and published_at is null and retired_at is null)
    or (status = 'published' and published_at is not null and retired_at is null)
    or (status = 'retired' and published_at is not null and retired_at is not null))
);
create unique index program_releases_one_published_uidx
  on public.program_releases (program_id) where status = 'published';
create index program_releases_program_status_idx on public.program_releases (program_id, status);
create index program_releases_goal_idx on public.program_releases (goal_id);

create table public.program_translations (
  id uuid primary key default gen_random_uuid(),
  program_release_id uuid not null references public.program_releases (id) on delete cascade,
  locale public.locale_code not null,
  title text not null check (char_length(title) between 1 and 120),
  description text not null check (char_length(description) <= 2000),
  source_kind public.translation_source_kind not null,
  source_reference text,
  reviewed_by text,
  reviewed_at timestamptz,
  approved_by text,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (program_release_id, locale)
);

create table public.program_days (
  id uuid primary key default gen_random_uuid(),
  program_release_id uuid not null references public.program_releases (id) on delete cascade,
  week_number smallint not null check (week_number >= 1),
  day_number smallint not null check (day_number between 1 and 7),
  workout_release_id uuid not null references public.workout_releases (id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (program_release_id, week_number, day_number)
);
create index program_days_workout_release_idx on public.program_days (workout_release_id);

create table public.program_release_entitlements (
  program_release_id uuid primary key references public.program_releases (id) on delete restrict,
  entitlement_id uuid not null references public.entitlement_definitions (id) on delete restrict,
  created_at timestamptz not null default now()
);
create index program_release_entitlements_entitlement_idx on public.program_release_entitlements (entitlement_id);

-- Publish validations and access helper.
create or replace function private.validate_workout_release_publish(p_release uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if (select count(distinct t.locale) from public.workout_release_translations t
      where t.workout_release_id = p_release and t.approved_at is not null and t.approved_by is not null) < 2 then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'translations_approved_ar_en', 'release_id', p_release));
  end if;
  if not exists (select 1 from public.workout_blocks b where b.workout_release_id = p_release) then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'blocks', 'release_id', p_release));
  end if;
  if exists (select 1 from public.workout_blocks b
             where b.workout_release_id = p_release
               and not exists (select 1 from public.workout_items i where i.workout_block_id = b.id)) then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'block_items', 'release_id', p_release));
  end if;
  if exists (select 1 from public.workout_blocks b
             join public.workout_items i on i.workout_block_id = b.id
             join public.exercise_releases er on er.id = i.exercise_release_id
             where b.workout_release_id = p_release and er.status <> 'published') then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'exercise_releases_published', 'release_id', p_release));
  end if;
end $$;

create or replace function private.validate_program_release_publish(p_release uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if (select count(distinct t.locale) from public.program_translations t
      where t.program_release_id = p_release and t.approved_at is not null and t.approved_by is not null) < 2 then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'translations_approved_ar_en', 'release_id', p_release));
  end if;
  if not exists (select 1 from public.program_days d where d.program_release_id = p_release) then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'days', 'release_id', p_release));
  end if;
  if exists (select 1 from public.program_days d
             join public.program_releases r on r.id = d.program_release_id
             where d.program_release_id = p_release and d.week_number > r.duration_weeks) then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'week_within_duration', 'release_id', p_release));
  end if;
  if exists (select 1 from public.program_days d
             join public.workout_releases wr on wr.id = d.workout_release_id
             where d.program_release_id = p_release and wr.status <> 'published') then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'workout_releases_published', 'release_id', p_release));
  end if;
  if not exists (select 1 from public.program_releases r
                 join public.goals g on g.id = r.goal_id
                 where r.id = p_release and g.is_active) then
    perform private.api_error('RELEASE_PUBLISH_BLOCKED', 'P0001',
      jsonb_build_object('rule', 'goal_active', 'release_id', p_release));
  end if;
end $$;

create or replace function private.can_access_program_release(p_user uuid, p_release uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
    from public.program_releases r
    left join public.program_release_entitlements pre on pre.program_release_id = r.id
    where r.id = p_release
      and r.status = 'published'
      and (pre.entitlement_id is null or private.has_effective_entitlement(p_user, pre.entitlement_id)));
$$;

-- Triggers.
create trigger trg_workouts_updated_at
  before update on public.workouts
  for each row execute function private.set_updated_at();
create trigger trg_workout_releases_guard
  before update or delete on public.workout_releases
  for each row execute function private.guard_release_transition();
create trigger trg_workout_releases_updated_at
  before update on public.workout_releases
  for each row execute function private.set_updated_at();
create trigger trg_workout_releases_log
  after insert or update of status on public.workout_releases
  for each row execute function private.log_release_event();
create trigger trg_workout_release_translations_guard
  before insert or update or delete on public.workout_release_translations
  for each row execute function private.guard_release_child();
create trigger trg_workout_release_translations_updated_at
  before update on public.workout_release_translations
  for each row execute function private.set_updated_at();
create trigger trg_workout_blocks_guard
  before insert or update or delete on public.workout_blocks
  for each row execute function private.guard_release_child();
create trigger trg_workout_items_guard
  before insert or update or delete on public.workout_items
  for each row execute function private.guard_release_child();
create trigger trg_programs_updated_at
  before update on public.programs
  for each row execute function private.set_updated_at();
create trigger trg_program_releases_guard
  before update or delete on public.program_releases
  for each row execute function private.guard_release_transition();
create trigger trg_program_releases_updated_at
  before update on public.program_releases
  for each row execute function private.set_updated_at();
create trigger trg_program_releases_log
  after insert or update of status on public.program_releases
  for each row execute function private.log_release_event();
create trigger trg_program_translations_guard
  before insert or update or delete on public.program_translations
  for each row execute function private.guard_release_child();
create trigger trg_program_translations_updated_at
  before update on public.program_translations
  for each row execute function private.set_updated_at();
create trigger trg_program_days_guard
  before insert or update or delete on public.program_days
  for each row execute function private.guard_release_child();
create trigger trg_program_release_entitlements_guard
  before insert or update or delete on public.program_release_entitlements
  for each row execute function private.guard_release_child();

-- RLS, grants and policies (docs/architecture/ACCESS_MATRIX.md).
alter table public.workouts enable row level security;
alter table public.workout_releases enable row level security;
alter table public.workout_release_translations enable row level security;
alter table public.workout_blocks enable row level security;
alter table public.workout_items enable row level security;
alter table public.programs enable row level security;
alter table public.program_releases enable row level security;
alter table public.program_translations enable row level security;
alter table public.program_days enable row level security;
alter table public.program_release_entitlements enable row level security;

revoke all on table public.workouts, public.workout_releases, public.workout_release_translations, public.workout_blocks,
  public.workout_items, public.programs, public.program_releases, public.program_translations, public.program_days,
  public.program_release_entitlements from public, anon, authenticated;
grant select on table public.workouts, public.workout_releases, public.workout_release_translations, public.workout_blocks,
  public.workout_items, public.programs, public.program_releases, public.program_translations, public.program_days,
  public.program_release_entitlements to authenticated;

create policy workouts_select_released on public.workouts
  for select to authenticated using (exists (
    select 1 from public.workout_releases r
    where r.workout_id = workouts.id and r.status <> 'draft'));
create policy workout_releases_select_released on public.workout_releases
  for select to authenticated using (status <> 'draft');
create policy workout_release_translations_select_released on public.workout_release_translations
  for select to authenticated using (exists (
    select 1 from public.workout_releases r
    where r.id = workout_release_translations.workout_release_id and r.status <> 'draft'));
create policy workout_blocks_select_released on public.workout_blocks
  for select to authenticated using (exists (
    select 1 from public.workout_releases r
    where r.id = workout_blocks.workout_release_id and r.status <> 'draft'));
create policy workout_items_select_released on public.workout_items
  for select to authenticated using (exists (
    select 1 from public.workout_blocks b
    join public.workout_releases r on r.id = b.workout_release_id
    where b.id = workout_items.workout_block_id and r.status <> 'draft'));
create policy programs_select_released on public.programs
  for select to authenticated using (exists (
    select 1 from public.program_releases r
    where r.program_id = programs.id and r.status <> 'draft'));
create policy program_releases_select_released on public.program_releases
  for select to authenticated using (status <> 'draft');
create policy program_translations_select_released on public.program_translations
  for select to authenticated using (exists (
    select 1 from public.program_releases r
    where r.id = program_translations.program_release_id and r.status <> 'draft'));
create policy program_days_select_released on public.program_days
  for select to authenticated using (exists (
    select 1 from public.program_releases r
    where r.id = program_days.program_release_id and r.status <> 'draft'));
create policy program_release_entitlements_select_authenticated on public.program_release_entitlements
  for select to authenticated using (true);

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
