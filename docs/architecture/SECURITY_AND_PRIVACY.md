# Security and privacy baseline

Status: mandatory baseline; legal review remains external.

## RLS matrix

The authoritative per-object grants, policies, Storage rules and allow/deny test ids are in [Access matrix](ACCESS_MATRIX.md); this table is the summary. In MVP the trusted-admin column means the `postgres` and `service_role` paths only (S04-D02).

| Data | Signed out (`anon`, no session) | Guest (anonymous user, D-029) | Authenticated owner | Other user | Trusted admin |
|---|---|---|---|---|---|
| published free catalog releases | none by default; public browsing needs an explicit decision | read only, as an owner | read only | same published data | draft/publish through controlled workflow |
| gated (Premium) catalog releases (SE1b) | none | read, like any published release; a guest never holds a grant, so enrol/start answer `ENTITLEMENT_REQUIRED` (ADR-0009) | read, like any published release (the catalog policies test `status <> 'draft'` only); enrol/start require an effective entitlement, re-checked by `enroll_in_program`, `start_workout` and `start_free_workout` | same published data | controlled workflow |
| profile/preferences | none | as an owner | read/update own permitted fields | none | no broad read by default |
| consents | none | as an owner, recorded before the first workout (ADR-0008 §5) | insert/read own, no destructive rewrite; the health notice is withdrawn or renewed only through `change_consent` (append-only `user_consent_changes`, SB3a) | none | audit access only if approved |
| entitlement grants | none | read own (always empty) | read own effective access only | none | trusted backend/admin workflow writes |
| enrollments/sessions/sets | none | as an owner, through the same RPCs | read own rows; writes only through the idempotent RPCs; no direct insert/update/delete | none | no access by default; support path requires audit |
| body measurements/photos, body goals (BEP2) | none | **none**: restrictive policy, even on its own rows (`T-142`, `T-330`) | own only; insert/update need an in-force health notice, delete is always allowed | none | none by default |
| roles/audit/webhooks | none | none | none (no roles table in MVP) | none | private schema/service workflow only |

Every exposed table enables RLS and receives only the operation policies it needs. UPDATE requires both `USING` and `WITH CHECK`; forbidden operations receive no policy. Test anonymous (`anon`), guest, user A, user B, and admin paths.

## PostgreSQL rules

