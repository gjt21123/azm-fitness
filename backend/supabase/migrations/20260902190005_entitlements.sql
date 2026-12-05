-- AZM provider-neutral entitlement boundary (ADR-0005, S04-D13): definitions and trusted grants.
-- `program_release_entitlements` and `private.can_access_program_release` follow in the
-- programs/workouts migration because they reference program releases.

create table public.entitlement_definitions (
  id uuid primary key default gen_random_uuid(),
  key text not null unique check (key ~ '^[a-z][a-z0-9_]{1,63}$'),
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.user_entitlement_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  entitlement_id uuid not null references public.entitlement_definitions (id) on delete restrict,
  source_type public.entitlement_source_type not null,
  source_reference text not null check (char_length(source_reference) between 1 and 200),
  valid_from timestamptz not null default now(),
  valid_until timestamptz check (valid_until is null or valid_until > valid_from),
  revoked_at timestamptz,
  revoke_reason text check (revoke_reason is null or char_length(revoke_reason) <= 200),
  created_at timestamptz not null default now(),
  unique (source_type, source_reference, entitlement_id)
);
create index user_entitlement_grants_user_idx on public.user_entitlement_grants (user_id, entitlement_id);
create index user_entitlement_grants_active_idx on public.user_entitlement_grants (user_id, entitlement_id)
  where revoked_at is null;
create index user_entitlement_grants_entitlement_idx on public.user_entitlement_grants (entitlement_id);

create or replace function private.has_effective_entitlement(p_user uuid, p_entitlement uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_entitlement_grants g
    join public.entitlement_definitions d on d.id = g.entitlement_id
    where g.user_id = p_user
      and g.entitlement_id = p_entitlement
      and d.is_active
      and g.revoked_at is null
      and g.valid_from <= now()
      and (g.valid_until is null or g.valid_until > now()));
$$;

-- RLS, grants and policies (docs/architecture/ACCESS_MATRIX.md). No Data API role may write.
alter table public.entitlement_definitions enable row level security;
alter table public.user_entitlement_grants enable row level security;

revoke all on table public.entitlement_definitions, public.user_entitlement_grants from public, anon, authenticated;
grant select on table public.entitlement_definitions, public.user_entitlement_grants to authenticated;

create policy entitlement_definitions_select_authenticated on public.entitlement_definitions
  for select to authenticated using (true);
create policy user_entitlement_grants_select_own on public.user_entitlement_grants
  for select to authenticated using (user_id = (select auth.uid()));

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
