# ADR-0006: Docker-free database workflow on the development project

- Status: Accepted
- Date: 2026-09-02
- Owners: product owner (decision); data/backend owner (execution)

## Context

The S03 environment strategy assumed a Docker-backed local Supabase stack per worktree for clean migration resets and pgTAP tests. The owner decided on 2026-09-02 that Docker is not used for this project, on developer machines or anywhere else. The project already has the Supabase CLI 2.116.0, an authenticated Supabase MCP connection to the development project `<dev-project-ref>` (Seoul, development-only, empty: zero application tables and zero migrations on 2026-09-02, `pgtap 1.3.3` available, Security Advisor lints `0028`/`0029` present for `public.rls_auto_enable()`), and the accepted S04 design that requires a clean-replay proof of the corrective baseline migration and multi-identity RLS tests before staging exists.

Supabase CLI commands that act on a linked remote project do not need Docker: `db push`, `db reset --linked`, `db lint --linked`, `migration list --linked`, `config push`. Commands that need the local stack or a helper container do: `start`, `db reset` (local), `db diff`, `test db` (runs `pg_prove` in a container).

## Decision

1. No Docker or other container runtime is required or used for AZM: not on developer machines, not in sessions, not in CI. The `local` Supabase tier in [Environments](../ENVIRONMENTS.md) is retired; the tiers are `development`, `staging` and `production`.
2. The development project `<dev-project-ref>` is the verification database for schema work. Governed sessions hold standing owner authorization to run `supabase db push` and `supabase db reset --linked` against it, provided the linked ref is verified as `<dev-project-ref>` immediately before each mutating command and the project holds synthetic data only.
3. Migrations are applied only from committed files under `backend/supabase/migrations/` through `supabase db push`, which runs as `postgres`. The Supabase MCP connection is used for read-only inspection, advisors and executing test SQL; it is not used for ad hoc DDL. Dashboard and ad hoc remote DDL remain prohibited.
4. pgTAP tests are functions in a `tests` schema kept under `backend/supabase/tests/` and executed with `runtests()` through a SQL connection: the MCP `execute_sql` tool during agent sessions, or the Node runner `backend/supabase/tests/run.mjs` (package `pg`, connection string from the environment) for humans and CI. The `tests` schema exists only on development and never inside a migration.
5. The clean-replay gate is `supabase db reset --linked --include-seed`, which replays the whole migration chain from an empty development database and reloads the synthetic seed, followed by the full test run, `db lint --linked` and the advisors. The corrective baseline migration is additionally proven on the real drift objects the first time it is pushed.
6. Staging and production rules are unchanged: the same migration set is promoted from `main`; production is never reset or seeded.
7. CI database checks target development only on pushes to `main`, never concurrently with a session, using repository secrets; they stay `NOT_RUN` until a GitHub remote exists.

## Alternatives considered

- Docker Desktop with the local stack (S03 baseline): rejected by the owner and absent from the current machine.
- Supabase Branching for ephemeral databases: viable later; deferred for cost and plan reasons as recorded in Environments.
- Plain local PostgreSQL without Supabase roles: rejected because it cannot test Storage policies, PostgREST status mapping or `auth.uid()` faithfully.

## Consequences

- Positive: no local infrastructure; verification runs on the managed platform itself, including Security Advisor lints and PostgREST behaviour.
- Negative: one shared development database, so schema sessions run one at a time; verification needs network access; every reset erases development data, which is synthetic only. `db diff` and `supabase test db` are unavailable; drift is checked with `migration list --linked`, `db lint --linked` and catalog snapshot queries.
- Operational: the owner logs in and links the CLI once (`supabase login`, `supabase link --project-ref <dev-project-ref>`); the database password and access token stay in the OS keyring or the owner's environment, never in Git, handoffs or agent output. Agents never handle the password.
- Reversal: a later ADR may add a container runtime or Branching; migration files and tests are unaffected by that choice.

## Evidence and review

- Owner decision recorded on 2026-09-02 and mapped to D-016 in `docs/product/OPEN_DECISIONS.md`.
- Supabase CLI reference: `db reset --linked` executes a SQL script that identifies and drops user-created entities in the remote database; `test db` runs `pg_prove` in a container and is therefore not used.
- Development project state read through MCP on 2026-09-02: `ACTIVE_HEALTHY`, PostgreSQL 17.6.1, zero migrations, `pgtap` available, lints `0028`/`0029` present.
- Reviewers: data/backend owner and QA/security/release owner accept S06 evidence produced under this workflow.
