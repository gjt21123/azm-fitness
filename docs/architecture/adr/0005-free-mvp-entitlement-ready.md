# ADR-0005: Free MVP with entitlement-ready access

- Status: Accepted; **amended by ADR-0009 (accepted 2026-10-20)**: content is no longer all free, and the entitlement mapping is no longer empty once SE1 lands. The provider-neutral entitlement boundary stands.
- Proposed: 2026-08-31
- Accepted: 2026-09-01 (S03)
- Note: S03 clarified the provider-neutral trust boundary and kept payments out of MVP.

## Context

The product owner requires a free MVP while preserving a clean path to future Free/Premium subscriptions. Payments, IAP and store integrations must not expand MVP scope.

## Decision

- All MVP content is free.
- Define provider-neutral entitlement identities and trusted user grants.
- Keep access requirements in an explicit relation outside immutable content releases; no requirement means free and each release may require at most one entitlement.
- Flutter may read effective access but never grant, revoke or validate paid access.
- Trusted grants carry a stable source reference so retries are idempotent.
- Billing customers, subscriptions, receipts, webhooks and store SDKs are deferred to a separate RFC.
- Entitlement definitions are provider-neutral. Provider customer/subscription identifiers and raw receipts do not become entitlement identity or client-writable authorization state.
- S04 defines the minimum schema and RLS boundary only; no payment provider, purchase workflow or paid catalog mapping enters MVP.

## Alternatives considered

- Add complete billing schema now: rejected because no provider/store flow is selected and it expands MVP/security scope.
- Add only an `is_premium` boolean to profiles: rejected because it is difficult to audit, expire and scope safely.
- Ignore monetization entirely: rejected because content access would later require invasive policy changes.

## Consequences

- The initial schema contains a small provider-neutral entitlement boundary.
- A future verified billing integration can issue/revoke grants without changing content identity.
- RLS and tests must prove users cannot self-upgrade.
- Changing commercial access policy does not mutate a published workout/program release, but it may affect access. The MVP mapping stays empty; a future monetization RFC must define effective dates and grandfathering before any requirement is added or changed.
- Compound `ANY`/`ALL` entitlement rules require a new RFC rather than ambiguous policy logic.
