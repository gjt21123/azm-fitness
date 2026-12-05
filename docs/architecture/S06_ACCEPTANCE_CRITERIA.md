# S06 acceptance criteria

Status: Accepted in S04 as the stop/go criteria for S06; amended on 2026-09-02 for the Docker-free workflow of [ADR-0006](adr/0006-docker-free-database-workflow.md). S04 created no migration, seed, test or remote change.
Accepted: 2026-09-02
Owner: data/backend owner; the QA/security/release owner reviews independently before any staging apply.
Inputs: [Data model](DATA_MODEL.md), [Access matrix](ACCESS_MATRIX.md), [Threat model](THREAT_MODEL.md), [Supabase cloud audit](SUPABASE_CLOUD_AUDIT.md), [Environments](ENVIRONMENTS.md), and the backend contracts under `contracts/backend/`.

## S06 scope

In scope: the Supabase project layout under `backend/supabase/`, the ten-migration baseline chain in the order fixed by the data model, the synthetic `seed.sql`, pgTAP test functions for every `P-` and `T-` id with a Docker-free runner, applying and proving the chain on the development project `<dev-project-ref>`, a CI workflow definition, and a handoff with actual evidence.

Out of scope: any staging or production apply, Edge Functions, Flutter, production content import (S11), progress read models (S17), and any change to accepted schema semantics. A needed correction is recorded as an `S06-Dxx` decision in the data model with rationale; if it changes grants, policies or RPC behaviour, S06 ends `REVIEW_REQUIRED`, not `READY_FOR_NEXT`.

Prerequisites (missing means `BLOCKED`):

- Supabase CLI 2.116.0 or later on `PATH`, logged in and linked by the owner to `<dev-project-ref>`; `supabase projects list` marks that ref as linked. Agents never handle the database password or access token.
- The Supabase MCP connection to the same project is available for read-only queries, advisors and test execution; `execute_sql` reports its role before it is used for anything but reads.
- The development project holds synthetic data only and no other session is using it.
- `config.toml` sets `[api] max_rows = 1000`, keeps `private` out of `schemas` and `extra_search_path`, and disables anonymous sign-ins; `supabase config push` applies what the CLI supports and the remainder is verified in the Dashboard and recorded.
- No `.env`, keys or real data enter Git. No Docker is installed or required.

## Corrective baseline migration review criteria

| ID | Criterion | How the reviewer checks it |
|---|---|---|
| CM-01 | The corrective migration is the first file of the chain and is named `<timestamp>_baseline_security.sql`. | `supabase migration list --linked` |
| CM-02 | The migration begins with the precondition block below with `v_expected_md5 = '99be20677b456ea8d3be47bdd44fb369'`, the `md5(prosrc)` of `public.rls_auto_enable()` captured read-only through MCP on 2026-09-02. S06 re-reads the hash before writing the file; a different value means the object changed and S06 stops. | read the file; compare with a fresh read-only query |
| CM-03 | Operations run in this order: drop the event trigger, revoke `EXECUTE` from the function while it exists, drop the function, alter default privileges, create `private` and its helpers. No `CASCADE`, no `disable trigger`, no change to `auth`, `storage` or `extensions` objects. | read the file |
| CM-04 | Both states are proven on the development project: (a) drift state: the baseline migration is pushed alone, before any other migration exists, against the real `ensure_rls`/`rls_auto_enable` objects, and the postconditions plus Security Advisor confirm removal; (b) clean state: `supabase db reset --linked` replays the whole chain from an empty database and the precondition emits the "absent" notice. | captured output of both runs, advisor output |
| CM-05 | The three `alter default privileges for role postgres in schema public` statements revoke tables, sequences and functions from `anon` and `authenticated` and `EXECUTE` from `PUBLIC` on functions. Because per-schema default privileges cannot remove PostgreSQL's built-in `PUBLIC` execute (S06-D06), every migration that creates functions also revokes explicitly, and the baseline postcondition raises if any private function stays executable by `PUBLIC`. | `P-006`, `P-005` |
| CM-06 | The postcondition block below runs at the end of the same file and raises on any failure. | `P-007`, captured output |
| CM-07 | The migration header states the forward-only policy: a transaction failure applies nothing; a later defect gets a new migration; recreating any automatic RLS helper needs an ADR. | read the file |
| CM-08 | If `drop event trigger` fails on development for insufficient privilege as `postgres`, S06 stops, records the exact error, and escalates to Supabase support instead of working around it. | handoff evidence |
| CM-09 | Every mutating CLI command is preceded by target verification: `supabase projects list` shows the linked ref `<dev-project-ref>`, and the output is captured. Staging and production are never targeted. | handoff evidence |

Precondition block (verbatim intent; identifiers may be adjusted only for syntax):

