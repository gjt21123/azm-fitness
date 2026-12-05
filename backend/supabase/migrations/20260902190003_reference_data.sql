-- AZM reference data: goals, equipment, muscle groups and their translation rows (S04-D18).
-- Read-only for authenticated; no Data API role may write (S04-D03).

create table public.goals (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_]{1,40}$'),
  sort_order smallint not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.goal_translations (
  goal_id uuid not null references public.goals (id) on delete cascade,
  locale public.locale_code not null,
  name text not null check (char_length(name) between 1 and 80),
  description text check (description is null or char_length(description) <= 300),
  primary key (goal_id, locale)
);

create table public.equipment (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_]{1,40}$'),
  sort_order smallint not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.equipment_translations (
  equipment_id uuid not null references public.equipment (id) on delete cascade,
  locale public.locale_code not null,
  name text not null check (char_length(name) between 1 and 80),
  primary key (equipment_id, locale)
);

create table public.muscle_groups (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_]{1,40}$'),
  sort_order smallint not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.muscle_group_translations (
  muscle_group_id uuid not null references public.muscle_groups (id) on delete cascade,
  locale public.locale_code not null,
  name text not null check (char_length(name) between 1 and 80),
  primary key (muscle_group_id, locale)
);

-- RLS, grants and policies (docs/architecture/ACCESS_MATRIX.md).
alter table public.goals enable row level security;
alter table public.goal_translations enable row level security;
alter table public.equipment enable row level security;
alter table public.equipment_translations enable row level security;
alter table public.muscle_groups enable row level security;
alter table public.muscle_group_translations enable row level security;

revoke all on table public.goals, public.goal_translations, public.equipment, public.equipment_translations,
  public.muscle_groups, public.muscle_group_translations from public, anon, authenticated;
grant select on table public.goals, public.goal_translations, public.equipment, public.equipment_translations,
  public.muscle_groups, public.muscle_group_translations to authenticated;

create policy goals_select_authenticated on public.goals
  for select to authenticated using (true);
create policy goal_translations_select_authenticated on public.goal_translations
  for select to authenticated using (true);
create policy equipment_select_authenticated on public.equipment
  for select to authenticated using (true);
create policy equipment_translations_select_authenticated on public.equipment_translations
  for select to authenticated using (true);
create policy muscle_groups_select_authenticated on public.muscle_groups
  for select to authenticated using (true);
create policy muscle_group_translations_select_authenticated on public.muscle_group_translations
  for select to authenticated using (true);
