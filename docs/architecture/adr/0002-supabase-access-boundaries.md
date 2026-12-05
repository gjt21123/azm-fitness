# ADR-0002: Supabase access boundaries

- Status: Accepted
- Proposed: 2026-08-31
- Accepted: 2026-09-01 (S03)
- Note: S03 clarified explicit Data API privileges and privileged-function controls.

## Context

Direct client access is fast but fragile for multi-write workflows or secrets. Routing everything through Edge Functions would recreate a server layer unnecessarily.

## Decision

- Use direct queries for simple operations fully protected by RLS.
- Use PostgreSQL RPCs for atomic, validated, idempotent database workflows.
- Use Edge Functions only for third-party secrets/network calls, webhooks, or privileged operations.
- Never expose `service_role` to Flutter.
- A direct Data API operation also requires an explicit least-privilege object `GRANT`. Grants control object reachability; RLS independently controls row access. Neither substitutes for the other.
- Every exposed table migration owns its grants, `ENABLE ROW LEVEL SECURITY`, policies and allow/deny tests together. Do not rely on project default privileges or an auto-RLS event trigger.
- Privileged helpers remain in a non-exposed schema. Any justified `SECURITY DEFINER` function must have a fixed safe `search_path`, fully qualified references, restricted `EXECUTE`, and dedicated authorization tests.

## Consequences

RLS, privilege and pgTAP tests are part of feature completion. A missing Data API grant is a closed-access configuration failure, not evidence that an RLS policy is wrong. Workout start/complete workflows are RPC candidates. Every Edge Function needs an explicit reason and trust boundary.
