# S19 security and privacy audit

Status: `REVIEW_REQUIRED` (audit lane, read-mostly; no product code, no migration)
Audited tree: `main` at `6a03c7f` (28 migrations, `20260902190001` .. `20261022130001`)
Date: 2026-10-22
Scope: the S19 row of `docs/delivery/SESSIONS.md`. It covers:

- the Supabase schema, RLS, grants, the nine `security definer` RPCs, guests, pg_cron and the pgTAP suite;
- the Flutter client: config, local storage, the deletion wipe, logging, deep links, the manifest and network calls;
- privacy and PDPL: the data inventory, consent, health-adjacent data, deletion, the data region and users aged 16–17;
- observability.

## How this audit was done, and its limits

- The audit read the SQL of every migration, the pgTAP sources under `backend/supabase/tests/database/`,
  `backend/supabase/config.toml`, `frontend/lib`, the Android manifest and Gradle file, the CI workflows,
  and the four architecture documents.
- The final state of each object was derived from the migration text, taking the last `create or replace`.
  It was **not** read from a live catalog.
- This cloud session has no access to the Supabase development project. **NOT_RUN** for that reason:
  - pgTAP;
  - the Security Advisor;
  - `pg_graphql`/Realtime state;
  - `auth.audit_log_entries` contents;
  - the project's live auth settings.
- No device or emulator exists here (D-040). Nothing in this audit was proven on a device.
- Severity scale:
  - **blocker**: must be resolved before real users' data is processed (beta or production);
  - **high**: a defect that breaks a privacy or security promise today;
  - **medium**: a real gap with a concrete failure path;
  - **low**: hardening or a residual risk;
  - **info**: a fact recorded for owners or a confirmation.
- Owners are lanes from `AGENTS.md`: backend, frontend, integration, or owner/legal.

## Findings

