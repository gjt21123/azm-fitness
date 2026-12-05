# Supabase cloud audit

Audit date: 2026-08-31
Mode: read-only through Supabase MCP. Read-only catalog `SELECT` queries were executed; no DDL, DML or remote mutation was executed.

## Project inventory

| Field | Observed value |
|---|---|
| Project | `AZM` |
| Project ref | `<dev-project-ref>` |
| Environment classification | `development` only (accepted S03); never staging or production |
| Health | `ACTIVE_HEALTHY` |
| PostgreSQL | `17.6.1` |
| Region | `ap-northeast-2` (Seoul) |
| Auth users | 0 |
| Public/private application tables | 0 |
| Remote migrations | 0 |
| Storage buckets | 0 |
| Edge Functions | 0 |
| Performance advisor findings | 0 |

The available MCP tools did not expose Auth provider configuration. Email/password, Confirm Email, anonymous sign-ins, redirect URLs and password policy remain `NOT_VERIFIED`.

## Security drift

The Security Advisor reports that `public.rls_auto_enable()` is a `SECURITY DEFINER` event-trigger function executable by both `anon` and `authenticated`:

- lint `0028_anon_security_definer_function_executable`;
- lint `0029_authenticated_security_definer_function_executable`.

Read-only `pg_catalog` inspection found:

- owner `postgres`, language `plpgsql`, no arguments, `RETURNS event_trigger`;
- `SECURITY DEFINER`, `search_path = pg_catalog`, volatile and parallel-unsafe;
- explicit execute access for `PUBLIC`, `anon`, `authenticated`, `service_role` and `postgres`;
- event trigger `ensure_rls`, owned by `postgres`, fires on `ddl_command_end` for `CREATE TABLE`, `CREATE TABLE AS` and `SELECT INTO`;
- it dynamically attempts to enable RLS on new `public` tables and catches/logs failures instead of failing the DDL;
- it is not extension-owned and has no application-table dependencies.

This drift is not represented in local or remote migration history. AZM migrations require explicit RLS and grants, so S03 rejects retaining or relocating this helper: the accepted outcome is its removal through the first reviewed corrective migration in the baseline chain. Do not patch it manually in Dashboard.

## Accepted migration-based remediation plan

The remediation is a plan only in S03. S04 reviewed the exact object/grant/RLS design and threat model and recorded stop/go review criteria, including the precondition and postcondition blocks, in [S06 acceptance criteria](S06_ACCEPTANCE_CRITERIA.md). Under [ADR-0006](adr/0006-docker-free-database-workflow.md) S06 creates the migration with `supabase migration new`, pushes it first and alone to the development project to prove the drift path on the real objects, then proves the clean path with `supabase db reset --linked`. No SQL from this plan was executed remotely in S03 or S04.

The corrective migration must be safe on both states: the drift objects exist in the current cloud-development project but are absent from a replayed development database and from a clean staging/production project.

1. Inspect catalog preconditions without mutation. If either object exists, validate the recorded owner, kind, function signature/body hash or reviewed definition, trigger events and dependency set. Abort on an unexpected object rather than dropping by name alone.
2. In one transactional migration, remove `ensure_rls` before its target function, revoke executable access while the function exists, then remove `public.rls_auto_enable()`. Absence is a valid clean-environment state; an unexpected conflicting object is not.
3. In the same baseline security change, opt future `public` objects out of automatic Data API privileges where the effective project defaults permit it. This is prospective only and does not replace the per-object inventory or explicit grants.
4. Every later application-table migration explicitly declares least-privilege object grants, enables RLS and creates its policies. The [28 April 2026 Supabase change](https://github.com/orgs/supabase/discussions/45329) means automatic Data API exposure cannot be assumed; grants and RLS are separate controls.
5. Postconditions prove the event trigger and function are absent, no equivalent unmanaged auto-RLS trigger remains, intended objects alone are reachable by each Data API role, and Security Advisor no longer reports lints `0028`/`0029`. Positive and negative RLS/privilege tests run after a clean replay.

The migration is forward-only after release. A transaction failure rolls it back; a later dependency or behavior defect receives a new reviewed forward-fix migration. Recreating an automatic RLS helper requires a new ADR and cannot be an emergency rollback shortcut.

## Remaining release gates

- The existing project is classified development-only and, under ADR-0006, is the verification database: the first remote write is the S06 baseline migration applied from committed files as `postgres`, followed by the clean replay. Dashboard and ad hoc DDL remain prohibited.
- Seoul is rejected for Saudi staging/production. Mumbai is the primary engineering candidate and Frankfurt the fallback; [environment gates](ENVIRONMENTS.md#saudi-production-region-suitability) must pass before a production project is provisioned or approved.
- CLI 2.116.0 is installed at `C:\dev\tools\bin` on the current machine but is not yet logged in or linked; the owner performs `supabase login` and `supabase link --project-ref <dev-project-ref>` before S06.
- No Docker or local stack is used (ADR-0006); pgTAP runs through `runtests()` over a SQL connection and lint through `supabase db lint --linked`.
- Do not use the development project for destructive experimentation outside the governed `db reset --linked` replay.
