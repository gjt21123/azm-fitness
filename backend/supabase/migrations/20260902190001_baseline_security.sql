-- AZM baseline security migration (S06; ADR-0006 Docker-free workflow).
-- Forward-only: a transaction failure applies nothing; a later defect receives a new
-- migration; recreating any automatic RLS helper requires a new ADR
-- (docs/architecture/SUPABASE_CLOUD_AUDIT.md, docs/architecture/S06_ACCEPTANCE_CRITERIA.md).
--
-- 1. Corrective removal of the unmanaged auto-RLS event trigger `ensure_rls` and the
--    SECURITY DEFINER function `public.rls_auto_enable()` (criteria CM-01 to CM-09).
-- 2. Default-privilege opt-out for future `public` objects (ADR-0002; Data API change of 28 April 2026).
-- 3. `private` schema, runtime configuration and generic helpers.

-- Precondition (CM-02): validate the drift objects or confirm their absence.
do $$
declare
  v_trigger record;
  v_func record;
  v_expected_md5 constant text := '99be20677b456ea8d3be47bdd44fb369';
begin
  select e.evtname, e.evtevent, e.evttags, r.rolname as owner, e.evtfoid
    into v_trigger
  from pg_event_trigger e
  join pg_roles r on r.oid = e.evtowner
  where e.evtname = 'ensure_rls';

  select p.oid, r.rolname as owner, p.prosecdef, p.proconfig, p.pronargs,
         p.prorettype::regtype::text as rettype, md5(p.prosrc) as body_md5,
         p.prosrc ilike '%enable row level security%' as enables_rls
    into v_func
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  join pg_roles r on r.oid = p.proowner
  where n.nspname = 'public' and p.proname = 'rls_auto_enable';

  if v_trigger is null and v_func is null then
    raise notice 'azm baseline: drift objects absent; clean environment';
    return;
  end if;

  if v_trigger is not null and (
       v_trigger.owner <> 'postgres'
    or v_trigger.evtevent <> 'ddl_command_end'
    or v_trigger.evttags is null
    or not (v_trigger.evttags @> array['CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO'])
    or v_func is null
    or v_trigger.evtfoid <> v_func.oid) then
    raise exception 'azm baseline: unexpected ensure_rls definition; aborting';
  end if;

  if v_func is not null and (
       v_func.owner <> 'postgres'
    or not v_func.prosecdef
    or v_func.rettype <> 'event_trigger'
    or v_func.pronargs <> 0
    or coalesce(array_to_string(v_func.proconfig, ','), '') not like '%search_path=pg_catalog%'
    or not v_func.enables_rls
    or (v_expected_md5 is not null and v_func.body_md5 <> v_expected_md5)) then
    raise exception 'azm baseline: unexpected rls_auto_enable definition; aborting';
  end if;

  if v_func is not null and exists (
    select 1 from pg_depend d
    where d.refclassid = 'pg_proc'::regclass
      and d.refobjid = v_func.oid
      and d.classid <> 'pg_event_trigger'::regclass
      and d.deptype <> 'i') then
    raise exception 'azm baseline: rls_auto_enable has unexpected dependents; aborting';
  end if;

  raise notice 'azm baseline: drift objects present and validated; removing';
end $$;

-- CM-03: trigger first, then executable access, then the function.
drop event trigger if exists ensure_rls;

do $$
begin
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'rls_auto_enable') then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated, service_role;
  end if;
end $$;

drop function if exists public.rls_auto_enable();

-- CM-05: future public objects created by postgres are not exposed by default.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from public, anon, authenticated;

-- Private schema: never exposed through the Data API (S04-D01).
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
-- Per-schema default privileges cannot remove the built-in PUBLIC EXECUTE on functions (PostgreSQL adds
-- per-schema entries to the global defaults), so every migration that creates private functions ends with
-- an explicit revoke sweep; public functions revoke explicitly as well.

create table private.runtime_config (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);
alter table private.runtime_config enable row level security;
revoke all on table private.runtime_config from public, anon, authenticated;

create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end $$;

create or replace function private.environment()
returns text
language sql
stable
set search_path = ''
as $$
  select coalesce((select c.value from private.runtime_config c where c.key = 'environment'), 'production');
$$;

create or replace function private.current_local_date(p_instant timestamptz, p_timezone text)
returns date
language sql
stable
set search_path = ''
as $$
  select (p_instant at time zone p_timezone)::date;
$$;

-- Raises an application error whose message is the AZM code and whose SQLSTATE is a
-- PostgREST-mapped status (contracts/backend/error-codes.v1.md).
create or replace function private.api_error(p_code text, p_sqlstate text, p_detail jsonb default '{}'::jsonb)
returns void
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode = p_sqlstate, message = p_code, detail = p_detail::text;
end $$;

comment on schema private is 'AZM internal helpers and guards; no Data API role has USAGE (S04-D01).';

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

-- Postcondition (CM-06).
do $$
begin
  if exists (select 1 from pg_event_trigger where evtname = 'ensure_rls') then
    raise exception 'azm baseline: ensure_rls still exists';
  end if;
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'rls_auto_enable') then
    raise exception 'azm baseline: rls_auto_enable still exists';
  end if;
  if exists (
    select 1 from pg_event_trigger e join pg_roles r on r.oid = e.evtowner
    where r.rolname = 'postgres') then
    raise exception 'azm baseline: an event trigger owned by postgres remains';
  end if;
  if exists (
    select 1
    from pg_default_acl d
    join pg_namespace n on n.oid = d.defaclnamespace
    join pg_roles owner on owner.oid = d.defaclrole
    cross join lateral aclexplode(d.defaclacl) a
    join pg_roles grantee on grantee.oid = a.grantee
    where n.nspname = 'public' and owner.rolname = 'postgres'
      and grantee.rolname in ('anon', 'authenticated')) then
    raise exception 'azm baseline: default privileges still grant anon or authenticated';
  end if;
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and (p.proacl is null or exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0))) then
    raise exception 'azm baseline: a private function is executable by PUBLIC';
  end if;
  if has_schema_privilege('anon', 'private', 'USAGE') or has_schema_privilege('authenticated', 'private', 'USAGE') then
    raise exception 'azm baseline: private schema is reachable by a Data API role';
  end if;
end $$;
