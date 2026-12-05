# Environment and release strategy

Status: Accepted in S03; amended by [ADR-0006](adr/0006-docker-free-database-workflow.md) on 2026-09-02 (Docker-free database workflow)
Accepted: 2026-09-01

## Tiers

| Tier | Purpose and data | Supabase placement | Mutation policy |
|---|---|---|---|
| `development` | Verification database for schema sessions and the shared integration sandbox; disposable test accounts and synthetic content only; no production user data | Existing `AZM` project `<dev-project-ref>` in Seoul (`ap-northeast-2`), permanently classified non-production | Only committed migration files, applied through `supabase db push` as `postgres`. Governed sessions hold standing owner authorization to run `supabase db reset --linked` after verifying the linked ref (ADR-0006). No Dashboard or ad hoc DDL. |
| `staging` | Release-candidate integration, QA, auth/deep-link and migration rehearsal with production-like configuration; no production user data | New dedicated project, separate secrets and storage; use the same specific region selected for production | CI or nominated release owner applies the exact commit already verified in development. Remote seed is allowed only when reviewed and synthetic. |
| `production` | Real users and operational data | New dedicated project, separate credentials, backups, monitoring and release protection | Manual approval plus protected CI/release-owner migration. Never reset, seed or use as an experiment. |

Developer machines and CI run no database engine: no Docker and no local Supabase stack (ADR-0006). The Supabase CLI acts on the linked development project, and the Supabase MCP connection provides read-only inspection, advisors and SQL test execution. Flutter sessions build against `contracts/` fixtures until integration sessions point the app at development.

Supabase recommends distinct staging and production projects and migration-based promotion. AZM follows that model without the example's permanent `develop` branch: protected `main` is the only release source, consistent with repository governance. Optional per-PR Supabase branches are deferred until cost and operational need justify them.

## Promotion contract

One immutable migration set advances in this order:

1. On a session branch, verify that the linked ref is `<dev-project-ref>`, apply the pending migration set to development with `supabase db push`, prove the full chain from an empty database with `supabase db reset --linked --include-seed`, then run the SQL test suite, `supabase db lint --linked` and the Security and Performance advisors.
2. Merge the two-commit governed session result to protected `main`. Unmerged worktrees never become an environment dependency.
3. After the merge, the coordinator confirms that `supabase migration list --linked` for development equals the migration files on `main`; a mismatch is drift and stops promotion.
4. Against `staging`, preview and apply the identical `main` commit/migration set; complete release-candidate integration and rollback/forward-fix rehearsal.
5. After manual approval, preview the production target and apply that same migration set through the protected production job. Record the deployed Git commit and migration versions.

Schema changes through Dashboard or ad hoc remote DDL are prohibited. `db pull` is drift recovery, not a normal authoring workflow. A remote failure is corrected with a new reviewed forward migration; already-applied migrations are never edited. Because development is shared, schema sessions run one at a time: a session checks that no other session is active before `db push` or `db reset --linked`.

Each remote tier has separate project refs, database passwords, publishable keys, `service_role` keys, auth redirect allowlists, SMTP/provider credentials, storage and monitoring. Secrets live only in the relevant environment's secret store or the owner's OS keyring. A command must fail before mutation when its resolved project ref does not match the intended tier.

## Saudi production-region suitability

The current [Supabase region list](https://supabase.com/docs/guides/platform/regions) has no Saudi Arabia or Middle East region. Region choice controls primary data location and latency; it is not by itself proof of regulatory compliance. Therefore:

- Seoul (`ap-northeast-2`) is rejected for staging and production. The existing Seoul project remains development-only.
- Mumbai (`ap-south-1`) is the primary engineering candidate because it is the geographically closest currently listed specific region to Saudi users.
- Frankfurt (`eu-central-1`) is the fallback comparison candidate. A general region is not acceptable because it does not guarantee a specific data location.
- Staging and production must use the same selected specific region so performance and migration rehearsal are representative.

No production project may be created or approved until all region gates have recorded evidence:

1. Comparative mobile-network measurements from at least Riyadh and Jeddah record P50/P95 latency and error rate for representative Auth, Data API/RPC and private-media flows in Mumbai; compare Frankfurt if the product performance budget is not met.
2. The accountable product owner accepts the measured user experience against a written performance budget.
3. Legal/privacy review accepts the Saudi PDPL cross-border transfer basis, Supabase DPA/subprocessors, retention/backups and the selected jurisdiction. This is an external legal gate, not an engineering assertion of compliance.
4. Operations confirms plan availability, backups/PITR, recovery objectives, monitoring and support expectations for the chosen region.

This gate does not block S04 schema/security design or development-project implementation. It blocks provisioning and release of production, and it must be resolved before external beta.

## Data API defaults and migration ownership

Supabase's [28 April 2026 breaking change](https://github.com/orgs/supabase/discussions/45329) makes automatic exposure of new `public` tables project- and rollout-dependent, with explicit grants becoming the safe baseline. AZM will not branch behavior on that default:

- every app-object migration declares the minimum `anon`, `authenticated` and server-side privileges explicitly;
- the same migration enables RLS and installs the required policies, but grants and RLS remain separately reviewed controls;
- revoking default privileges affects future objects only, so existing-object grants are inventoried in every remote tier;
- a missing grant is expected to return permission denied and must not trigger a broad grant workaround.

S04 owns the detailed object/grant/RLS matrix and threat review. S06 owns the migration implementation and the clean-replay proof on the development project.
