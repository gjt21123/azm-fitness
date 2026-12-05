# RFC-0005: PDPL data-subject rights: consent withdrawal and data export

- Status: **Accepted** (coordinator, 2026-10-22, under the owner's delegation; every recommended answer Q-1..Q-12; D-042; legal review still open)
- Proposed: 2026-10-22 (DOC3)
- Author/owner: DOC3 docs session. The product owner is accountable.
- Reviewers:
  - backend/data owner: the new table, the three RPCs, the `has_required_consents` change, P-005 and the
    tests in §I.2;
  - frontend owner: the Settings → Privacy surfaces, the re-consent sheet, the local wipe and the file share;
  - external legal reviewer (PDPL): §A.3, §C and every question marked *legal* in §H;
  - the owner accepts.
- Deadline: before sessions `SB3a` (backend) and `SB3b` (client) proposed in §I.3 start, and before any
  beta with real users (S19-F09 is listed with the beta blockers' legal review).
- Affected sessions/modules:
  - `user_consents` and `private.has_required_consents`, the consent gates of `enroll_in_program`,
    `start_workout` and `start_free_workout`;
  - `contracts/backend/{rpc-account,data-access,error-codes}.v1.md` and a new
    `contracts/backend/data-export.v1.md`;
  - the frontend Settings → Privacy screen (SET-11), SET-10 (reset progress, today deferred), SET-12 links,
    the mock backend and the local wipe;
  - `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,THREAT_MODEL,SECURITY_AND_PRIVACY}.md` and
    `release/privacy-notice-delta.md` (at implementation, not here).
  - It builds on ADR-0010 / D-039 (account deletion), ADR-0008 §5 (consent order), D-041 (18+) and
    RFC-0004 §E.3 (feedback "appears in any future data export").

**This document is an engineering proposal, not legal advice.** Every reading of the PDPL below is the
author's reading of the official texts cited in §A.3; the external legal review decides.

## Problem and non-goals

Sections A–J are referred to as §A..§J. The template's sections map onto them: problem (A), impact
(below), proposed design (B rights, C withdrawal, D export, E UI), security and privacy (F), contracts
(G), alternatives (in place and under *Alternatives*), open questions (H), rollout and tests (I),
decision (J).

### A. Problem

#### A.1 Evidence (S19-F09)

The S19 audit (`docs/architecture/audits/S19-security-privacy-audit.md`, finding S19-F09, medium) found:

- account deletion is complete (ADR-0010, `delete_my_account`, SB2);
- nothing smaller exists:
  - `user_consents` is insert-only: `grant select` and `grant insert (user_id, legal_document_version_id)`,
    no update or delete grant, no policy for either (`20260902190004_identity.sql:221-226`);
  - no way to see or download one's data; the client reads its own rows screen by screen only;
  - no correction path beyond the profile fields;
- so a user who wants to stop one processing purpose, or to obtain a copy, has one option: delete
  everything.

`SECURITY_AND_PRIVACY.md`'s security release gate already says "account deletion/export path is tested if
promised by product policy". This RFC makes the promise explicit and designs the path.

#### A.2 Non-goals

- **No change to account deletion.** ADR-0010 / D-039 stand: full cascade, no retained consent record,
  no deletion ledger. This RFC reuses it as the answer to three of the four withdrawals (§C.2).
- **No email or support-ticket delivery of exports.** The file is produced in the app and shared by the
  user through the system share sheet. The operator runbook `docs/runbooks/ACCOUNT_DELETION_REQUESTS.md`
  stays the only email path, for deletion only (§H Q-8).
- **No new consent kind and no new legal document in the MVP.** The four kinds stay `terms`, `privacy`,
  `health_notice` and `age_eligibility`. What `health_notice` covers is clarified in the legal text being
  written under S19-F04 (§C.1, Q-1).
- **No restriction-of-processing state** ("keep my account, freeze everything") beyond what §C gives
  (§H Q-4).
- **No portability transfer to another controller** (a direct controller-to-controller channel). The
  export is a file the user owns.
- **No operator access to exports.** The server does not keep an export after the call returns.
- **Users aged 16–17** are out of scope: D-041 admits 18+ only, so the guardian provisions of the
  Implementing Regulations (Art. 3) do not apply at launch.

#### A.3 The rights in scope under the PDPL

Sources read on 2026-10-22:

- **The Personal Data Protection Law** (Royal Decree M/19 of 9/2/1443H, amended by Royal Decree M/148 of
  5/9/1444H), SDAIA's official English translation:
  `https://sdaia.gov.sa/en/SDAIA/about/Documents/Personal%20Data%20English%20V2-23April2023-%20Reviewed-.pdf`.
  The direct fetch of the PDF was refused by the host from this cloud session ("Request Rejected"), so
  Article 4 below is taken from law-firm reproductions of that translation (Akin Gump and Mondaq, 2023),
  not from the PDF itself. The legal reviewer checks the wording against the PDF.
- **The Implementing Regulations of the PDPL** (Arabic official text on SDAIA's National Data Governance
  Platform), `https://dgp.sdaia.gov.sa/wps/portal/pdp/knowledgecenter/details/PDPL2`, the same link
  `SECURITY_AND_PRIVACY.md` already names. Fetched and read in Arabic on 2026-10-22. The English
  glosses below are this RFC's own renderings, not an official translation.

| Right | Source | What it asks of AZM (author's reading) | MVP answer |
|---|---|---|---|
| To be informed | PDPL Art. 4(1); Regs Art. 4 (before or at collection: identity and contact of the controller, legal basis and purpose, retention, the rights and **how to withdraw consent**) | The privacy notice says what each consent covers, how to withdraw it and how to export | The notice text (S19-F04, `release/privacy-notice-delta.md`) gains the §C.2 table and the Settings path. No code. |
| Access | PDPL Art. 4(2); Regs Art. 5 («يكون لصاحب البيانات الشخصية حق الوصول إلى بياناته الشخصية المتوافرة لدى جهة التحكم») | The user can see what AZM holds | Mostly already met in-app (profile, history, progress). The export (§D) is the complete answer. |
| Obtain a copy | PDPL Art. 4(3) ("in a readable and clear format"); Regs Art. 6 («بصيغة مقروءة وواضحة»; a **commonly used electronic format**; the copy must not reveal another person's data or harm others' rights such as intellectual property) | A machine-readable copy plus something a person can read; no other user's data; AZM's own content need not be copied | §D: a JSON file plus a readable summary, built on demand, shared by the user |
| Correction | PDPL Art. 4(4) (correct, complete or update); Regs Art. 7 (the user may ask for processing to be restricted while accuracy is checked; supporting documents are destroyed after the check; recipients are told) | A way to fix inaccurate data | Profile, goals, equipment, language, units and timezone are already editable in-app. Email: through the existing Auth flows. Training records: not editable; the user can destroy them (§B.3, Q-5). No recipient exists (D-009: no third party). |
| Destruction | PDPL Art. 4(5), "without prejudice to" Art. 18; Regs Art. 8 (destroy on the user's request, when no longer needed, **when consent was the only basis and is withdrawn**, or when processing is unlawful; all copies, backups included, subject to the law) | Destruction on request, and as the consequence of a withdrawal where consent was the only basis | Whole account: SET-12 (exists). Training and body records only: §B.3 (new, the SET-10 frame). Backups: Supabase's platform retention, named in the notice (ADR-0010 §5). |
| Withdraw consent | Regs Art. 12 («لصاحب البيانات الشخصية العدول عن موافقته على معالجة بياناته الشخصية في أي وقت»; withdrawal procedures set **before** consent is asked and «مماثلة أو أكثر سهولةً», similar to or easier than giving it; processing stops «دون تأخير غير مبرر»; earlier processing stays lawful; recipients are told; other legal bases are unaffected) | A withdrawal path per consent, in the app, no harder than the onboarding checkbox; processing stops at once | §C: per-kind effects; an in-app path for each kind; `health_notice` without deleting the account |
| Process and timing | Regs Art. 3 (answer within **30 days**, extendable by 30 with notice and reasons; **verify the requester's identity**; a request repeated without justification or needing disproportionate effort may be declined with reasons; requests are documented) | Self-service is immediate and the session is the identity check; a per-user limit is lawful if it is reasoned | §D.5 rate limit with a stated reason; §F.2 identity |

The PDPL also treats **health data** as sensitive data with stricter handling (ADR-0008 §5 (d) and
RFC-0004 §E.1 left the classification of workout logs to the legal review). This RFC does not settle
that question; it designs withdrawal so that it works under either answer (§C.1).

## User and system impact

- **Users** can, from Settings → Privacy & your data:
  - download a copy of everything AZM's server holds about them, as a file they share themselves;
  - stop AZM recording their training (withdraw the health notice), which also destroys their training
    and body records, and keep their account, plan preferences and Premium access;
  - delete their training history without withdrawing anything (reset progress);
  - see which documents they accepted and when;
  - learn that withdrawing the terms, the privacy notice or the age confirmation means deleting the
    account, with one tap to SET-12.
- **The operator** gets no new view of anyone's data. No export is stored server-side.
- **System:** one new table `public.user_consent_changes`, one private rate-limit table, three new
  `security definer` RPCs (`change_consent`, `delete_training_history`, `export_my_data`; P-005 goes from
  nine to twelve), one private helper shared by two of them, the consent check made withdrawal-aware, one
  extra consent gate on `start_workout`, contract bumps in §G, and no change to published content.

## Proposed design

### B. The rights, one by one

#### B.1 Access and copy

The export in §D. The in-app screens remain the everyday access path; the export is the complete one.

#### B.2 Correction

| Data | Correction path today | Change |
|---|---|---|
| `profiles` (display name, locale, timezone, units, level, training days, duration) | Settings and onboarding edits (`profiles_update_own`) | none |
| `user_goals`, `user_equipment` | delete and insert own (existing grants) | none |
| email, password | Supabase Auth (`auth-email.v1.md`); the account screen | none; a missing email-change UI is a client gap, not a schema gap (Q-5) |
| `user_consents` | evidence, never corrected; a wrong acceptance is withdrawn (§C) | — |
| workout sessions, set logs, feedback, adjustments | none: written only through the runtime RPCs, immutable after completion | none in the MVP; the user may destroy them (§B.3); per-session deletion is a later option (Q-5) |
| `body_measurements` | update/delete own (permanent users) | none |
| `user_entitlement_grants` | trusted writes only | none; a wrong grant is a support matter |

#### B.3 Destruction short of deleting the account (reset progress)

A new RPC, `public.delete_training_history(p_confirm text)`, destroys the caller's **training and body
records** and nothing else:

- `program_enrollments` (cascading `program_enrollment_adjustments` and the programme's
  `workout_sessions`);
- free `workout_sessions` (no enrolment), cascading `session_exercises`, `set_logs` and
  `session_feedback`;
- `body_measurements`.

It keeps `profiles`, goals, equipment, consents and their changes, and entitlement grants. Metrics are
views over those rows, so totals, weekly goal, programme progress and the streak become empty.

- **Confirmation token** `DELETE_TRAINING_HISTORY`, the same pattern as `delete_my_account`; any other
  value raises `INVALID_ARGUMENT` (`field: p_confirm`) and deletes nothing.
- **An active session is destroyed too.** The calling client has already wiped its local copy (§E.4). A
  second device replaying writes for it receives `SESSION_NOT_FOUND`, which the runtime contract already
  defines as not retryable.
- **Idempotent by nature:** a retry deletes nothing more and returns zero counts.
- **Response:** `{"deleted": {"enrollments": n, "sessions": n, "body_measurements": n}}`, counts only.
- **No ledger** (ADR-0010 §5): nothing records that a reset happened.
- Its body is `private.destroy_training_records(p_user uuid)`, also called by `change_consent` (§C.4).
- It answers the deferred Figma frame **SET-10 "Reset Progress Confirmation"** (`85:108`, gap G-05: "no
  bulk-delete RPC"). Q-6 asks the owner to un-defer it.

### C. Consent withdrawal

#### C.1 What each consent covers

The four documents are placeholders today (S19-F04). The real texts are being written. This RFC proposes
the purpose each one must state, so that a withdrawal has a defined effect. The legal reviewer confirms
each row (Q-1, Q-2).

| Kind | What it is | Proposed basis and purpose (legal confirms) |
|---|---|---|
| `terms` | The terms of use: the contract to use AZM | Contract, not consent in the PDPL sense. Covers the account and the service itself. |
| `privacy` | Acknowledgement of the privacy notice; consent to the core processing the notice lists (account identifiers, preferences, content access, entitlements) | Core processing without which no account can exist. |
| `health_notice` | The health and safety notice **and** consent to record training and body data: workout sessions, set logs, feel/quit feedback, plan adjustments, body measurements | **Explicit consent** for the one purpose that may be health data (ADR-0008 §5 (d)). This is the separable purpose. |
| `age_eligibility` | A self-attestation of a fact: "I am 18 or older" (D-041) | Not a consent to processing. An eligibility condition. |

Rationale for attaching training records to `health_notice` rather than adding a fifth kind: the
document is already required before the first workout (ADR-0008 §5), it is the one about the body, and
no schema change is needed to give it the meaning. If the legal review classifies workout logs as health
data, the PDPL's explicit-consent rule for sensitive data is met by this control. If it does not, the
design still holds: withdrawal stops a purpose the user can live without. A separate kind
(`training_records`) is the alternative (§*Alternatives*), and it costs an enum value, a fifth onboarding
control and a migration of existing users.

#### C.2 What withdrawing each one does

| Kind | Possible without deleting the account? | What it stops | How it is recorded |
|---|---|---|---|
| `terms` | **No.** Withdrawing the contract ends the service. | Everything. | It **is** account deletion: SET-12, `delete_my_account`. Nothing is kept (ADR-0010 / D-039). |
| `privacy` | **No** (Q-2). Without the core processing there is no account to keep. | Everything. | Account deletion, as above. |
| `age_eligibility` | **No.** A user who is not 18+ may not use AZM (D-041). | Everything. | Account deletion, as above. The withdrawal row explains why ("If you are under 18, …"). |
| `health_notice` | **Yes.** | New training and body records: the server refuses `enroll_in_program`, `start_workout` and `start_free_workout` (`ONBOARDING_INCOMPLETE`, `missing: ["consents"]`); existing records are destroyed in the same transaction (§C.4) because consent was their only basis (Regs Art. 8). Browsing the catalog, the profile, reminders on the device and Premium access continue. | An append-only `withdrawn` row in `user_consent_changes` (§C.3); the original `user_consents` row stays. |

Withdrawal through deletion is as easy as giving consent: one Settings row, one confirmation, one call
(Regs Art. 12: similar or easier). No withdrawal is ever queued offline (§E.3).

#### C.3 Recording: an append-only change row, not a status column

Options:

| Option | For | Against |
|---|---|---|
| (a) a `withdrawn_at` column on `user_consents` | one table; simple reads | breaks "consents are versioned evidence, not a mutable boolean" (`SECURITY_AND_PRIVACY.md`); a second acceptance of the same version is impossible without clearing the column (history lost) or changing the `(user_id, legal_document_version_id)` key the onboarding upsert relies on (`data-access.v1.md`, `on_conflict=user_id,legal_document_version_id`) |
| (b) delete the consent row on withdrawal | no new object | destroys the evidence that processing before the withdrawal was lawful (Regs Art. 12); needs a delete grant on consents |
| **(c) an append-only `user_consent_changes` table** | history kept while the account exists; `user_consents` and its contract untouched; re-acceptance of the same version is one more row | one more table and a "latest change" read |

**Recommended: (c).** Logical schema (SB3a writes the migration):

```sql
create type public.consent_change_kind as enum ('withdrawn', 'renewed');

create table public.user_consent_changes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  consent_id uuid not null references public.user_consents (id) on delete cascade,
  client_change_id uuid not null,
  sequence_number integer not null check (sequence_number >= 1),
  change public.consent_change_kind not null,
  changed_at timestamptz not null default now(),
  constraint user_consent_changes_client_key unique (user_id, client_change_id),
  constraint user_consent_changes_sequence_key unique (consent_id, sequence_number)
);
create index user_consent_changes_user_idx on public.user_consent_changes (user_id);
```

- **A grant is in force** when its version is current and it has no change row, or its highest
  `sequence_number` row is `renewed`. A grant starts in force, so every existing user is unaffected.
- **Transitions:** `withdrawn` only from in force; `renewed` only from withdrawn. The RPC locks the
  `user_consents` row (`for update`, as owner) before reading the latest sequence, so two devices
  serialise, the same technique as `adjust_program_difficulty` (FB1-D07).
- **RLS and grants:** `enable row level security`; `select` own rows only
  (`user_id = (select auth.uid())`); **no** insert, update or delete grant for any Data API role. Writes
  go only through `change_consent`. `anon` has nothing.
- **History:** every change is kept **while the account exists**: it is the evidence that processing
  before the withdrawal was lawful and that it stopped. It cascades away with the account, the guest
  cleanup and the consent row, which is exactly ADR-0010 / D-039: nothing survives deletion. The rows hold
  no free text, no device or IP data, only ids, the kind and the time.
- **`private.has_required_consents(p_user)`** and the identical query in `private.validate_profile()` are
  redefined to require an **in-force** grant per kind. `validate_profile` only checks consents on first
  completion, so profile edits keep working after a withdrawal.
- **`start_workout` gains the consent gate** `enroll_in_program` and `start_free_workout` already have
  (`has_required_consents`, `ONBOARDING_INCOMPLETE`, `missing: ["consents"]`), placed after the
  idempotent-replay step so that a replay of a session the server already holds is still answered. After
  a withdrawal there is no enrolment left, so this is defence in depth, but it makes the rule local to
  each start RPC.

#### C.4 The write: `change_consent`

`public.change_consent(p_client_change_id uuid, p_document_kind public.legal_document_kind, p_change public.consent_change_kind, p_confirm text default null) returns jsonb`,
`security definer`, `search_path = ''`, executable by `authenticated` only (guests included).

Ordered behaviour:

1. `auth.uid()` null, or no `auth.users` row → `AUTH_REQUIRED`.
2. Any required argument null → `INVALID_ARGUMENT` (`field`).
3. **Replay:** a row with `(user_id, p_client_change_id)` exists → if its kind and change match, return
   it with `created: false`; otherwise `IDEMPOTENCY_PAYLOAD_MISMATCH`.
4. `p_document_kind` other than `health_notice` → `CONSENT_STATE_INVALID` (`reason: not_withdrawable`).
   The client never sends one; the three others go through `delete_my_account`.
5. **Withdrawn:**
   - `p_confirm` must equal `WITHDRAW_HEALTH_NOTICE`, otherwise `INVALID_ARGUMENT` (`field: p_confirm`);
   - every in-force grant of the kind (any locale or version) gets a `withdrawn` row; none in force →
     `CONSENT_STATE_INVALID` (`reason: not_in_force`);
   - `private.destroy_training_records(v_user)` runs in the same transaction (§B.3);
   - returns `{"change_id", "client_change_id", "document_kind", "change": "withdrawn", "changed_at", "created": true, "deleted": {…counts…}}`.
6. **Renewed** (no `p_confirm`):
   - finds the caller's grant of the kind's **current** version for the caller's profile locale, falling
     back to any current locale;
   - no such grant → inserts it into `user_consents` (the same row the onboarding insert writes; the
     consent trigger still checks it is current), in force, and returns `created: true`;
   - a grant that is withdrawn → appends `renewed`;
   - a grant already in force → returns `created: false` with no write, so a double tap is harmless.

One RPC serves both directions so that the table has a single writer and P-005 grows by one, not two.

#### C.5 What the client does around it

- **Withdraw:** Settings → Privacy & your data → "Stop recording my training" → an explanation sheet
  (what stops, what is destroyed, what stays, that an export can be taken first, with a button to it) →
  confirm → `change_consent(…, 'withdrawn', 'WITHDRAW_HEALTH_NOTICE')` → the local wipe (§E.4) → success
  state.
- **Re-accept:** a start or enrol answered `ONBOARDING_INCOMPLETE` with `missing: ["consents"]` while the
  profile is complete opens a **re-consent sheet**: the health notice summary, the full-text link, an
  unticked checkbox and "Accept and continue" → `change_consent(…, 'renewed')` → the original action is
  retried once. Declining leaves the user in the catalog. Settings shows a "Resume recording" row with
  the same sheet.

### D. The data export

#### D.1 Where it is built: a server RPC

`public.export_my_data(p_client_request_id uuid) returns jsonb`, `security definer`,
`search_path = ''`, executable by `authenticated` only (guests included), `stable` reads plus one
private rate-limit write (so `volatile`).

Why on the server, not assembled by the client from PostgREST reads: one source of truth per schema
version; a single consistent snapshot (one statement); a **structural completeness test** (§I.2 `T-191`)
that fails the build when a migration adds a user-owned table the export forgets; one round trip. Why
`security definer` rather than the `security invoker` S19 suggested: a real per-user rate limit needs a
write the caller cannot reset, and the export needs three `auth.users` columns the caller cannot read
through PostgREST. The cost is that the function re-implements ownership, which is mitigated by every
query being predicated on `v_user` and by the cross-user negatives `T-192`/`T-193` (§F.1). The invoker
alternative is recorded under *Alternatives*.

#### D.2 Scope: every user-owned table

The foreign-key closure from `auth.users` over `public`/`private` is twelve tables today (`T-184`,
ACCESS_MATRIX). This RFC adds two (`user_consent_changes`, `private.data_export_requests`).

| Section | Source (migration) | Included | Excluded |
|---|---|---|---|
| `account` | `auth.users` (GoTrue) | `id`, `email`, `is_anonymous`, `created_at`, `last_sign_in_at`; the identity **provider names** from `auth.identities` (for example `google`) | password hash, refresh tokens, sessions, MFA factors, `raw_app_meta_data`, provider tokens, `auth.audit_log_entries` (§F.3) |
| `profile` | `profiles` (`20260902190004`) | every column | — |
| `goals`, `equipment` | `user_goals`, `user_equipment` (`…190004`) | the reference `key` and its translated name in the export locale, `created_at` | — |
| `consents` | `user_consents` joined to `legal_document_versions` (`…190004`), with `user_consent_changes` (new) | per grant: kind, locale, `version_label`, `content_sha256`, `accepted_at`, in force or not, and every change (kind, time) | the documents' text (a link or `source_url` instead) |
| `body_measurements` | `body_measurements` (`…190004`; guests never have rows, `20261021090001`) | every column in canonical units (kg, m, %) | — |
| `entitlements` | `user_entitlement_grants` joined to `entitlement_definitions` (`…190005`, `20261021120001`) | entitlement `key`, `source_type`, `valid_from`, `valid_until`, `revoked_at`, `revoke_reason` | **`source_reference`**: it may later hold a store purchase token (ADR-0009), which is a credential-like value |
| `enrollments` | `program_enrollments` (`…190008`) with nested `program_enrollment_adjustments` (`20261021210001`) | every column; the programme `key` and title in the export locale | programme content |
| `workout_sessions` | `workout_sessions` (`…190008`, nullable plan columns since `20261021180001`) with nested `session_exercises`, `set_logs` and `session_feedback` (`20261021210001`) | every column of each; the workout and exercise titles in the export locale; `prescription` (the snapshot of what the user was asked to do) | exercise instructions, media, coaching cues and other catalog content (Regs Art. 6: AZM's intellectual property; not the user's data) |
| `export_requests` | `private.data_export_requests` (new, §D.5) | the timestamps of the caller's requests in the window | — |

- **No other user's data** can appear: every table is filtered by the caller, and nothing in AZM links
  two users (no social features, no shared objects).
- **Device-local data** (reminders `azm.reminders.v1`, the active-workout document, flags) is not on the
  server. The client appends a clearly labelled `device` section to the **summary only** (§D.3), so the
  user sees it, but the JSON stays "what AZM's server holds".
- **The export locale** is the profile locale; the client may pass the UI locale instead (Q-7 keeps it
  simple: profile locale).

#### D.3 Format: JSON plus a readable summary

- **Machine-readable:** UTF-8 JSON, `format: "azm-data-export"`, `format_version: 1`,
  `generated_at` (UTC), `user_id`, then the sections in §D.2. Timestamps are ISO 8601 UTC; units are the
  canonical kg, metres and seconds, with the unit in the key (`load_kg`, `duration_seconds`). The exact
  shape and an example are fixed in `contracts/backend/data-export.v1.md` (new, backend-owned, frontend
  reviewed).
- **Human-readable:** the client renders a **summary** from the same JSON on the device, in the UI
  language: a static HTML file (`dir="rtl" lang="ar"` or `ltr`/`en`, no scripts, inline CSS, a strict
  CSP meta tag) with counts, the profile, the consents table and the workout history as a table. HTML is
  chosen because every phone and computer opens it and it renders Arabic RTL correctly without bundling
  a PDF engine. Localized strings come from the ARB files, so the server stays locale-neutral apart from
  the content titles.
- **Files:** `azm-data-<yyyy-mm-dd>.json` and `azm-data-<yyyy-mm-dd>.html`, shared together.

#### D.4 Delivery: a file the app shares

1. The user taps "Download my data" → a sheet explains what is included, what is not, and that **anyone
   the file is shared with can read it**.
2. The client calls `export_my_data(<new uuid>)` (online only).
3. It writes both files to the app's **cache** directory (`path_provider`), never external storage.
4. It opens the system share sheet (`share_plus` `shareXFiles`), so the user chooses the destination
   (Files, Drive, a messenger of their choice). AZM sends no email and uploads nothing.
5. The files are deleted when the share sheet returns and, as a backstop, on the next app start.

Two new client dependencies (`path_provider`, `share_plus`, both Flutter-team/Flutter Community,
BSD-3-Clause) need the frontend owner's review (Q-9).

#### D.5 Size and rate limits

- **Size estimate:** one completed workout ≈ 1 session + ~8 session exercises (with a ~1 KB prescription
  snapshot each) + ~25 set logs ≈ 15 KB of JSON. A year of daily training ≈ 5.5 MB; three years ≈ 16 MB.
- **Cap:** the function raises `PAYLOAD_TOO_LARGE` (`details.limit_bytes`) above **20 MB** of JSON text
  (`octet_length(payload::text)`), which no MVP user approaches. Above it, a later version paginates by
  section (`p_sections`, additive); the support path handles the exception meanwhile.
- **Timeout:** the call runs under the `authenticated` role's statement timeout. Every read uses an
  existing `user_id` index (`workout_sessions_user_started_idx`, `set_logs_session_idx`, …). SB3a
  measures a seeded 1 000-session user on development and records the time.
- **Rate limit:** **3 exports per rolling 24 hours per user**, in
  `private.data_export_requests(user_id uuid references auth.users on delete cascade, client_request_id uuid, requested_at timestamptz, primary key (user_id, client_request_id))`.
  - A replay of the same `p_client_request_id` within the window rebuilds the export without using a
    slot (a retry after a dropped connection is free).
  - A fourth request raises `RATE_LIMITED` (`PT429`, `details.retry_after_seconds`).
  - The function deletes the caller's rows older than 24 hours on every call. A daily pg_cron job,
    `azm_purge_export_requests`, deletes everyone's rows older than 24 hours, so the table never holds
    more than a day of request times.
  - The limit is the reasoned refusal of repeated requests that Regs Art. 3 allows: the copy already
    reflects every change, and each export is a heavy read. The message says when the next one is
    possible.
- **Implementation note (SB3c, 2026-10-22; no design change):** SB3a measured the 1 000-session export
  above the timeout (SB3a-F01), so `p_sections` was added as this section foresaw, together with a
  `p_after_session_id` cursor that pages `workout_sessions` 100 at a time; every call of one export
  reuses its request id, so the rate limit still counts exports. A call without `p_sections` is
  unchanged. See `contracts/backend/data-export.v1.md` 1.1.0 and DATA_MODEL "SB3c implementation notes".
  Q-1's "withdrawal stops body data" is also enforced on direct `body_measurements` writes (SB3a-F02).

### E. The UI (Settings → Privacy & your data)

No Figma frame exists for these rows. SET-11 "Privacy & Terms" (`85:124`) is the closest node; SET-10
"Reset Progress Confirmation" (`85:108`) covers §B.3. **The design gate (AGENTS.md definition of ready):**
SB3b starts only with an approved functional wireframe. This section is that proposal, for the owner's
approval at acceptance (Q-10).

#### E.1 Screen structure

The existing SET-11 screen (`PrivacyTermsScreen`, route `/profile/privacy`) becomes **"Privacy & your
data" / «الخصوصية وبياناتك»** with three groups:

1. **Documents** (as today): terms, privacy, health notice, each opening its summary sheet; each row now
   shows its status from the consent read: "Accepted 22 Oct 2026" or "Withdrawn 23 Oct 2026".
2. **Your data:**
   - "Download my data" / «تنزيل بياناتي» → §D.4;
   - "Delete my training history" / «حذف سجل تمارينك» → the SET-10 confirmation → §B.3;
3. **Your consents:**
   - "Stop recording my training" / «إيقاف تسجيل تمارينك» (or "Resume recording" / «استئناف التسجيل» when
     withdrawn) → §C.5;
   - "Withdraw the terms, the privacy notice or the age confirmation" / «سحب الموافقة على الشروط أو
     الخصوصية أو تأكيد العمر» → a sheet that says this means deleting the account, with "Go to delete
     account" → SET-12.

The Arabic strings above are proposals for the copy review (L10N1 glossary, D-022 voice) and the legal
review; SB3b finalises them.

#### E.2 States (every surface)

| Surface | Loading | Empty | Error | Success | Offline |
|---|---|---|---|---|---|
| Consent status rows | skeleton row | — (a signed-in user always has grants) | the row shows no date and "Couldn't load" with retry | dates shown | cached statuses with an offline note |
| Export | progress sheet "Preparing your file…" (cancellable; the call is idempotent) | a new user still gets a file with empty sections | `RATE_LIMITED` → "You can download again in {hours} h"; `PAYLOAD_TOO_LARGE` → the support line; network/server → retry | the share sheet; a "File ready" fallback if the user dismisses it | row disabled with "Connect to the internet to download your data" |
| Withdraw health notice | button spinner | — | `CONSENT_STATE_INVALID not_in_force` → refresh to "Resume recording"; others → retry | "Recording stopped. Your training history was deleted." | disabled with the connect message; nothing queued |
| Delete training history | button spinner | nothing to delete → still succeeds with zero counts | retry | "Your training history was deleted." | disabled, nothing queued |
| Re-consent sheet | button spinner | — | retry; declining closes | the original start/enrol continues | disabled with the connect message |

All new keys are added as **one contiguous block with the prefix `dataRights`** at the end of
`app_en.arb` and `app_ar.arb`. Every surface is checked in Arabic RTL and English LTR, at 100 % and 200 %
text scale, with semantics labels on the rows and the destructive buttons in the action colour.

#### E.3 Offline

Nothing in §E is queued. A withdrawal or destruction must take effect on the server when the user sees
"done", and an export needs the server. The rows are disabled offline with an explanation, as SET-12 is
(ADR-0010 §4).

#### E.4 Local wipe after a withdrawal or a reset

The same subset of SB2's wipe that concerns training: the active-workout document and its pending sync
queue, `azm.feedback_suggestion.v1`, cached history and progress, and the reminder document's
completed-workout count and last-completed date (`azm.reminders.v1` keeps the schedule itself, which is
not training data). The in-app review flag (D-034) stays. The wipe runs **after** the server confirms.

## Security, privacy and abuse

### F. Controls

#### F.1 Authorisation

- All three RPCs are `security definer`, owner `postgres`, `search_path = ''`, every object
  schema-qualified, `revoke all … from public, anon`, `grant execute … to authenticated`, `auth.uid()`
  checked first, **every** read and write predicated on the caller (`user_id = v_user`, or the session's
  `user_id = v_user` for child rows). This is the existing RPC checklist (S06-D06, P-005).
- `export_my_data` is read-mostly but returns another person's data if a single predicate is wrong.
  Mitigations: a test where user B owns a row in every table and A's export must contain none of B's ids
  (`T-192`), and the structural test that every user-owned table is covered (`T-191`).
- `user_consent_changes` has no write grant; `private.data_export_requests` has no grant at all.

#### F.2 Identity

The signed-in session is the identity check of Regs Art. 3: the same check that already lets PostgREST
read every one of these rows. No re-authentication is added in the MVP (Q-3). S19-F11
(`secure_password_change`, MFA) remains the hardening path for a stolen session.

#### F.3 What the export does not contain, and why

- Auth secrets and sessions: credentials, never personal data the user needs.
- `auth.audit_log_entries` and platform (API/Auth/Postgres) logs: operator-side, platform retention, named
  in the notice (ADR-0010 §5, S19-F14). A user who asks for them is answered by support within 30 days
  (Regs Art. 3); the runbook gains that step at SB3a (Q-8).
- Catalog content: AZM's intellectual property (Regs Art. 6).
- `source_reference` on grants (§D.2).

#### F.4 Abuse

- **Export:** 3 per 24 h per user; 20 MB cap; one statement. A guest farm gains nothing: each guest only
  exports its own near-empty data, and guest sign-ups are limited per IP (ADR-0008).
- **Change and reset:** bounded by the state machine (a withdrawn grant cannot be withdrawn again) and by
  the destruction being idempotent. Repeated withdraw/renew cycles cost one row each; SB3a adds a cap of
  20 changes per user per 24 h (`RATE_LIMITED`) so the table cannot be grown without bound.
- **Shared file:** the file leaves AZM's control at the share sheet. The explanation sheet says so; the
  cache copy is deleted (§D.4).
- **Logging:** the client never logs the payload; `debugPrint` stays gated (S19-F20).

#### F.5 Threat-model rows (added by SB3a)

- TM-new-1: cross-user disclosure through the export (mitigated by F.1).
- TM-new-2: a stolen session exports everything (accepted residual risk, F.2; same exposure as PostgREST).
- TM-new-3: a withdrawal that does not stop processing (mitigated by the in-force check in every start
  RPC and `T-194`).

## Data, contracts and compatibility

### G. Contract versions

| Contract | From → to | Change |
|---|---|---|
| `rpc-account.v1.md` | 1.0.0 → **1.1.0** | New `change_consent`, `delete_training_history` and `export_my_data` sections with their tokens, responses, errors and idempotency. `delete_my_account` unchanged. |
| `data-access.v1.md` | 1.2.4 → **1.3.0** | New `user_consent_changes` read (own rows; ordered by `consent_id, sequence_number`); the consent status read (`user_consents` embedding `legal_document_versions` and `user_consent_changes`). The onboarding consent insert is unchanged. |
| `error-codes.v1.md` | 1.4.0 → **1.5.0** | New `CONSENT_STATE_INVALID` (`PT422`, `reason`: `not_withdrawable`, `not_in_force`, `version_not_current`) and `RATE_LIMITED` (`PT429`, `retry_after_seconds`, client kind `validation`, not retried automatically). `start_workout` added as a raiser of `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`). `PAYLOAD_TOO_LARGE`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH` and `AUTH_REQUIRED` gain the new RPCs. |
| `data-export.v1.md` (new) | — → **1.0.0** | The export format (§D.3), backend-owned, frontend-reviewed. Adding a section or key is minor; renaming or removing one is major. |
| `rpc-workout-runtime.v1.md` | 1.2.1 → **1.3.0** | `start_workout` gains the consent check after the replay step, a new raise of an existing code (minor). |
| `metrics.v1.md` | 1.1.0, unchanged | Views read whatever rows exist. |

- **Older clients:** a client that never calls the new RPCs sees no change while its consents are in
  force. A client that predates SB3b and meets a withdrawn consent (withdrawn from another, newer
  install) gets `ONBOARDING_INCOMPLETE` with `missing: ["consents"]` on start, a code the client already
  maps to a localized message (`error-codes.v1.md` requires every code to be mapped). No client is released before S21, so no released client exists.
- **ADR-0010 interaction:** account deletion cascades `user_consent_changes` and
  `private.data_export_requests` like every other user-owned row; `T-184`'s closure grows from twelve to
  fourteen tables, and its runbook read-back (`ACCOUNT_DELETION_REQUESTS.md`, 17 rows) gains two.
- **RFC-0004 §E.3:** feedback and adjustments appear in the export beside their session and enrolment,
  as promised.
- **Guest cleanup (ADR-0008):** unchanged; a guest with a withdrawn consent is still cleaned up after 30
  idle days.

## Alternatives

- **A fifth consent kind `training_records`** instead of giving `health_notice` the meaning (§C.1). More
  precise, but needs an enum value, a fifth onboarding control, new legal text and a backfill decision for
  existing users. Recommended only if the legal review says the health notice cannot carry an explicit
  consent (Q-1).
- **A `withdrawn_at` status column, or deleting the consent row** (§C.3): rejected for losing history or
  breaking the onboarding upsert's key.
- **Client-assembled export** from PostgREST reads: no backend work and no new privilege, but no snapshot,
  no completeness test, many round trips with pagination, and the client would have to track every schema
  change. Rejected.
- **`security invoker` export** (S19's suggestion): the safest against a missed predicate, but the caller
  can neither be rate-limited (any state it can write, it can reset) nor read `auth.users`. Rejected in
  favour of definer plus `T-191`/`T-192`. If the technical lead prefers invoker, the export drops the rate
  limit and the `account` section, and the client adds `email` from its own session.
- **An Edge Function** that builds the file and returns a signed Storage URL: would allow ZIP and PDF on
  the server, but introduces the project's first Edge Function and deployment pipeline, a user-media
  bucket (S04-D14 says none exists) and a stored copy of the export. Rejected for the MVP.
- **Emailing the export:** rejected (brief and D-013: no custom SMTP; an email copy would outlive the
  request in third-party mailboxes).
- **Only full deletion** (status quo): the legal question S19 raised; Regs Art. 12 reads as requiring
  withdrawal "at any time" and Art. 6 a copy, neither of which deletion provides.

## Open questions

### H. Open questions for the owner and legal (with recommended answers)

| # | Question | For | Recommended answer |
|---|---|---|---|
| Q-1 | May the `health_notice` document carry the explicit consent to record training and body data, so that withdrawing it stops and destroys those records? | legal, owner | **Yes.** It is already required before the first workout and is the document about the body; no schema change. If legal says no, add a fifth kind (*Alternatives*). |
| Q-2 | Can withdrawal of `privacy` (and `terms`, `age_eligibility`) be answered by account deletion only? | legal | **Yes.** Those cover the core processing and eligibility; without them no account can lawfully exist. The notice says so before consent is asked (Regs Art. 12's "set procedures before consent"). |
| Q-3 | Re-authenticate (password or Google) before an export? | owner | **No** for the MVP. The session already reads the same rows; revisit with S19-F11 (MFA, `secure_password_change`). |
| Q-4 | Is a "restrict processing" state (keep the account, freeze everything) needed? | legal | **No.** Regs Art. 7's restriction is tied to a correction dispute, which the MVP handles by support; editable fields need none. |
| Q-5 | Correction of training records? | owner, legal | **Not in the MVP.** Profile and preferences are editable; training records can be destroyed. A per-session "remove from history" is a later small RPC if users ask. An email-change screen is a client follow-up. |
| Q-6 | Un-defer SET-10 "Reset Progress" (`85:108`) as `delete_training_history`? | owner | **Yes.** It is the same private function the withdrawal needs; it gives destruction short of deletion. |
| Q-7 | Export locale and format: profile locale; JSON + HTML summary? | owner | **Yes.** HTML renders Arabic RTL everywhere without a PDF engine; JSON is the commonly used electronic format of Regs Art. 6. |
| Q-8 | Requests outside the app (email) for an export or for platform logs? | owner, legal | **Support only, within 30 days**, by a step added to `ACCOUNT_DELETION_REQUESTS.md` (same identity check). The in-app path is the default. |
| Q-9 | Accept the `path_provider` and `share_plus` dependencies? | frontend owner | **Yes.** Both are standard, permissive (BSD-3-Clause) and add no permission; `share_plus` uses a `FileProvider` for the cache file. |
| Q-10 | Approve §E as the functional wireframe for SB3b (no Figma node)? | owner | **Yes**, with the copy marked for L10N and legal review. |
| Q-11 | Rate limits: 3 exports and 20 consent changes per user per 24 h; 20 MB cap? | owner, backend owner | **Yes.** All are configurable constants in the migration; change them by a forward migration. |
| Q-12 | Keep withdrawal/renewal history while the account exists? | legal | **Yes**, minimal (ids, kind, time); it proves the lawfulness of earlier processing (Regs Art. 12) and goes with the account (D-039). |

The technical lead also decides: P-005 at twelve `security definer` RPCs (§D.1, *Alternatives*); one
`change_consent` for both directions versus two RPCs.

## Rollout, migration and rollback/forward fix

### I. Migration, tests and follow-up sessions

#### I.1 Forward-only migration outline (`SB3a`; ADR-0006, never editing an applied migration)

1. Enum `consent_change_kind`; table `public.user_consent_changes` with keys, index, RLS, the select-own
   policy and `select` only for `authenticated`.
2. `private.consent_in_force(p_consent_id uuid)` (stable) and the redefined
   `private.has_required_consents(uuid)`; `private.validate_profile()` redefined to use it (body otherwise
   identical).
3. `private.destroy_training_records(p_user uuid) returns jsonb` (counts), not executable by any client
   role.
4. `public.change_consent(...)`, `public.delete_training_history(text)`, `public.export_my_data(uuid)`:
   definer, `search_path = ''`, owner `postgres`, `revoke … from public, anon`, `grant execute … to authenticated`.
5. `private.data_export_requests` (no grant) and the `azm_purge_export_requests` pg_cron job (named, so a
   replay replaces it).
6. `start_workout` redefined with only the consent gate added (after the replay step).
7. The revoke sweep over `private` (S06-D06); P-005's expected list updated to twelve; `T-184`'s closure
   to fourteen tables.

**Rollback is a forward fix.**

- To stop withdrawal: the client hides the row (a build flag); `change_consent` can be revoked from
  `authenticated` by a corrective migration. Rows already written stay valid.
- To undo the in-force semantics: redefine `has_required_consents` to ignore changes (one function).
- To stop exports: revoke `execute` on `export_my_data`.
- Destroyed records cannot be restored by design; that is the purpose of the right. The confirmation
  token and sheet are the safeguard.

#### I.2 Test and observability plan: pgTAP (ids `T-190`+, positive and negative)

The highest existing id is `T-189` (SB2).

| Id | Proves |
|---|---|
| `T-190` | `user_consent_changes` privileges: `authenticated` selects own rows only; no insert/update/delete for `authenticated` or `anon`; `anon` has no select; RLS enabled. |
| `T-191` | **Export completeness:** the FK closure from `auth.users` (as in `T-184`) minus `private.data_export_requests` equals the set of tables `export_my_data` reads (a fixed list asserted against the catalog). Adding a user-owned table without exporting it fails this test. |
| `T-192` | **Export, cross-user negative:** A and B each own a row in every user-owned table; A's export contains every one of A's ids and none of B's (a text search for each B id); B's grant `source_reference` and `auth` secrets never appear. |
| `T-193` | Export, positive: section shapes, canonical units, nested set logs and feedback, a guest export (no body data), `anon` → `42501`, `authenticated` without a subject → `AUTH_REQUIRED`. |
| `T-194` | Withdraw `health_notice`: a `withdrawn` row; training and body rows destroyed (counts returned); profile, goals, equipment, consents and grants unchanged; then `enroll_in_program`, `start_workout` and `start_free_workout` each answer `ONBOARDING_INCOMPLETE` `["consents"]`; metrics views empty; B's rows untouched. |
| `T-195` | `change_consent` negatives: `terms`/`privacy`/`age_eligibility` → `CONSENT_STATE_INVALID not_withdrawable`; withdraw twice → `not_in_force`; wrong or null token → `INVALID_ARGUMENT p_confirm`; a replay → `created: false`; same id with another change → `IDEMPOTENCY_PAYLOAD_MISMATCH`; the 21st change in 24 h → `RATE_LIMITED`. |
| `T-196` | Renewal: of the same current version → `renewed` row and starts work again; after a version change → a new `user_consents` row of the current version; already in force → no write; a superseded-only grant never counts as in force. |
| `T-197` | `delete_training_history`: destroys exactly the §B.3 set including an active session; zero counts on retry; wrong token → nothing deleted; B untouched. |
| `T-198` | Export rate limit: three requests succeed, the fourth → `RATE_LIMITED` with `retry_after_seconds`; a replayed request id does not use a slot; rows older than 24 h are purged by the call and by the job. |
| `T-199` | Cascades: deleting the account (`T-071`/`T-185` extended), the consent row, or a guest by `delete_idle_guests()` removes its changes and export requests; no orphan. |
| `T-200` | The three RPCs' `prosecdef`, `proconfig` (`search_path=""`) and ACL; `P-005` = twelve. |

Client tests (SB3b): widget tests for every state in §E.2 in AR and EN; a test that the offline rows send
nothing; a test that the wipe (§E.4) clears exactly its keys and leaves the reminder schedule; a summary
rendering test from a contract fixture (RTL and LTR); a mock backend that implements the three RPCs from
the contract; an integration test (export → share sheet opened; withdraw → re-consent on start), written
and compiled, run on a device in the batched round.

Observability: none added (D-009). The operator can count `user_consent_changes` rows by kind in
`private` SQL for the notice's statistics, never per person outside support.

#### I.3 Bounded follow-up sessions

**SB3a (backend).** Recommended Claude Opus / high. Local (database).

- **Depends on:** this RFC `Accepted` with Q-1, Q-2, Q-6 and Q-11 answered; SEC2 merged if it touches the
  same pgTAP files (one writer at a time).
- **Allowed paths:**
  - `backend/supabase/migrations/<new>`
  - `backend/supabase/tests/**`
  - `contracts/backend/{rpc-account,data-access,error-codes,rpc-workout-runtime}.v1.md`
  - `contracts/backend/data-export.v1.md` (new)
  - `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,THREAT_MODEL,SECURITY_AND_PRIVACY}.md`
  - `docs/runbooks/ACCOUNT_DELETION_REQUESTS.md` (the two new read-back rows; the email export step, Q-8)
  - `docs/handoffs/**`, `docs/STATUS.md`
- **Acceptance criteria:**
  - §I.1 applied with `supabase db push`; two `db reset --linked --yes` replays give an identical
    snapshot digest; `db lint --linked` clean;
  - the full pgTAP suite passes, including `T-190`..`T-200`, the updated `P-005` and `T-184`;
  - the advisors show only the expected `0029` warnings for the three new RPCs;
  - every contract example executed over PostgREST with synthetic users (deleted afterwards), including
    an export of a seeded 1 000-session user with its size and time recorded;
  - the project is left clean.

**SB3b (client).** Recommended Claude Sonnet / high. Cloud for code and goldens; device steps in the
batched round.

- **Depends on:** SB3a's contracts accepted (it may run on the mock before SB3a merges); SEC1 merged
  (both touch onboarding consent handling and the sign-out wipe); Q-9 and Q-10 answered.
- **Allowed paths:**
  - `frontend/lib/features/profile/**`
  - `frontend/lib/features/{workout,programs}/**` (the re-consent sheet on start/enrol only)
  - `frontend/lib/core/backend/**`, `frontend/lib/core/mocks/**`
  - `frontend/lib/app/router/**` (only if a route is added)
  - `frontend/lib/app/l10n/app_{en,ar}.arb` (one `dataRights` block at the end of each) and the
    generated l10n
  - `frontend/pubspec.yaml`, `frontend/pubspec.lock` (`path_provider`, `share_plus`)
  - `frontend/test/**`, `frontend/integration_test/**`
  - `docs/design/UI_CONTRACT.md` (the SET-10 and SET-11 rows)
  - `docs/handoffs/**`, `docs/STATUS.md`
- **Acceptance criteria:**
  - every surface and state in §E.2 in AR and EN, goldens at 100 % and 200 % inspected by eye;
  - offline sends nothing; the wipe in §E.4 runs only after the server confirms;
  - the export files land in the cache directory only and are deleted after sharing and at the next
    start;
  - the summary renders RTL and LTR from the contract fixture and contains no script;
  - the re-consent sheet appears on `ONBOARDING_INCOMPLETE ["consents"]` with a complete profile and
    retries the original action once;
  - `flutter analyze`, `dart format`, `flutter test` clean; the integration test written and compiled,
    device run in the batched round.

**Docs follow-up (owner/legal, no session):** the privacy notice gains §C.2's table, the export and the
reset (`release/privacy-notice-delta.md`), and S21's Data Safety answers mention "users can request that
data be deleted" (already) and the in-app export.

## Decision (§J)

**Proposed.** Gating conditions for acceptance:

- the owner (or the coordinator under delegation) answers Q-1..Q-12, with Q-1, Q-2, Q-4, Q-8 and Q-12
  confirmed by, or explicitly left to, the external legal review;
- the backend and frontend owners review §C.3, §C.4, §D and §G;
- the owner approves §E as the functional wireframe (Q-10).

On acceptance, the coordinator adds the RFC index row in `docs/architecture/rfc/README.md`, records the
decision as the next D-number, and opens rows SB3a and SB3b in `docs/delivery/SESSIONS.md` (replacing the
single SB3 placeholder named in STATUS item 88).

**Decision (2026-10-22): Accepted** by the coordinator under the owner's delegation, with the **recommended answer to every question Q-1..Q-12** and the technical-lead choices as proposed (one `change_consent` RPC for both directions). Recorded as D-042. The external legal review may change Q-1, Q-2, Q-4, Q-8 and Q-12; each change is a forward fix. Implementation: SB3a (backend, local) then SB3b (client, cloud).
