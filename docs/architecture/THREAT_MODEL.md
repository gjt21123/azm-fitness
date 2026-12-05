# Threat model

Status: Accepted in S04 for the MVP schema, Data API, RPC and Storage boundary. S06 proves the database controls; S19 re-audits before beta. Amended by the coordinator on 2026-09-07: TM-27's evidence and residual-risk columns only — it cited "S17 accuracy tests" for a property no S17 test exercised (every test profile was `Asia/Riyadh`) and recorded the residual risk as `none`, which was never true. No trust boundary, control or other row changed. Amended by S19 on 2026-10-22, factual corrections only, where the text contradicted the SQL: the scope's RPC count, the content asset, TM-19's mitigation, TM-21's verification and the training-history row of the privacy table ([S19 audit](audits/S19-security-privacy-audit.md), corrections 1–5). No trust boundary or control changed.
Accepted: 2026-09-02
Owner: data/backend owner with QA/security review
Scope: [Data model](DATA_MODEL.md), [Access matrix](ACCESS_MATRIX.md), the twelve `security definer` RPCs (nine before SB3a) in the [enrollment](../../contracts/backend/rpc-program-enrollment.v1.md), [workout runtime](../../contracts/backend/rpc-workout-runtime.v1.md) and [account](../../contracts/backend/rpc-account.v1.md) contracts (six at acceptance; corrected by S19, see [the S19 audit](audits/S19-security-privacy-audit.md)), bucket `exercise-media`, the Studio/import editor path and the migration path. Out of scope: Flutter local storage (S13/S15) except the SR6 local reminders (B6, TM-30..TM-33), auth email delivery (S08), crash reporting (D-009), billing (future RFC).

## Trust boundaries

```text
[Flutter app, publishable key + user JWT]
   |  B1: Data API (PostgREST) direct reads/writes under grants + RLS
   |  B2: RPC calls (security definer, auth.uid() scoped)
   |  B3: Storage signed-URL requests (storage.objects policy)
   v
[Supabase project: PostgreSQL, Auth, Storage]
   ^
   |  B4: postgres role: migrations (CI/release owner), Studio editing, reviewed import job
   |  B5: service_role: server-side only; no MVP consumer
[Operators]

[Flutter app on the device]
   |  B6: device-local OS notification services and other installed apps
   |      (SR6/RFC-0002 local reminders; HC1/RFC-0006 Health Connect writes;
   |      nothing crosses to the server)
[Android AlarmManager / NotificationManager, iOS UNUserNotificationCenter,
 Android Health Connect]
```

Assets: user identity and preferences, consent evidence, workout history and measurements (private), published AZM content and media (proprietary, behind sign-in; since SE1b some programmes and free workouts are Premium, but every non-draft release, its items and its media stay readable by any authenticated session, guests included, and the entitlement is enforced only by `enroll_in_program`, `start_workout` and `start_free_workout` — S19-F15), entitlement state (authorization), schema integrity and history (immutability), secrets (never in the client or Git).

Actors: anonymous caller, authenticated user, second authenticated user, malicious or buggy client build, single trusted editor, CI/release owner, platform.

## Threat register

Mitigation IDs refer to controls in the data model (`S04-Dxx`) and tests in the access matrix (`P-xxx`, `T-xxx`).

