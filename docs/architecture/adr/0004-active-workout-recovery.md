# ADR-0004: Online-first with active-workout recovery

- Status: Accepted
- Proposed: 2026-08-31
- Accepted: 2026-09-01 (S03)

## Context

Home users may lose connectivity or close the app during a workout. Full offline catalog synchronization would expand the MVP substantially.

## Decision

The application is online-first. It persists only the active workout state and unsynced writes locally. Client-generated UUIDs and server uniqueness make retries idempotent. Resume replays the same stable write identities; it does not create a second logical workout or set. Full offline browsing/sync is deferred.

## Consequences

- The core workout is resilient without building a general sync engine.
- UI must expose local/sync-pending/synced/failed states.
- Server-confirmed state wins after a successful idempotent replay; an irreconcilable conflict remains visible and requires an explicit recovery path rather than silent overwrite.
- Conflict, process-death and reconnect recovery behavior requires focused tests before beta.