- Put role helpers in a non-exposed schema.
- A `security definer` function uses `set search_path = ''`, fully qualified names, minimal grants, and dedicated tests.
- Exposed views use `security_invoker = true`; views can otherwise bypass underlying RLS.
- Index columns used in RLS policies and use a stable `auth.uid()` subselect where appropriate.
- Treat object privileges and RLS as independent mandatory layers: a `GRANT` decides whether a Data API role can reach an object, while RLS decides which rows that role can access.
- Minimize privileges per role and operation. A missing grant must fail closed; it must not be “fixed” by broad grants or by weakening RLS.
- Put explicit Data API `GRANT` statements beside `ENABLE ROW LEVEL SECURITY` and policies in every table migration. Do not depend on Supabase default privileges, which are moving to opt-in exposure for new `public` objects, or on a database event trigger to enable RLS.
- The [28 April 2026 Data API change](https://github.com/orgs/supabase/discussions/45329) makes new-table exposure dependent on project rollout/settings and explicit grants. Existing tables retain prior grants, so every environment requires an inventory rather than an assumption.
- Remote schema changes flow only through reviewed migrations.

S04 accepted the per-object grants and positive/negative RLS matrix in [Access matrix](ACCESS_MATRIX.md) and the [Threat model](THREAT_MODEL.md). S06 implements and proves them on a clean local reset against [S06 acceptance criteria](S06_ACCEPTANCE_CRITERIA.md); the corrective-migration plan remains in [Supabase cloud audit](SUPABASE_CLOUD_AUDIT.md).

## Secrets

- Flutter may contain the Supabase URL and publishable/anon key only.
- `service_role`, database password, signing keys, provider secrets, and webhook secrets never enter Flutter, Git, logs, fixtures, or handoffs.
- Local secrets live in ignored files; CI secrets live in the platform secret store.
- Rotate any credential exposed in output immediately and record the incident without copying the secret.

## Storage

- MVP has one private bucket, `exercise-media`, readable only for objects referenced by a non-draft release, and no user-media bucket (S04-D14). If a later RFC adds avatars or private user media, object paths are prefixed by user UUID with matching Storage RLS.
- Progress photos, if approved, use a private bucket and short-lived signed access.
- Paid/restricted exercise media must not use a public bucket.
- Store bucket/object path in tables, never a signed URL.
- Validate MIME type, size, and ownership on upload; create thumbnails/optimized video outside the client when needed.

## Device storage and backup (S19-F05, S19-F06, SEC1)

- **What the device holds.** Plain `shared_preferences` (S19-F10, accepted for beta): the Supabase session with its refresh token (`supabase_flutter` default storage), the active workout document `azm.active_workout.v1` with its unsynced sets, completion and feedback answers, the feedback-suggestion marks `azm.feedback_suggestion.v1` (enrolment ids and timestamps), reminders `azm.reminders.v1`, the Health Connect switch, outbox, Changes tokens and import map `azm.health_connect.v1` (HC1, HC2), and device flags (locale, theme, sound, review and offer flags).
- **Backup policy (SEC1-D04, the decision RFC-0002 answer 8 left to S19).** Off. The manifest sets `android:allowBackup="false"`; `android:dataExtractionRules` (`res/xml/data_extraction_rules.xml`, Android 12+) excludes every domain from both cloud backup and device-to-device transfer; `android:fullBackupContent` (`res/xml/backup_rules.xml`) repeats the exclusion for older versions. Nothing of AZM's reaches the user's Google backup or a new phone, so a restored copy can neither clone the session nor outlive the in-app deletion wipe. Cost, accepted: a new or restored phone starts signed out, with no reminders and no in-progress workout. `test/features/reminders/release_manifest_test.dart` asserts the attributes and both rule files.
- **Play Data Safety.** The backup answer follows from this: app data is not included in Android backup. The owner confirms it in Play Console with S21a owner item 3; no collected data type changes.
- **Sign-out (SEC1-D03).** The active workout document has no owner id and replays under whichever token is current, so a sign-out ends the device's custody of it: one flush is attempted under the outgoing token (at most 5 s), then the document — unsynced writes, pending and parked feedback — and the feedback-suggestion marks are removed. A document found at launch with no session on the device is removed too. A guest who chooses "sign in to an existing account" is the same case: the guest's pending work goes to the guest account or is lost, and never follows into the other account (ADR-0008 §1, no merge). Reminders were already cleared on sign-out (TM-33).
- **Logs.** No stored workout content is written to the log; the one diagnostic line for an unreadable document is debug-only and names the error type only (S19-F20).

## Data minimization and lifecycle

- Collect only fields required by accepted product behavior.
- Consent rows are versioned evidence, not a single mutable boolean.
- Account deletion (D-039, [ADR-0010](adr/0010-account-deletion-and-retention.md), SB2): SET-12 offers an in-app path for permanent users and guests alike. `public.delete_my_account('DELETE_MY_ACCOUNT')` deletes the caller's `auth.users` row; the cascades remove every user-owned row, the consent records included, and nothing that identifies the person (user id, email or a hash) is kept in application tables. The client then wipes every local copy (stored workout documents and pending sync, reminders and their key, review/offer flags, caches). There is no per-person deletion ledger; Supabase's Auth audit log and Postgres logs keep their platform retention, and the privacy notice must say so. No storage object is user-owned (`exercise-media` holds AZM content only), so there is nothing to delete there. The external PDPL review may add a pseudonymous consent ledger by a forward migration. The public web deletion link and the Data Safety answers are S21's (D-024).
- Data-subject rights short of deletion (D-042, [RFC-0005](rfc/RFC-0005-data-subject-rights.md), SB3a): `change_consent` withdraws or renews the `health_notice` consent (a withdrawal stops new training records at the server and destroys the existing training and body records in the same transaction); `delete_training_history` destroys those records without a withdrawal; `export_my_data` returns everything the server holds about the caller as one JSON file ([data-export.v1.md](../../contracts/backend/data-export.v1.md)), 3 per 24 hours, 20 MB cap, no server copy. Withdrawing `terms`, `privacy` or `age_eligibility` is account deletion. Requests outside the app (an export by email, platform logs) follow [ACCOUNT_DELETION_REQUESTS.md](../runbooks/ACCOUNT_DELETION_REQUESTS.md) within 30 days.
- Progress rules (D-055, D-057, [RFC-0010](rfc/RFC-0010-progress-rules-parity.md), BEP2): a session left after one completed set is stored as `partial` (training records, under the health notice like every session; exported; destroyed by withdrawal and `delete_training_history`; deleted by `reset_progress`). `reset_progress` (Workout settings → Restart progress) deletes the caller's sessions and enrolments up to a recorded cutoff and keeps body measurements, `body_goals`, custom workouts, the profile and consents; its request rows (`private.progress_resets`) hold no user content, live at most 30 days, cascade with the account and are not exported. `body_goals` (the target weight) is body data: permanent users only, health notice required for insert/update, exported, destroyed with the body data, kept by the reset. `body_measurements.body_fat_percent` is a self-selected visual estimate written by the client. BMR, the plan answers and the plan selection stay on the device and are never sent (RFC-0010 §G.3, §G.5). The legal review confirms that no new consent kind is needed (Q-12, provisional).
- Define backup retention, media deletion, and legal hold before beta.
- Synthetic data only in seed, tests, screenshots, and development demos.
- No tokens, email addresses, health answers, measurements, or full exercise logs in analytics/error reports.
- For the Saudi Arabia 16+ launch, S04 froze a versioned `age_eligibility` consent document instead of a birth date (S04-D09); the external legal review may still require additional fields before beta.
- A separate legal/privacy review is required for users aged 16–17, health claims, consent text, retention and app-store disclosures; do not silently change the product to 18+.
- The review must use the official [Saudi PDPL Implementing Regulations](https://dgp.sdaia.gov.sa/wps/portal/pdp/knowledgecenter/details/PDPL2), including provisions for persons with limited legal capacity and cross-border processing. This document is a product/engineering control, not legal advice.

## Local workout reminders (D-032, RFC-0002, SR6)

- **On-device scope.** The reminder schedule (clock times, ISO weekdays, an on/off flag), the last local date a workout was completed, a completed-workout count and the last counted client session id live in one `shared_preferences` key, `azm.reminders.v1`. Nothing is sent to Supabase, logs, analytics or any third party; there is no push provider and no server-triggered message. Notification text is static and localized (TM-31).
- **Backup.** Off since SEC1 ("Device storage and backup" above): the reminder document is excluded from Auto Backup and device transfer, so it does not follow the user to a new phone. Copy still never claims the data "never leaves your device" (RFC-0002 answer 8, SR6-D04), because a rooted or compromised device is outside that promise.
- **Permissions.** `POST_NOTIFICATIONS` (asked only after the in-app explanation, by a user action) and `RECEIVE_BOOT_COMPLETED` (the plugin's boot receiver re-arms reminders). No exact-alarm permission, no location, no battery-optimisation exemption.
- **Cleanup.** Sign-out and account deletion cancel every AZM reminder and delete the key (TM-33). Uninstall removes alarms and data.
- **Play Data Safety / Apple.** No new collected data type; reminders are on-device processing. S21 confirms the permission answers in Play Console and the App Store privacy label on macOS.

## Health Connect (D-045, D-047, D-057, RFC-0006 and its amendment A1, HC1, HC2)

- **On-device scope.** When the user turns on "Sync to Health Connect", each workout the server confirmed as completed on this phone is written to Android's Health Connect store on the same phone: an exercise session (title, start, end, type calisthenics) and, only when the user entered a body weight, an **estimated** active-calorie record (RFC-0006 §B.4). The switch, the last permission answers and an outbox of at most 50 pending workouts (30-day lifetime) live in one `shared_preferences` key, `azm.health_connect.v1`. No server table, column or RPC records whether a user syncs. HC2 also writes completed **and partial** sessions (A1 §D.2, dormant until PRG1 adds the server's `partial` answer) and the weight and height the user enters in AZM (§D.1).
- **Reads (HC2, A1 §C.3–§E).** AZM reads only **weight and height**, only while it is open (app start, resume, opening Report, right after a grant) and only within Health Connect's default window (30 days before the first grant). The first read takes a Changes token per type first, then reads; later reads page through `getChanges` and store the next token only after the page was applied. Every read drops records whose `dataOrigin` is AZM's own package (the origin filter), skips values outside 20–300 kg and 1.0–2.5 m, keeps the latest record of a local day, and never overwrites a day the user typed in AZM. An imported value goes where a typed one would: `body_measurements` for an account with an in-force health notice (so it **is** sent to AZM's server, disclosed in the explanation sheet and the notice), the device for a guest, nowhere when the notice is withdrawn. The import map (`importedDays`, 400 days) records which days came from Health Connect so a deletion there clears them. Logs carry counts only.
- **Permissions.** Exactly six: `android.permission.health.WRITE_EXERCISE`, `WRITE_ACTIVE_CALORIES_BURNED`, `READ_WEIGHT`, `WRITE_WEIGHT`, `READ_HEIGHT` and `WRITE_HEIGHT`, asked only after AZM's explanation sheet (the prominent disclosure) and a user action, on Health Connect's own screen; partial grants are honoured per type. An HC1 user is offered the four body permissions once through a Settings card, never by an unprompted system screen. No other `READ_*`, no background or history read. Two cancels in a row send the user to Health Connect's settings instead of a third request. Every write re-checks the grants.
- **Exported entry (TM-38).** `HealthPermissionsRationaleActivity` is exported so Health Connect on Android 13 and lower can open AZM's privacy policy; it opens the fixed hosted URL (`AZM_PRIVACY_POLICY_URL`, the same as in Play Console) and finishes, reads no extras or data and starts no Flutter route. The Android 14+ alias is guarded by `START_VIEW_PERMISSION_USAGE`. Without an https URL it opens nothing and the release build keeps the feature off. The Jetpack client also merges its own exported `HealthDataSdkService` (action `ACTION_BIND_SDK_SERVICE`) for the Health Connect app to bind; its code accepts only callers whose uid belongs to `com.google.android.apps.healthdata` and throws `SecurityException` for any other (HC1-D05, asserted on the merged release manifest).
- **Idempotency (TM-40).** `clientRecordId = azm-session-<client_session_id>` / `azm-kcal-<client_session_id>` with version 1, so a replay after a crash is an ignored upsert. A weight or height is `azm-weight-<local_date>` / `azm-height-<local_date>` with the save's epoch milliseconds as version: a later edit replaces the day, an older replay is ignored; an import applied twice writes the same day value.
- **Cleanup and its limits (TM-39, TM-42).** Sign-out switches the sync off and clears the outbox without revoking. "Stop syncing", account deletion and the health-notice withdrawal revoke AZM's permissions; each offers one **unticked** "Also remove the workouts, weight and height AZM saved to Health Connect on this phone" (HC2), run after the server action succeeds and before the revocation; delete-training-history offers the same four types. Records of other apps that AZM imported are never deleted from Health Connect. Sign-out and Disconnect also clear the Changes tokens and the import map (TM-39). AZM can delete only the records it wrote, only on this phone and only while it holds the write permission; copies other apps already read are theirs. The help text names Health Connect's own path: Health Connect → App permissions → AZM → Delete app data. Restart progress (`reset_progress`, PRG2) offers removal of workouts only and keeps the switch, weight and height.
- **Backup.** Off (SEC1-D04): the outbox never reaches a Google backup or a new phone.
- **Release gate (RFC-0006 §H.3).** `AZM_HEALTH_CONNECT` is off by default and forced off in a release build until the hosted privacy policy exists (S19-F04); the Play Console Health apps declaration is S21's. The manifest permissions trigger Play's review even with the flag off (Q-11).

## Guest accounts (D-029, ADR-0008)

- A guest is a real `auth.users` row with `is_anonymous = true`. It runs as `authenticated`, so every
  owner policy already applies to it. Only body data is withheld, by one restrictive policy on
  `body_measurements` and (BEP2) the same predicate on `body_goals`. Any future billing or purchase object uses the same predicate.
- Order on the server: the restrictive policy migration lands **before** `enable_anonymous_sign_ins`
  is pushed (SA1b did it in that order on development; the runbook makes it the rule for staging and
  production). Turning anonymous sign-in on first would open body data to guests.
- The four consents are recorded right after `signInAnonymously()` and before any other write of the
  guest's data (ADR-0008 §5). This order is **interim** until the external PDPL review answers; the
  client keeps four separate controls.
- Retention: a trusted pg_cron job deletes guests with no sign-in, no auth-session refresh and no
  workout activity for 30 days, and never a guest with an active workout session. The cascade
  removes every owned row. The 30-day window must appear in the guest copy and the privacy text, and
  the legal review may change it. The function refuses a shorter window.
- Saving progress links an identity to the same user id. No consent is re-recorded, and the Google
  name and email stay in `auth.identities`; AZM does not copy them into `profiles`.
- Identity conflict: GoTrue refuses an email or Google identity that already belongs to another
  account (`422 email_exists` was measured for email on development). There is no merge in the MVP,
  and the client must warn before it abandons a guest's progress.
- Abuse: anonymous sign-in keeps the per-IP limit (30 per hour on development) and no CAPTCHA at
  beta. The operator runbook, `docs/runbooks/GUEST_ACCOUNTS.md`, watches guest growth and 429s and
  says when to add an invisible Turnstile.
- Google is an optional identity provider. Its client secret lives only in the environment of the
  `supabase config push` run or in the Supabase dashboard, never in Git (`env(...)` in `config.toml`).

## Authentication email

- OTP login is excluded. Email/password stays for returning users and for saving a guest's progress (D-029).
- Email confirmation and password-reset flows still require outbound email and deep links.
- Configure a custom SMTP provider and verified sending domain before external beta; Supabase's shared default SMTP is not a production delivery path.
- Rate-limit signup/reset attempts and avoid account-enumerating UI messages.
- Configure a staging/production redirect allowlist and reject untrusted deep-link destinations.
- Anonymous (guest) sign-in is enabled under D-029 and is a different thing from PostgreSQL's `anon` API role, which stays denied everywhere; RLS tests cover both.

## Security release gate

- RLS/Storage tests for allow and deny cases pass on a clean database.
- No public tables/buckets exist unintentionally.
- Dependency and secret scans pass.
- Auth redirect/deep-link allowlists are staging/production specific.
- Abuse/rate-limit behavior is defined for auth, RPCs, and Edge Functions.
- Account deletion/export path is tested if promised by product policy (deletion: SB2 `T-184`..`T-189`; withdrawal, reset and export: SB3a `T-203`..`T-213` and the PostgREST proof).