| ID | Threat | Boundary | Mitigations | Verified by | Residual risk |
|---|---|---|---|---|---|
| TM-01 | User B reads user A's profile, consents, measurements, sessions or set logs (IDOR) | B1 | owner policies on `user_id` or session ownership; `(select auth.uid())`; no `service_role` in the app | T-001, T-006, T-007, T-020, T-041 | none beyond platform JWT integrity |
| TM-02 | Client forges rows for another user or sets server-stamped columns | B1 | `with check` on `user_id`; column-level grants exclude `id`, `created_at`, `updated_at`, `accepted_at` | T-002, T-005, T-006, P-002 | none |
| TM-03 | Client grants itself Premium or attaches a requirement | B1, B2 | no write grant on `user_entitlement_grants`/`program_release_entitlements`; RPCs re-check `can_access_program_release` at enroll and start; guard trigger on the mapping | T-020, T-021, T-022 | trusted-role misuse (TM-25) |
| TM-04 | Anonymous catalog or media scraping | B1, B3 | zero `anon` grants; storage policy `to authenticated` | T-008, T-060, P-001 | authenticated scraping (TM-13) |
| TM-05 | Draft or retired-but-unreviewed content leaks | B1 | `status <> 'draft'` policies on releases, identities, children and media; storage policy joins the release | T-010, T-011, T-013, T-014, T-060 | retired releases stay readable by design for history |
| TM-06 | Published content edited in place, silently changing enrolled users' programs or history | B4 | `guard_release_transition`/`guard_release_child`; partial unique published index; `release_events` log | T-050, T-051, T-052, T-054 | `postgres` can disable triggers; process control plus review of migrations/Studio use |
| TM-07 | Duplicate sessions or sets after retry or reconnect | B2 | client UUID idempotency keys; replay returns the existing row; all-or-nothing batch; natural slot uniqueness | T-030, T-034, T-037, T-038, T-039 | none |
| TM-08 | Backdated or future-dated history | B2 | 14-day/5-minute start window; `finished_at` and `performed_at` windows; 24-hour session cap (S04-D19) | T-043 | history inside the window is self-reported by design |
| TM-09 | Privilege escalation through a `security definer` function (`search_path` hijack, unintended executor) | B2 | `set search_path = ''`, fully qualified names, owner `postgres`, `revoke from public, anon`, `grant to authenticated`, `auth.uid()` null check first | P-005, T-008 | none |
| TM-10 | Unmanaged `ensure_rls`/`rls_auto_enable` event trigger keeps executing `security definer` code exposed to `anon` | B4 | corrective baseline migration with preconditions and postconditions ([S06 acceptance criteria](S06_ACCEPTANCE_CRITERIA.md)) | P-007, cloud advisor `0028`/`0029` | until applied to development, the drift remains; no remote write before S06 proof |
| TM-11 | Future objects auto-exposed by default privileges | B4 | default-privilege revoke for `postgres` in `public`; explicit grants per migration; per-environment inventory | P-006, P-002 | platform-owned defaults (`supabase_admin`) cannot be changed by migrations; inventory each tier |
| TM-12 | A missing grant is "fixed" by a broad grant or weaker policy | B4 | ADR-0002 rule; review checklist in S06 acceptance; `P-002` exact-match test fails on extras | P-002 | process |
| TM-13 | Authenticated account bulk-extracts the catalog | B1 | PostgREST `max_rows`; Auth signup rate limits; content is free and small; no user data in catalog | S06 config check | accepted for free content behind sign-in |
| TM-14 | Object-ID enumeration through RPC error differences | B2 | not-owned and missing resources return the same `*_NOT_FOUND`; drafts return `RELEASE_NOT_AVAILABLE` | T-033 | none material |
| TM-15 | Listing or reading unpublished or unreferenced media objects | B3 | storage policy tied to released `media_assets`; no list beyond policy rows | T-060, P-008 | none |
| TM-16 | Unsafe object paths, oversized or wrong-type uploads | B3, B4 | `object_path` regex without `..`; bucket MIME/size limits; uploads only by the import job | P-008, S11 import review | none |
| TM-17 | Consent evidence altered or repudiated | B1 | insert-only grant; server-stamped `accepted_at`; FK to the exact version and digest; unique per version | T-005 | retention after deletion is a legal gate |
| TM-18 | Client accepts a superseded document version | B1 | `validate_consent` rejects non-current versions | T-005 | none |
| TM-19 | Onboarding completes without required consents or eligibility attestation | B1 | `validate_profile` requires all four current kinds plus goal/level/days; `enroll_in_program` requires completed onboarding (so `start_workout` does through the enrolment); `start_free_workout` requires the four current consents only (RFC-0003 answer 5) | T-004, T-032 | none |
| TM-20 | Development placeholder media published in staging/production | B4 | `private.environment()` fail-closed guard in publish validation (S04-D15) | T-053; SEC2 seed guard (`AZM_SEED_REFUSED` proven on development 2026-10-22) | `runtime_config` must not be seeded outside local/development; since SEC2 (S19-F18) `seed.sql` refuses unless the Vault development marker exists (`docs/runbooks/ENVIRONMENT_GUARDS.md`), so a reset of staging/production cannot mark it `development`; release checklist |
| TM-21 | `service_role`, database password or provider secrets in the app or Git | all | policy in [Security baseline](SECURITY_AND_PRIVACY.md); CI secret scan; publishable key only in Flutter | CI secret scan: the `gitleaks` job of [`.github/workflows/secrets.yml`](../../.github/workflows/secrets.yml) (CI2, closes S19-F08) on every PR and every push to `main` and `codex/**`, allowlist [`.gitleaks.toml`](../../.gitleaks.toml); CI2's local full-history run (243 commits) found no secret, only the publishable key and the Figma file key, both allowlisted as public; S19's manual pattern search of the tracked tree found none | a secret the default gitleaks rules do not recognise; a secret already pushed to a branch is public even when CI fails, so it is rotated, not only removed |
| TM-22 | PII or health data in error messages and logs | B1, B2 | `RAISE` messages carry only the error code; `DETAIL` carries ids and indexes, never emails, names or measurements; Edge Function logging rules | contract review; S19 | none |
| TM-23 | Oversized RPC payloads or pathological arrays | B2 | 200-set and 50-substitution limits; `PAYLOAD_TOO_LARGE`; typed parameters | T-038 | platform request limits |
| TM-24 | Concurrent double start/double enroll from two devices | B2 | partial unique indexes mapped to `SESSION_ACTIVE_EXISTS`/`ENROLLMENT_ACTIVE_EXISTS` | T-031, T-035 | none |
| TM-25 | Insider: the Studio editor (`postgres`) reads private user data | B4 | single trusted editor; development holds synthetic data only; production Studio access limited to the release owner; future dedicated editor DB role by RFC | organisational | accepted for MVP; revisit in S19 |
| TM-26 | Account deletion leaves orphaned private rows, or keeps identifying data after an in-app deletion | B2, B4 | `on delete cascade` from `auth.users` on every user-owned table; **resolved by D-039 / ADR-0010**: full deletion, consents included, through `delete_my_account` (SB2), which deletes only the caller's own `auth.users` row behind a fixed confirmation token; no user-owned storage objects exist | T-071, T-184..T-189 | the external PDPL review may require a pseudonymous consent ledger (ADR-0010 forward fix); platform Auth/Postgres logs keep their own retention |
| TM-27 | Streak/day metrics drift when a user changes timezone | B2 | `finished_local_date` is stamped once at completion (S04-D16) and never recomputed; `metrics_current_streak()` compares only stamped values | `T-134` (profile moved 11 h east, then 25 h west: the stamped dates and `streak_days` are unchanged) | **Partial.** `metrics_current_streak().as_of_date` and `metrics_weekly_goal.week_start` follow the caller's *current* `profiles.timezone`, so a large eastward move can turn a pending scheduled day into a missed one and break a run with no workout actually missed. A grace day on the break check would close it and is an open product decision (S17-D08). BEP1: the same day rule now stamps `body_measurements.local_date` (server-derived, never client-sent, `T-221`/`T-222`) and drives `metrics_best_streak()`; a stamped measurement day is not recomputed on a later timezone change unless its `measured_at` is edited, like `finished_local_date` |
| TM-43 | A user-entered custom workout name (CW1a, RFC-0008) leaks to another user, breaks rendering, or is overwritten by another user | B2 | Owner-only RLS on `custom_workouts`/`custom_workout_items`; writes only through `save_custom_workout` scoped by `(id, auth.uid())` (a forged id is a mismatch with empty details); `start_custom_workout` links only the caller's own definition; the name is 1–50 characters, trimmed, no control characters (table check and RPC); exported only to its owner; deleted with the account; sent to Health Connect as the session title only when the user enabled that sync (RFC-0006) | `T-239`, `T-240`, `T-242`, `T-243`, `T-247`, `T-252`, `T-253`; live PostgREST run (CW1a evidence) | The client must render the name as plain text (CW1b); the save path joins the S19 rate-limit audit list (no rate limit added) |
| TM-44 | Partial sessions used to fake streak days (BEP2, RFC-0010 §C) | B2 | A session becomes `partial` only with a `completed` set log of its own (skips do not count, Q-2); one counted day per local date; `finished_at` and active time keep their bounds; `complete_workout` refuses a zero-set session (D-057) | `T-287`..`T-289`, `T-310`..`T-312`, `T-337`; mutations m1, m5 | a user can still log one real set and quit; accepted by D-057 as the reference's behaviour with a stricter threshold |
| TM-45 | A stale or retried reset deletes workouts recorded after it (BEP2, RFC-0010 §F) | B2 | `reset_progress` records its cutoff once per request id and deletes only rows created up to it; explicit token; body data, custom workouts and consents untouched; every statement predicated on `auth.uid()` | `T-321`..`T-325`; mutation m3 | the 30-day request row; a retry after 30 days is a new reset |
| TM-46 | A resumption replays another user's or a non-partial session, or injects exercises (BEP2, RFC-0010 §C.4) | B2 | owner predicate (another user's id is `SESSION_NOT_FOUND` without detail); `SESSION_NOT_RESUMABLE` reasons; one resumption per source (unique index); the snapshot is copied from the source, never from the request; no day unlocked until completed | `T-295`..`T-304`; mutation m7 | none known |
| TM-28 | Expired or revoked JWT keeps acting | B1, B2 | platform JWT expiry; client refresh; no long-lived custom tokens | S07/S09 auth tests | platform |
| TM-29 | A client forges a difficulty level or a scaling factor to get unsafe targets, or enables unreviewed scaling (FB1, RFC-0004 §E.3) | B1, B2 | the client sends only a level, clamped to `[-2, 2]` (`ADJUSTMENT_INVALID`); factors and bounds live in `private.prescription_adjustment_rules`, readable and writable by `postgres` only; scaling runs on the server inside `start_workout`; a rule version is usable outside development only after the coach's reviewed approval, otherwise `ADJUSTMENT_UNAVAILABLE` and level-0 snapshots; reps/duration floors and caps; warm-up, cool-down and distance exempt; 10 changes per enrolment per 24 h | T-177, T-178, T-179, T-180, T-181, P-002 | the approval itself is a trusted-role process (TM-25); the start-time comparison uses the client clock (FB1-D12) |
| TM-30 | Another app fires or spoofs AZM's reminder components, or steers navigation with a forged notification payload (the design reference's exported receiver, RFC-0002 §10) | B6 | every receiver AZM or the plugin declares is `android:exported="false"`; no custom broadcast action; the tap payload is one opaque constant that is compared, never parsed, and a tap opens the normal launch route (RFC-0002 answer 10) | `test/features/reminders/release_manifest_test.dart` (source and merged release manifest), `reminders_controller_test.dart` "the tap payload is an opaque constant" | OEM-level interference outside the app |
| TM-31 | Lock-screen or notification-shade disclosure of personal or health data | B6 | static localized title/body only (`reminderNotificationTitle`/`Body`): no name, streak, weight or workout title | `reminders_controller_test.dart` "the notification text carries no personal data", "a language change re-schedules in the chosen language" | the fact that the user has an AZM reminder is visible |
| TM-32 | Over-notification (bug or misconfiguration) harms the user or burns the channel | B6 | 5 reminders, 3 per local day, 56 pending, 28-day horizon, one snooze per occurrence (SR6b), one-tap off, no promotional content | `occurrence_planner_test.dart`, `reminders_controller_test.dart` caps tests | user-chosen volume within the caps |
| TM-33 | A reminder survives sign-out or account deletion on a shared device and reveals activity | B6 | sign-out (and with it account deletion, which ends in sign-out) cancels every AZM id and deletes `azm.reminders.v1` (`app/state/reminder_triggers.dart`) | `reminders_controller_test.dart` "clearAll cancels every AZM id and deletes the key"; device phase CLEAN of `integration_test/sr6_reminders_test.dart` | notifications already delivered stay in the shade |
| TM-34 | Cross-user disclosure through the data export (RFC-0005 TM-new-1) | B2 | `export_my_data` predicates every read on `auth.uid()`; a structural test fails when a user-owned table is not read; no grant source reference, password hash or app metadata is selected | `T-204`, `T-205`, `T-206` | low |
| TM-35 | A stolen session exports everything (RFC-0005 TM-new-2) | B2 | the same exposure as the PostgREST reads the session already allows; 3 exports per 24 h; no server copy | `T-211` | accepted residual risk (RFC-0005 Q-3); S19-F11 (MFA) is the hardening path |
| TM-36 | A consent withdrawal that does not stop processing (RFC-0005 TM-new-3) | B2 | in-force check in `enroll_in_program`, `start_workout`, `start_free_workout` and the profile completion; records destroyed in the same transaction | `T-207`, `T-209` | low; direct `body_measurements` inserts by a permanent user are not consent-gated (SB3a-F02); the client writes none |
| TM-37 | A heavy user's export exceeds the statement timeout | B2 | 20 MB cap; one statement over indexed reads | SB3a measurement | medium: 1 000 sessions × 24 sets took 6–16 s against 8 s (SB3a-F01); pagination by section is the forward fix |
| TM-38 | Another app starts AZM's exported Health Connect rationale entry to inject data or navigate inside AZM (RFC-0006) | B6 | the activity ignores the intent's data and extras, opens one fixed https URL and finishes, starts no Flutter route; the Android 14+ alias requires `START_VIEW_PERMISSION_USAGE`; the library's exported `HealthDataSdkService` accepts only the Health Connect app's uid (HC1-D05) | `hc1_release_manifest_test.dart` (source and merged manifest); code review; device check with a crafted `adb shell am start` (DV3, NOT_RUN in HC1) | another app can open AZM's privacy policy |
| TM-39 | Workouts or body values of one AZM account are written into, or imported from, another person's Health Connect store on a shared phone | B6 | sign-out turns the switch off and clears the outbox, the Changes tokens and the import map (HC2), so a second account starts a fresh first read; only this device's own server-confirmed sessions are written | `hc1_controller_test.dart` (sign-out, no write for the next account); `hc2_controller_test.dart` (sign-out and Disconnect clear tokens and imports) | a user who signs in on someone else's phone and turns sync on |
| TM-40 | Duplicate or contradictory Health Connect records after crashes and retries | B6 | `clientRecordId` + `clientRecordVersion = 1` upsert; one outbox entry per session; serial drain | `HealthConnectRecordsTest` (replay with `FakeHealthConnectClient`); `hc1_controller_test.dart`; device test 05 (DV3) | none known |
| TM-41 | Inaccurate calorie data harms a user who relies on it | B6 | estimate only with a user-entered weight, labelled an estimate in AZM, no default weight, active (not total) record, one function for every surface | `rp3_body_metrics_test.dart`, `hc1_controller_test.dart`; copy review | the estimate's inherent error (RFC-0006 §B.4 rule 2) |
| TM-42 | AZM's Health Connect records outlive the user's intent after account deletion | B6 | unticked removal checkbox in SET-12, SET-10 and the withdrawal, run after the server action and before revoking; revocation; help text with Health Connect's own deletion path | `hc1_widgets_test.dart`, `hc1_controller_test.dart`; device test 10 (DV3) | copies other apps already took (RFC-0006 §F.1) |
| TM-47 | A malicious or buggy app floods Health Connect with weights or heights that AZM then imports (RFC-0006 A1, HC2) | B6 | one value per local day (the latest record of a day); range checks (20–300 kg, 1.0–2.5 m) skip anything else; AZM's typed value of a day always wins over an import; only a number and an instant cross the channel, no free text; reads only while AZM is open, only weight and height, only the default 30-day window | `hc2_controller_test.dart` (day rule, range, origin filter); `HealthConnectBodyTest` | an in-range plausible value from another app the user allowed in Health Connect is imported as theirs |
| TM-48 | Imported values outlive their deletion in the source app (RFC-0006 A1 §E.2, HC2) | B6 | a deletion change for a record id AZM imported clears that day in AZM (device store) and drops it from the import map; a day the user edited in AZM is AZM's and is never cleared | `hc2_controller_test.dart` (deletion change, store that cannot clear); device step (DV3) | an account holder's server row cannot be cleared by one value with data-access 1.5.0 (HC2-F01): the day stays marked imported until a newer import or an edit |