| ID | Severity | Area | Finding | Evidence | Owner |
|---|---|---|---|---|---|
| S19-F01 | high | consent / minors | On the under-16 refusal screen, "Retry" records the user as 16 or older and marks `age_eligibility` consented, without a new "yes" from the user | `frontend/lib/features/onboarding/presentation/onboarding_screen.dart:122`, `:931`; `onboarding_controller.dart:328-339` | frontend |
| S19-F02 | blocker | minors / PDPL | Users aged 16–17 are admitted on a self-attested "16 or older" and treated exactly like adults. No age band is stored, no guardian step exists, and nothing differs for under-18s (health-adjacent logs, the founders' offer, the future paywall). The legal answer on limited capacity is still open | `SECURITY_AND_PRIVACY.md:59-61`; ADR-0008 §5 (c); `app_en.arb:96`; `profiles` has no age field (`20260902190004_identity.sql:18-31`) | owner/legal |
| S19-F03 | blocker | data region | The only Supabase project is the Seoul development project, rejected for Saudi production. No staging or production project exists, and the cross-border transfer basis is open. The only committed client config points at that project | `docs/STATUS.md:21`, `:73`; `frontend/config/development.json:3` | owner/legal |
| S19-F04 | blocker | consent evidence | Every `legal_document_versions` row is a placeholder whose digest is computed from a placeholder string. No privacy notice exists yet. No migration or runbook publishes real document versions to a new environment, so consents recorded there would prove nothing | `backend/supabase/seed.sql:82-91`; `release/privacy-notice-delta.md`; `docs/runbooks/` (no legal-document runbook) | owner/legal, backend |
| S19-F05 | medium | offline sync | Sign-out leaves the active workout and its unsynced writes on the device, and the stored document has no user id. The next account to sign in on the device resumes it and replays it with its own token. A free workout then lands in the second user's history | `session_controller.dart:184-187`; `active_workout_controller.dart:414-438`; `workout_session_store.dart:29`; `save_progress_sheet.dart:109`; `start_free_workout` keys on the caller (`20261021180001_free_workouts.sql:328`) | frontend |
| S19-F06 | medium | device backup | Android Auto Backup is on (no `android:allowBackup`). The SharedPreferences file goes to the user's Google backup. It holds the Supabase session with its refresh token, the active workout document and pending feedback. The in-app deletion wipe cannot reach that copy. **The app-wide backup decision `SECURITY_AND_PRIVACY.md` assigns to S19: turn backup off** | `frontend/android/app/src/main/AndroidManifest.xml:20` (no backup attributes); `SECURITY_AND_PRIVACY.md:66`; `release/play-data-safety.md:62-63`, `:96` | frontend (owner confirms for Data Safety) |
| S19-F07 | medium | RLS tests | The pgTAP suite has no cross-user negative test for `record_set_logs`, `complete_workout`, `abandon_workout` or `leave_program`. No test expects `SESSION_NOT_FOUND`. Further gaps are listed under the details | `backend/supabase/tests/database/500_execution.sql:233-247` (T-041 covers reads and direct writes only); `200_identity.sql:142-157` (T-008 anon only) | backend |
| S19-F08 | medium | secrets | No secret scanning runs in CI, although TM-21 cited it as the verification and `GOVERNANCE.md:104` lists it | `.github/workflows/{flutter,governance,supabase}.yml`; `THREAT_MODEL.md` TM-21 (corrected here) | integration |
| S19-F09 | medium | PDPL rights | A user can withdraw consent or obtain their data only by deleting the whole account. `user_consents` is insert-only and no export path exists | `20260902190004_identity.sql:222-226`; `SECURITY_AND_PRIVACY.md:113` | owner/legal → backend/frontend |
| S19-F10 | low | local storage | All local data is plain SharedPreferences: the auth session, the workout document, reminders and flags. It relies on the OS sandbox only | `bootstrap.dart:40` (default `supabase_flutter` storage); `pubspec.lock` (no secure storage) | frontend |
| S19-F11 | low | auth config | Hardening gaps in `config.toml`: `secure_password_change = false`; no MFA; `password_requirements = ""` with a minimum of 8; anonymous sign-in has no CAPTCHA (accepted for beta in ADR-0008) | `backend/supabase/config.toml` `[auth]`, `[auth.email]`, `[auth.mfa]` | backend |
| S19-F12 | low | deep links | Auth links use a custom scheme with no App Links. The handler's comment says it also accepts an implicit `#access_token` fragment. If the library honours that under PKCE, a crafted link could sign a victim into an attacker's account | `AndroidManifest.xml:75`; `supabase_backend.dart:94-120`; `bootstrap.dart:40` | frontend |
| S19-F13 | low | release config | A build without the three `--dart-define`s silently runs on the mock backend. Nothing asserts an HTTPS URL. The release build is signed with the debug key (known to S21) | `app_config.dart:29-44`; `android/app/build.gradle.kts:39` | integration |
| S19-F14 | low | deletion | Identifying traces can outlive an in-app deletion outside application tables: GoTrue's `auth.audit_log_entries` if populated, plus API/Auth logs with IP addresses. ADR-0010 names platform logs but not that table. NOT_RUN here | `20261022130001_account_deletion.sql:46` (deletes `auth.users` only); ADR-0010 §5 | backend |
| S19-F15 | low | content access | Premium releases, their items and their media are readable by every authenticated session, guests included. The entitlement gates only enrol and start. Two documents said otherwise (corrected here) | `20260902190006_catalog.sql:353-383`; `20260902190007_programs_workouts.sql:297-331`; `20260902190010_storage.sql:13-25` | owner (decide), backend |
| S19-F16 | low | abuse | No per-user rate limit on start/abandon, set logs or feedback. One active session at a time bounds concurrency, not volume. Guests are capped only by 30 sign-ups/hour/IP and are cleaned up after 30 days | RPC bodies in `20260902190009_rpcs.sql`, `20261021180001_free_workouts.sql`; `config.toml` `anonymous_users = 30` | backend |
| S19-F17 | low | entitlement | Any permanent account created inside the founders' window gets 3 months of Premium, including one whose email is not confirmed. Deleting the account and signing up again inside the window gets a new grant | `20261021120001_founders_membership.sql:86-95` | owner, backend |
| S19-F18 | low | environments | The seed marks the project as `development`. That approves the unreviewed scaling rule and permits placeholder media. `db.seed` is enabled, so a `supabase db reset --linked` against staging or production would plant it there | `seed.sql:9-10`, `:103`; `config.toml` `[db.seed]`; TM-20 | backend |
| S19-F19 | info | operator access | `postgres`/Studio reads every user row, feedback included, and nothing logs operator reads. TM-25 accepted this for the MVP and asked S19 to revisit it | `THREAT_MODEL.md` TM-25 | owner |
| S19-F20 | info | observability | There is no crash reporting (D-009 decided "no provider" on 2026-09-10; DS0 reopened it only for price testing). Two `debugPrint` calls run in release and can echo fragments of the stored workout JSON into logcat | `docs/product/OPEN_DECISIONS.md` D-009; `workout_session_store.dart:43`, `:47` | owner, frontend |
| S19-F21 | info | health data | The server accepts a free-text substitution `reason` of up to 200 characters, although the client only ever sends `user_choice`. A modified client could store free text, which is the one server field where health text could land | `20261021180001_free_workouts.sql:107-108`; `workout_substitutions.dart:16` | backend |
| S19-F22 | info | process | Earlier handoffs used real-looking `@gmail.com` addresses for synthetic users, so confirmation mail went to third-party mailboxes. Later sessions use `@example.test` | `docs/handoffs/S06-supabase-baseline-apply.md:33`; `S08-auth-backend.md:33`; `S09-auth-integration.md:149`; `SDN-release-build.md:307` | coordinator |
| S19-F23 | info | API surface | `config.toml` exposes `graphql_public` next to `public`. Grants still apply, but if the app does not use GraphQL this is surface for nothing. Its live state is NOT_RUN | `config.toml` `[api] schemas` | backend |
| S19-F24 | info | documents | Twelve statements in the four architecture documents contradicted the SQL and were corrected in this session (list below) | see "Document corrections" | — |

No critical server-side authorization defect was found. Every check in "Confirmed controls" below held when the SQL was read.

## Details

### S19-F01 — the under-16 "Retry" records an attestation the user did not give (high)

- **Trigger:** `form.isRefused` (`ageEligible == false`) renders `_AgeRefusedPanel(onGoBack: () => controller.setAgeEligible(true))`
  (`onboarding_screen.dart:122`). The panel's only button is labelled `actionRetry` (`:931`).
- **Effect:** `setAgeEligible(true)` sets `ageEligible = true` and adds `LegalDocumentKind.ageEligibility` to the consented kinds
  (`onboarding_controller.dart:328-339`). The user who just answered "under 16" returns to the stepper with the
  age step already answered "yes".
- **Scenario:** a 15-year-old taps "No", sees "AZM requires users to be 16 years old or older", taps "Retry",
  continues, and finishes. The server records a current `age_eligibility` consent that the user never gave.
- **Why high:** self-attestation is the whole age control (S04-D09). This bug makes the recorded evidence false
  for exactly the population the control exists to stop.
- **Recommendation:** "Retry" (or "Go back") resets to `ageEligible = null`, removes the consent kind, and returns to the
  unanswered age step. Add a widget test that asserts the age step is unanswered after the refusal.
- **Guest path:** the guest welcome screen (`welcome_screen.dart:21-26`) uses four separate unticked checkboxes, so this bug
  does not apply there. It also has no "under 16" branch: an under-16 guest simply cannot tick it.

### S19-F02 — users aged 16–17 (blocker before real users)

- **What the app does today:**
  - one self-attested "16 or older" control (`age_eligibility`, versioned consent, no birth date — S04-D09);
  - a refusal screen for "no";
  - nothing else.
- **Not known:** whether a user is under 18. No age band is stored, so the app cannot apply different treatment.
- **Processing is identical for 16–17-year-olds:**
  - workout logs and post-session feel/quit answers (possibly health data under the PDPL, an open question per ADR-0008 §5 (d));
  - the founders' Premium grant;
  - later, purchases (billing RFC pending).
- **What the documents already say:**
  - `SECURITY_AND_PRIVACY.md:60` forbids silently changing the product to 18+;
  - `SECURITY_AND_PRIVACY.md:61` asks for a review of the PDPL Implementing Regulations' provisions on persons with limited legal capacity;
  - ADR-0008 §5 (c) leaves the question to that review.
- **Required:** an owner/legal decision before beta, choosing one of:
  - (a) keep 16+ with a legal opinion that no guardian involvement is needed;
  - (b) a two-band attestation ("16–17" / "18 or older"), with the 16–17 band getting a guardian step or restricted processing;
  - (c) 18+, by explicit decision.
- **Implementation:** (b) needs a new `legal_document_kind` or a profile field, which is a schema/privacy change and therefore an RFC
  (AGENTS.md). Billing must not open to an under-18 band without its own answer.

### S19-F03 — the data region (blocker before real users)

- **Where things stand:**
  - The development project `<dev-project-ref>` is in Seoul. STATUS classifies it as development-only and rejects Seoul for Saudi
    staging/production (`docs/STATUS.md:21`).
  - Mumbai (`ap-south-1`) is the engineering candidate and Frankfurt the fallback. STATUS records that Supabase has no Saudi or Middle
    East region (`:73`).
  - The transfer basis is an open legal gate.
- **The risk:** `frontend/config/development.json` is the only committed config, so any build distributed to testers now sends real
  people's data to Seoul.
- **Recommendations:**
  - Until the gate closes, no build carrying real users' data uses that config.
  - A beta needs a staging project in the approved region and the legal basis on file.
  - The S21 release checklist gains a line checking that the release `AZM_SUPABASE_URL` is the approved region's project (S21a owner item 2 already asks for HTTPS).

### S19-F04 — placeholder legal documents (blocker before real users)

- **Placeholders today:** `seed.sql:82-91` inserts eight `2026-09-draft` rows. Their `content_sha256` is the digest of strings like
  `'AZM privacy placeholder ar 2026-09'`.
- **The gap in consent evidence:** TM-17/TM-18 rest on "FK to the exact version and digest". With placeholders, every recorded consent points at a document
  that does not exist.
- **No path to a new environment:** the seed is development data, and no migration or runbook inserts real versions there.
  `release/privacy-notice-delta.md` drafts a notice for legal review, but nothing yet turns an approved text into a
  `legal_document_versions` row with its real digest and `source_url`.
- **Recommendation:** a backend runbook, with an import function if needed, that publishes approved texts as new current
  versions. A release gate check that no `*-draft` label is current outside development.

### S19-F05 — the offline queue survives sign-out and changes owner (medium)

- **Sign-out does not clear the workout:**
  - `SessionController.signOut()` only calls `backend.signOut()` and sets the state (`session_controller.dart:184-187`).
  - Reminders are cleared on sign-out (`reminder_triggers.dart`).
  - The workout store `azm.active_workout.v1` and the in-memory `ActiveWorkoutController` are cleared only by the deletion wipe
    (`account_deletion_controller.dart:120-122`).
- **The document has no user id:** `restore()` loads it unconditionally and calls `flush()` when work is unsynced (`active_workout_controller.dart:414-438`).
- **Scenario 1 (shared device):**
  1. User A starts a free workout offline, logs sets and signs out.
  2. User B signs in on the same device and sees A's workout as resumable.
  3. The replay calls `start_free_workout` under B's token. The server keys idempotency on `(caller, client_session_id)` and finds no
     row for B, so it creates a new session for B with A's client id. `record_set_logs` then writes A's sets into B's history
     and metrics.
  - A programme workout fails instead (`ENROLLMENT_NOT_FOUND`), because the enrolment is A's. Pending feedback follows the same path.
- **Scenario 2 (guest to existing account):** a guest who chooses "sign in to an existing account" (`save_progress_sheet.dart:109`) signs out and
  in. The guest's unsynced workout is replayed into the existing account. That may be wanted, but it is not stated anywhere.
- **Recommendations:**
  - Store the owner's user id in the document and refuse to replay it under another id.
  - On a real sign-out, clear the document (or ask first). Decide explicitly whether a guest's pending workout follows them into an existing account.
  - Clear `azm.feedback_suggestion.v1` with it.
- **Tests:** a widget/unit test for A → sign-out → B.

### S19-F06 — Android Auto Backup (medium; the decision S19 owed)

- **Why this needs a decision:** `SECURITY_AND_PRIVACY.md:66` and RFC-0002 answer 8 left "the app-wide backup policy" to S19 before the Data Safety form.
- **What the backup carries:** the manifest declares no `android:allowBackup`, `fullBackupContent` or `dataExtractionRules` (`AndroidManifest.xml:20`), so
  Auto Backup copies app data to the user's Google account. That includes the SharedPreferences file with:
  - the Supabase session (access and refresh token);
  - `azm.active_workout.v1` (sets, pending completion, feel/quit answers);
  - reminders and flags.
- **Consequences:**
  1. A restore onto another device brings back a live refresh token: the session is cloned without a sign-in. Refresh-token rotation stops
     only the replayed token; the one that was backed up is still valid.
  2. The deletion wipe (SB2) clears the device, not an existing backup snapshot. A later restore can bring back a pending
     workout of a deleted account, which F05's replay would then attach to whoever is signed in.
- **Recommendation (S19's answer):**
  - Set `android:allowBackup="false"` on `<application>`. For Android 12+, add `android:dataExtractionRules` excluding every domain for both cloud
    backup and device transfer. Losing reminders on a new phone is an acceptable cost.
  - The manifest test (`release_manifest_test.dart`) should assert it.
  - The owner confirms the Data Safety answer afterwards (S21a owner item 3).

### S19-F07 — pgTAP coverage gaps (medium)

The code is correct when read: every RPC scopes by `v_user`. But a regression would not be caught.

| Object | Missing |
|---|---|
| `record_set_logs`, `complete_workout`, `abandon_workout` | a cross-user call with A's `client_session_id` as B → `SESSION_NOT_FOUND`; also `record_set_logs` with a foreign `session_exercise_id` |
| `leave_program` | B leaves A's enrolment → `ENROLLMENT_NOT_FOUND` |
| seven of the nine RPCs | the `AUTH_REQUIRED` path (authenticated role, no `sub`); only `adjust_program_difficulty` (T-178) and `delete_my_account` (T-188) test it |
| `body_measurements` | cross-user insert/update/delete (T-007 tests B's select only) |
| `user_equipment`, `user_goals` | cross-user insert/delete |
| `workouts`, `programs`, `workout_release_translations`, `program_translations`, `workout_releases`, `program_releases` | a draft-hidden negative (exercises have T-010/T-013; these do not) |
| six reference tables, `exercise_equipment`, `exercise_muscles`, `exercise_alternatives`, `exercise_media`, `media_assets` | a positive read **as `authenticated`** (T-070 runs as `postgres`, which bypasses RLS) |
| `metrics_current_streak()`, `metrics_weekly_goal` | an explicit A-vs-B test |
| `private.validate_profile` | its `prosecdef` is not asserted; P-005 counts only `public` |
| T-008 | its RPC list predates FW1/FB1/SB2; the three newer RPCs are covered elsewhere (T-171 catalog, T-177, T-188) |

T-160 skips three assertions on a database seeded after content 1.2.0 (`1300_premium_releases.sql:157`). That skip is documented and expected.

### S19-F08 — no CI secret scan (medium)

- **What exists:** the three workflows run Flutter checks, governance (whitespace and links) and Supabase development checks.
  None scans for secrets.
- **What this audit found:**
  - A manual pattern search (JWTs, `sb_secret_`, `sbp_` tokens, Postgres URLs with passwords, Google API keys, private keys)
    over the tracked tree found no secret.
  - The only Supabase key in Git is the development **publishable** key, by design (`frontend/config/README.md`).
- **Recommendation:** add a scanner job (for example gitleaks) to `governance.yml`, plus a dependency review.

### S19-F09 — consent withdrawal and access/export (medium)

- **What exists:** account deletion is complete (ADR-0010). Nothing smaller exists:
  - no way to withdraw one consent;
  - no way to see or download one's data;
  - no correction path beyond the profile fields.
- **The PDPL question:** the PDPL gives data subjects rights of access, a copy and withdrawal. Whether the full-deletion route alone suffices is
  a legal question.
- **Recommendation:** add it to the legal review's list. If an export is required, it is a backend RPC (owner-scoped, `security
  invoker` over the existing select-own policies) plus a frontend screen.

### S19-F10 .. F18 (low)

- **F10:**
  - On a rooted or compromised device, the plaintext session and workout logs are readable.
  - `flutter_secure_storage` as the `supabase_flutter` `localStorage` would protect the session.
  - Not required for beta.
- **F11:**
  - With `secure_password_change = false`, a stolen session can change the password without reauthentication.
  - Recommendation: turn it on, set a password policy, and keep TOTP MFA as a later option.
  - The CAPTCHA trigger for guests is already in `docs/runbooks/GUEST_ACCOUNTS.md`.
- **F12:**
  - Custom schemes can be claimed by another app.
  - PKCE protects the `?code=` form, because the verifier stays on the device.
  - Verify on gotrue 2.27.2 that `getSessionFromUrl` refuses a fragment-only link under PKCE. In any case, reject a link without `code`
    in `AzmDeepLinks.parse` before calling it.
  - Longer term: verified App Links on a domain.
- **F13:**
  - Fail the release build (or the app at start in `kReleaseMode`) when the backend is `mock` or the URL is not `https://`.
  - Debug signing is already S21's.
- **F14:**
  - After a SB2 deletion on development, run `select count(*) from auth.audit_log_entries where payload->>'actor_id' = '<id>'`.
  - If rows remain, either delete them inside `delete_my_account` by forward migration, or name them in the privacy notice next to platform logs.
- **F15:**
  - The current design lets a guest preview Premium content and media. Only `start_*`/`enroll_in_program` refuse access.
  - Proprietary media of Premium workouts can therefore be fetched with a signed URL by any authenticated session.
  - Acceptable only if the owner says so. Otherwise add an entitlement predicate to the storage policy and the item tables
    (schema/RLS change → ADR).
- **F16:** bound the starts per user per day, or rely on the RPC-level checks plus monitoring, as the guest runbook already plans for sign-ups.
- **F17:**
  - Accept or require `email_confirmed_at is not null`.
  - The re-sign-up loop needs a new email each time, so its value is low.
- **F18:** the staging/production runbook says never `db reset --linked` there, and the CI job already never resets. Add a guard to
  `seed.sql`, refusing when the project ref is not development, or set `db.seed.enabled = false` for linked pushes.

### S19-F19 .. F23 (info)

- **F19, operator visibility:**
  - An operator with the `postgres` role or Studio sees every user's profile, consents, workouts, feedback and adjustments.
  - Auth email addresses live in `auth.users`.
  - Supabase API/Auth logs show request paths, user ids and IP addresses.
  - An operator **cannot** see:
    - a password (hashed by GoTrue);
    - a pain answer (never sent);
    - device-local reminders;
    - anything from a crash, since no SDK exists.
  - Before production: Studio access limited to named people, MFA on the Supabase organisation, and a written support-access rule.
    A dedicated editor role would be an RFC (TM-25).
- **F20, crash and logging:**
  - With no provider, a beta crash is invisible unless reported. D-009 names that cost.
  - Server-side, error messages carry only codes and ids (TM-22 holds in every RPC read).
  - One `raise warning` in the founders' trigger function logs `sqlerrm`, which has no personal data.
- **F21:** replace the free text with the closed set the client uses, or cap it to a code pattern (forward migration, backend).
- **F22:** use `@example.test` only, as the later sessions do.
- **F23:** confirm whether `pg_graphql` is enabled on development; drop `graphql_public` from `[api] schemas` if unused.

## Confirmed controls (no finding)

- **RLS everywhere.** All 40 `public` tables and the three `private` tables enable RLS. There is no `force row level security`,
  which is intended, because the definer RPCs run as owner.
- **Policies.** Every policy is `to authenticated` and uses `(select auth.uid())`. Every insert and update policy has a `with check`.
- **Views.** The three metrics views are `security_invoker = true`. `metrics_current_streak()` is `security invoker` and checks `auth.uid()`.
- **`anon`.** It has no privilege on any application object (P-001; T-008 tries every base table).
- **Default privileges.** Revoked in `public`. Every migration ends with a revoke sweep over `private`.
- **The nine `security definer` RPCs.** These are `enroll_in_program`, `leave_program`, `start_workout`, `record_set_logs`,
  `complete_workout`, `abandon_workout`, `start_free_workout`, `adjust_program_difficulty` and `delete_my_account`.
  - Each has `set search_path = ''` and schema-qualified names.
  - Each revokes `PUBLIC`/`anon` and grants `authenticated` only.
  - Each raises `AUTH_REQUIRED` first when `auth.uid()` is null.
  - Every row lookup is predicated on the caller: `user_id = v_user`, or a session found that way. `record_set_logs` checks each
    `session_exercise_id` against the caller's session.
  - Caps: 200 sets, 50 substitutions, a 14-day/5-minute window, 24 hours, 10 adjustments per day.
  - `delete_my_account` needs a fixed token and treats a token that outlived its user as `AUTH_REQUIRED`.
- **Private definer triggers.** The two (`validate_profile`, `founders_membership_on_auth_user`) are revoked from every client role.
  The founders' trigger catches every error, so sign-up cannot fail on it.
- **Guests.** `is_anonymous` is enforced by one restrictive `for all` policy on `body_measurements`, and its `with check` covers writes.
  Every other table admits guests by design (ADR-0008).
- **pg_cron.** Two jobs run as `postgres`:
  - `azm_delete_idle_guests`, daily at 03:17 UTC. It refuses a window under 30 days, deletes anonymous users only, and spares an
    active session for 24 hours.
  - `azm_reconcile_founders_grants`, every 15 minutes.
  - Neither function is callable by a client role.
- **Storage.** One private bucket, select-only on released objects, with MIME and size limits. No user-owned object.
  `object_path` follows a regex convention.
- **Pain.** It is never stored. `session_quit_reason` has no pain value, and the client keeps the answer in widget state only
  (`session_feedback.dart:4-6`). The feel and quit enums are closed sets with no free text.
- **Deletion.** The cascade removes all twelve user-owned tables (T-184/T-185). The client wipe clears every `azm.*` key except
  locale and theme, cancels reminders, and signs out locally (`account_deletion_controller.dart:99-144`).
- **Client config.** Config arrives by `--dart-define`; only the publishable key is in Git; no `service_role` exists anywhere.
  There is no third-party SDK: no analytics, crash reporting, fonts-over-network or ads. The network hosts are the Supabase project and
  Google Sign-In.
- **Manifest.** Release permissions are `INTERNET`, `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED`, plus whatever plugins merge in,
  which this audit did not see because no build exists here. Every receiver is `exported="false"` (TM-30, `release_manifest_test.dart`).
  The deep-link parser checks scheme and host and routes only to fixed paths.
- **Signed media URLs.** 60-minute signed URLs are created on demand; no URL is stored (`supabase_backend.dart:1207`).

## Document corrections made in this session

Each corrects a statement that contradicted the SQL. No decision, trust boundary or control changed.

| # | File | Was | Now | SQL evidence |
|---|---|---|---|---|
| 1 | `THREAT_MODEL.md` scope | "the six RPCs" in two contracts | the nine `security definer` RPCs in three contracts | P-005; `20261022130001` |
| 2 | `THREAT_MODEL.md` assets | content "free but authenticated" | Premium content is readable by every session; entitlement gates enrol/start | catalog policies `status <> 'draft'` |
| 3 | `THREAT_MODEL.md` TM-19 | "RPCs require completed onboarding" | `start_free_workout` requires the four consents only | `20261021180001:336-338` |
| 4 | `THREAT_MODEL.md` TM-21 | verified by "CI secret scan (S06 base CI)" | no CI secret scan exists (S19-F08) | `.github/workflows/*.yml` |
| 5 | `THREAT_MODEL.md` privacy table | training history without feedback/adjustments | adds `session_feedback` and `program_enrollment_adjustments`; pain never stored | `20261021210001` |
| 6 | `SECURITY_AND_PRIVACY.md` RLS summary | gated releases "read only with effective entitlement" | readable by every authenticated session; entitlement re-checked by the RPCs | catalog policies; `start_workout`/`start_free_workout`/`enroll_in_program` |
| 7 | `ACCESS_MATRIX.md` principle 4 | "every policy is command-specific" | except the restrictive guest policy, which is `for all` | `20261021090002` |
| 8 | `ACCESS_MATRIX.md` principle 5 | "The six RPCs" | the nine RPCs | P-005 |
| 9 | `ACCESS_MATRIX.md` inventory | no `delete_my_account` row | row added | `20261022130001:59-60` |
| 10 | `ACCESS_MATRIX.md` free-access helpers | "called only from inside the six … RPCs" | `enroll_in_program` (via `can_access_program_release`), `start_workout` and `start_free_workout` | `20261021180001:360-362` |
| 11 | `ACCESS_MATRIX.md` advisor list | "other than the seven RPCs" | nine | P-005 |
| 12 | `DATA_MODEL.md` schemas table and RPC summary | 18 enums / 37 tables / 6 RPCs / "30 functions, 8 trigger"; "All eight functions"; no `delete_my_account` row | 22 enums / 40 tables / 9 RPCs / 42 private functions (10 trigger) / 3 private tables, counted from the migration text; "All nine"; row added | migration text; P-004 (40), P-005 (9) |
