# ADR-0001: Modular monolith in a monorepo

- Status: Accepted
- Proposed: 2026-08-31
- Accepted: 2026-09-01 (S03)

## Context

AZM needs a fast iOS/Android MVP, parallel frontend/backend work, and a path to scale without premature distributed systems.

## Decision

Use one repository with `frontend/` Flutter and `backend/` Supabase. Deploy one mobile application and one Supabase project per environment. Keep feature and data boundaries explicit inside the monolith.

The accepted remote environments are separate development, staging and production Supabase projects. Local development remains per-worktree and Docker-backed. Promotion details are recorded in [Environment and release strategy](../ENVIRONMENTS.md).

## Alternatives considered

- Separate repositories: increases contract/version coordination before team scale requires it.
- Custom API server: duplicates Auth/data plumbing and delays MVP.
- Microservices: adds deployment, observability, failure, and consistency cost without a proven boundary.

## Consequences

- Frontend/backend can work in parallel through versioned contracts and worktrees.
- PostgreSQL/RLS remains the operational truth.
- Service extraction remains possible later, but must be justified by scale, compliance, or ownership evidence.