## Idempotency and consistency

| Write | Key | Replay result | Conflict handling |
|---|---|---|---|
| `profiles` upsert | `user_id` | last write wins on permitted columns | none |
| `user_goals`/`user_equipment` | composite PK | duplicate insert is a unique violation; client uses `resolution=ignore-duplicates` | none |
| `user_consents` | `(user_id, legal_document_version_id)` | duplicate ignored | superseded version rejected |
| `body_measurements` | `(user_id, client_measurement_id)` | upsert | none |
| `enroll_in_program` | `(user_id, client_enrollment_id)` | returns the existing enrollment, `created = false` | different release with same key: `IDEMPOTENCY_PAYLOAD_MISMATCH` |
| `start_workout` | `(user_id, client_session_id)` | returns the existing session and snapshot | different enrollment/day: `IDEMPOTENCY_PAYLOAD_MISMATCH` |
| `record_set_logs` | `(session_id, client_set_id)` per item; whole batch atomic | identical item `unchanged`; changed item `updated` while active | slot taken by another id: `SET_SLOT_CONFLICT`; inactive session: `SESSION_NOT_ACTIVE` unless the item is unchanged |
| `complete_workout` | session status | `already_completed = true` with the stored totals | abandoned: `SESSION_NOT_ACTIVE` |
| `abandon_workout` | session status | `already_abandoned = true` | completed: `SESSION_NOT_ACTIVE` |
| `session_feedback` upsert (FB1) | `session_id` | an identical replay changes nothing (`updated_at` included); a changed answer overwrites | `FEEDBACK_INVALID`: the client drops the answer |
| `adjust_program_difficulty` (FB1) | `(user_id, client_adjustment_id)` | returns the stored row, `created = false` | other enrolment or level: `IDEMPOTENCY_PAYLOAD_MISMATCH`; two devices serialise on the enrolment lock |
| `leave_program` | enrollment status | `already_abandoned = true` | completed: `ENROLLMENT_NOT_ACTIVE`; active session: `SESSION_ACTIVE_EXISTS` |