```sql
do $$
declare
  v_trigger record;
  v_func record;
  v_expected_md5 constant text := '<recorded-md5-or-NULL>';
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
end $$;
```

Postcondition block:

```sql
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
end $$;
```

Platform event triggers owned by `supabase_admin` (PostgREST DDL watchers, extension access helpers) are expected and are not drift.

## Baseline chain criteria

| ID | Criterion | Verified by |
|---|---|---|
| BC-01 | One migration per data-model chapter in the fixed order; no migration edits another's objects except through explicit forward changes recorded in the handoff. | `supabase migration list --linked`, file review |
| BC-02 | Every table migration contains, in one file: `create table` with all constraints, indexes, triggers, `enable row level security`, `revoke all ... from anon, authenticated`, the explicit grants with column lists, and the policies named exactly as the access matrix. | `P-002`, `P-004`, file review |
| BC-03 | Enum values, column names, types, checks, uniques and partial indexes match the data model exactly. Deviations are listed as `S06-Dxx`. | catalog snapshot review against the data model |
| BC-04 | Only the six RPCs are `security definer`; every function in `public` and `private` sets `search_path = ''` and uses fully qualified names; `revoke execute ... from public, anon` precedes `grant execute ... to authenticated` in the same migration. | `P-005` |
| BC-05 | Release guards, publish validations, `release_events` logging, `validate_profile`, `validate_consent` and `validate_exercise_alternative` behave as the transition table in the data model. | `T-050` to `T-054`, `T-004`, `T-005` |
| BC-06 | RPC behaviour, response JSON keys and error codes match the contracts, including HTTP status mapping through `PTnnn` SQLSTATEs. | `T-030` to `T-044`; one PostgREST call per RPC against the development API with a synthetic user's JWT, captured in the evidence |
| BC-07 | Storage bucket and policy exist as specified; no write policy. | `P-008`, `T-060` |
| BC-08 | Seed is synthetic, idempotent for a clean replay, both-locale complete, and sets `runtime_config.environment = 'development'` on the development project; no mapping or grant rows. | `T-070` |
| BC-09 | Every `P-` and `T-` id has at least one pgTAP assertion. Tests are functions named `tests.test_<id>_<slug>()` created by `backend/supabase/tests/*.sql` (never by a migration) and executed with `select * from runtests('tests'::name, '^test_')`; identities are simulated with `set_config('role', ...)` and `set_config('request.jwt.claims', ...)`; the TAP output contains no `not ok`. | runner output captured from MCP `execute_sql` or `node backend/supabase/tests/run.mjs` |
| BC-10 | `supabase db lint --linked --level warning` is clean or every finding is justified in the handoff. | captured output |
| BC-11 | Two consecutive `supabase db reset --linked --yes` runs produce identical catalog snapshots (tables, columns, constraints, indexes, policies, grants, functions, enum values, seed row counts) computed by the snapshot query in `backend/supabase/tests/snapshot.sql`. | two captured snapshot digests |
| BC-12 | `.github/workflows/supabase.yml` defines a job that runs `migration list --linked`, `db lint --linked` and the test runner against development on pushes to `main` only, using repository secrets; hosted evidence stays `NOT_RUN` until a GitHub remote exists. | file review; handoff |
| BC-13 | Cascade deletion of a synthetic `auth.users` row leaves no orphan in the 36 tables. | `T-071` |
| BC-14 | After the final replay, the Security Advisor shows none of the lints listed in the access matrix and the Performance Advisor shows no unindexed foreign key. | MCP `get_advisors` output captured |

## Verification commands for S06

```bash
supabase --version
```

```bash
supabase projects list
```

```bash
supabase db push --dry-run
```

```bash
supabase db push
```

```bash
supabase db reset --linked --yes
```

```bash
supabase db lint --linked --level warning
```

```bash
supabase migration list --linked
```

The pgTAP run is `select * from runtests('tests'::name, '^test_');` through MCP `execute_sql` or `node backend/supabase/tests/run.mjs`; the advisors are read through MCP `get_advisors` for `security` and `performance`.

## Evidence and stop conditions

- The handoff records every command with `PASS`, `FAIL` or `NOT_RUN` and a one-line result; raw logs stay outside Git.
- Any failing `P-`/`T-` test, lint finding without justification, precondition abort, target-verification mismatch, or privilege error on the drop is a stop: S06 reports `BLOCKED` or `REVIEW_REQUIRED` with the exact output, never a partial `READY_FOR_NEXT`.
- An unlinked CLI or a disconnected MCP is `BLOCKED` before any remote command.

## After S06: staging (separate authorization)

Not part of S06 readiness. Staging does not exist yet; when it is provisioned under the region gate, the release owner links to it explicitly, runs `supabase db push --dry-run`, confirms the pending list equals the chain on `main`, applies once, and repeats the inventory and advisor checks. Any mismatch stops the apply.
