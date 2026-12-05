# ADR-0010: In-app account deletion and what is kept afterwards

- Status: **Accepted** (coordinator, 2026-10-22, under the owner's delegation of the same day: "do what you think is right"; reversible). Records decision **D-039**. The external legal review (PDPL) remains open and may require a forward fix (see Consequences).
- Date: 2026-10-22
- Owners: product owner (delegated to the coordinator); backend/data owner and frontend owner (review at SB2); external legal reviewer (retention)
- Resolves: the open owner question in row SB2 and in `THREAT_MODEL.md` TM-26 ("legal decision on consent retention pending")
- Implemented by: session `SB2` in `docs/delivery/SESSIONS.md`

## Context

D-024 (owner, 2026-09-10) makes an **in-app** account-deletion path a release prerequisite: Apple App
Review Guideline 5.1.1(v) and Google Play's account-deletion policy both require it for an app that
creates accounts. SD2b shipped only an informational SET-12 screen pointing at email support. Row SB2
was blocked on one owner question: are the user's consents retained after deletion (PDPL), which
decides between a full cascade and anonymisation that keeps the consent record?

Facts that shape the answer:

- Every user-owned table references `auth.users` with `on delete cascade` (TM-26, `T-071`), including
  `user_consents`, profiles and onboarding answers, enrolments, workout sessions and set logs,
  `session_feedback` and `program_enrollment_adjustments` (FB1), `user_entitlement_grants` (SE1).
- The PDPL's principles (purpose limitation, data minimisation, destruction once the purpose ends
  unless a law requires retention) favour keeping nothing that identifies a person after they asked to
  leave. No Saudi law known to the project requires a fitness app to keep a consent record after the
  account and all processing it covered are gone. This is not legal advice; the external review decides.
- Guests (ADR-0008) are already deleted automatically after 30 idle days by
  `private.delete_idle_guests()`, which deletes `auth.users` rows as `postgres` (SA1b/SA1c), so a
  database-side delete of `auth.users` is a proven mechanism on this project.
- There is no billing yet (ADR-0009 §4); store purchases, when they exist, live with Apple/Google.

## Decision

1. **Full deletion, no retained consent record.** Deleting an account deletes its `auth.users` row,
   and the existing cascades remove every user-owned row, the consents included. Nothing that
   identifies the person (user id, email, a hash of either) is kept in application tables.
2. **Mechanism:** one new `security definer` RPC, `public.delete_my_account(p_confirm text)`,
   `search_path = ''`, executable by `authenticated` only (guests included), which deletes
   `auth.users where id = auth.uid()` after checking `p_confirm` equals the fixed confirmation token
   the contract defines. `P-005` rises by one. It is idempotent from the client's view: a retry after
   success fails with `AUTH_REQUIRED` because the session no longer resolves, and the client treats
   that as done. SB2 may choose an Edge Function instead only if the RPC cannot delete `auth.users`
   on the hosted project; it records the reason.
3. **Storage:** if any bucket holds user-owned objects, SB2 deletes them first (the Storage API, not a
   SQL delete) or proves that none exist; it records which.
4. **Client (SET-12):** an explanation of what is deleted and that it cannot be undone, a typed or
   explicit confirmation, the call, then a full local wipe: local session documents, pending sync
   queues, reminders cancelled and their store deleted (SR6's sign-out path), review/offer flags,
   cached data; then the app returns to its first-launch state. Offline: the button is disabled with
   a "connect to delete" message; nothing is queued.
5. **Operational record:** no per-person deletion ledger. Supabase's own Auth audit log and Postgres
   logs keep their platform retention; the privacy notice says so.
6. **Store-side halves stay with S21:** the public web deletion link and the Play Console Data Safety
   answers (D-024).

## Alternatives considered

- **Anonymise and keep a consent ledger** (pseudonymous id, document version, timestamp). It proves
  past consent in a dispute, but a pseudonymous id is still personal data under the PDPL, and the
  processing the consent covered no longer exists. Not chosen for the MVP; it is the forward fix if
  the legal review requires it.
- **Soft delete** (a `deleted_at` flag, data kept). Rejected: it is not deletion under either store
  policy or the PDPL.
- **Email-only deletion** (status quo). Rejected by D-024: both stores require an in-app path.

## Consequences

- Positive: the simplest and most privacy-protective option; it reuses the proven cascades and the
  proven `auth.users` delete; no new table.
- Negative: after deletion the project cannot show that this person once accepted a given document
  version. If the legal review requires that, a forward migration adds a minimal pseudonymous consent
  ledger written by `delete_my_account` before the delete (a one-session change).
- Founders' grants disappear with the account; a person who signs up again is a new account and is
  judged by the founders' window like anyone else (ADR-0009 §2, D-037).
- Billing (a later session) must handle a deleted account whose store subscription is still active:
  the store keeps billing until the user cancels there; the billing RFC addresses it.
- Reversal: a forward migration (never editing the applied one).

## Evidence and review

- D-024 (`docs/product/OPEN_DECISIONS.md`) with the two store policy pages read on 2026-09-10.
- TM-26 and `T-071` (cascades); SA1b/SA1c (`private.delete_idle_guests()` deletes `auth.users`).
- Review: backend and frontend owners at SB2's merge gate; the external legal reviewer before
  production (it may trigger the forward fix above).