The client replays in order: session start, set batches, completion. A retry that arrives after completion is safe because identical items are `unchanged`.

## Time and units

- All instants are `timestamptz` and compared against the server clock; client clocks are never trusted beyond the documented windows.
- Canonical storage is kg, metres and seconds; `unit_system` on the profile is a display preference. Conversions happen in the client.
- `finished_local_date` is the only derived local value and is snapshotted at completion using the profile timezone in force at that moment.

## Privacy and retention impact

| Data category | Fields | Purpose | Retention (MVP) | Notes |
|---|---|---|---|---|
| Account identity | `auth.users` email/password hash | sign-in | platform-managed while the account exists | never duplicated into `public` |
| Preferences | `profiles` display name, locale, timezone, units, level, days, duration | personalisation | account lifetime; cascade on deletion | no birth date, sex, injury or medical fields (S04-D09) |
| Goals and equipment | `user_goals`, `user_equipment` | program fit | account lifetime; cascade | reference codes only |
| Consent evidence | `user_consents` + document version digest | legal evidence | account lifetime; retention after deletion is an external legal decision | append-only; no IP or user agent collected |
| Health-adjacent | `body_measurements` | optional progress | account lifetime; user may delete rows; cascade | D-011 confirms fields before S16; never in analytics/logs |
| Custom workout definitions (CW1a) | `custom_workouts`, `custom_workout_items`: a name the user typed and a list of exercises with targets | the user's own plans (a preference under `privacy`, RFC-0008 Q-5) | account lifetime; kept by `delete_training_history` and a health-notice withdrawal; cascade on deletion | owner-only; exported (data-export 1.3.0) |
| Training history | enrollments, plan-difficulty adjustments (`program_enrollment_adjustments`), sessions, session exercises, set logs, post-session feedback (`session_feedback`: feel and quit reason, closed enums) | core value, progress, plan adjustment | account lifetime; cascade | never in analytics/logs beyond aggregate counts (D-009 pending); the quit sheet's pain answer is never stored or sent (RFC-0004 §E.2); row added by S19 |
| Entitlement state | grants | authorization | account lifetime; cascade | source references must not embed payment PII |
| Content | catalog, media | product | indefinite; releases are immutable | no user data |

Analytics events remain undefined until purpose, retention and privacy are documented (D-009). Synthetic data only in seed, tests and screenshots. The Saudi PDPL review of 16-17-year-old users, health notices and cross-border transfer is an external gate and is not asserted here.

## Abuse limits and error hygiene

- Supabase Auth rate limits for sign-up, sign-in and password reset are configured per environment in S08; the database does not implement auth throttling.
- RPC input caps: 200 set items per batch, 50 substitutions per start, strings capped by table checks.
- PostgREST `max_rows` is set in S06 (`1000`) and the client always pages the catalog and history.
- Error responses expose only the AZM error code, an HTTP status and structured ids; see [Error codes v1](../../contracts/backend/error-codes.v1.md).

## Open external gates

- Legal/privacy review: consent texts, 16-17 handling, consent retention after deletion, PDPL cross-border basis.
- Region gate before production provisioning ([Environments](ENVIRONMENTS.md#saudi-production-region-suitability)).
- Crash/analytics provider (D-009) before any event collection.
