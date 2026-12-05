# Architecture decision records

ADRs capture one consequential decision with context, alternatives, outcome, and consequences. Statuses are `Proposed`, `Accepted`, `Superseded`, or `Rejected`.

Current proposals:

- [ADR-0001](0001-modular-monolith-monorepo.md): modular monolith in one repository.
- [ADR-0002](0002-supabase-access-boundaries.md): direct RLS vs RPC vs Edge Function.
- [ADR-0003](0003-immutable-content-releases.md): immutable published content releases.
- [ADR-0004](0004-active-workout-recovery.md): online-first with local active-workout recovery.
- [ADR-0005](0005-free-mvp-entitlement-ready.md): free MVP with provider-neutral future entitlements.
- [ADR-0006](0006-docker-free-database-workflow.md): Docker-free database workflow verified on the development project.
- [ADR-0007](0007-metrics-time-range.md): a time range for the progress metrics (**Accepted**, owner, 2026-09-09 — Option A, no range for the MVP).
- [ADR-0008](0008-guest-and-google-sign-in.md): guest first workout (anonymous sign-in), Google Sign-In and deferred email confirmation (**Accepted 2026-10-20**, DS0, 2026-10-16 — records owner decision D-029; legal review gates its consent-order section).
- [ADR-0010](0010-account-deletion-and-retention.md): in-app account deletion with full cascade and no retained consent record (**Accepted 2026-10-22** by the coordinator under the owner's delegation — D-039; legal review may require a forward fix).
- [ADR-0009](0009-freemium-founders-membership.md): freemium with a founders' membership, amending ADR-0005 (**Accepted 2026-10-20**, DS0, 2026-10-16 — records owner decision D-030; price testing blocked on D-009).

S03 reviewed and accepted ADR-0001 to ADR-0005 before implementation depended on them; ADR-0006 was accepted by the owner on 2026-09-02. ADR-0007 was accepted by the owner on 2026-09-09 (Option A: no time-range selector for the MVP); S18 had raised the question rather than deciding it, because UI-14's time-range selector needs a `metrics.v1.md` version bump and the choice turned on a product question.

ADR-0008 and ADR-0009 were written by DS0 on 2026-10-16 from the owner's answers of that day (D-029, D-030). The product owner accepted both on 2026-10-20; ADR-0008 §5 stays open for the legal reviewer, and ADR-0005 is amended by ADR-0009 from that date.

Cross-module proposals that need review before implementation are RFCs, indexed in [`../rfc/`](../rfc/README.md). Currently proposed: [RFC-0001](../rfc/RFC-0001-content-schema-v2.md) (content schema v2). Accepted: [RFC-0002](../rfc/RFC-0002-local-reminders.md) (local workout reminders, D-032), [RFC-0003](../rfc/RFC-0003-free-workout.md) (free workout outside a programme, D-036) and [RFC-0004](../rfc/RFC-0004-session-feedback-and-adaptation.md) (session feedback and difficulty adaptation, D-035), all 2026-10-20.
