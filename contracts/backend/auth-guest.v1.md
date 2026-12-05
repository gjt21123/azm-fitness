# Guest identity and account-linking contract v1

Status: **Proposed** by SA1b (backend half of SA1, 2026-10-21). It needs the frontend owner's review
before SA1f builds on it, and becomes accepted when SA1f proves the client flows on a device against
the development project. Shared contract: frontend and backend review (AGENTS.md).
Version: `1.0.2` (SA1c, 2026-10-21: the cleanup's active-session exemption is bound to `started_at + 24 h`, the runtime contract's completion cap, per SA1b-D01)
Owner: data/backend owner
Product decision: D-029 (guest first workout + Google). Design: [ADR-0008](../../docs/architecture/adr/0008-guest-and-google-sign-in.md).
Configuration authority: `backend/supabase/config.toml` (`[auth]`, `[auth.rate_limit]`,
`[auth.external.google]`), applied with `supabase config push`. Database authority: migrations
`20261021090001_guest_identity.sql`, `20261021090002_guest_policy_initplan.sql` and
`20261021090003_guest_cleanup_active_window.sql`. Access rules:
[Access matrix](../../docs/architecture/ACCESS_MATRIX.md) (`T-140`..`T-148`). Email flows that stay
unchanged: [auth-email.v1.md](auth-email.v1.md). Operations: [Guest accounts runbook](../../docs/runbooks/GUEST_ACCOUNTS.md).

Compatibility: adding an error code or a configurable value is a minor bump. Changing the cleanup
window, the identity-type predicate, or the meaning of a documented error is breaking and needs an
ADR/RFC update plus an integration session.

## Scope

Supabase Auth (GoTrue) and PostgREST as reached by `supabase_flutter` with the project URL and the
publishable key only. Covered: anonymous sign-in, the guest's data rights, saving progress by linking
an email or a Google identity to the same user id, returning-user sign-in, the identity-conflict
outcome, and the server-side guest retention. Not covered: a server-side merge of two accounts (no
merge in the MVP, ADR-0008 §1), Sign in with Apple, iOS.

## Server configuration (development, applied 2026-10-21)

| Setting | Value | Why |
|---|---|---|
| `auth.enable_anonymous_sign_ins` | `true` | D-029. Pushed after the restrictive policy migration landed (ADR-0008 Consequences). |
| `auth.enable_manual_linking` | `true` | Needed by `linkIdentityWithIdToken` for Google. Email linking with `updateUser` does not need it. |
| `auth.rate_limit.anonymous_users` | `30` / hour / IP | Platform default, kept (ADR-0008 §3: measure before tightening). The runbook decides the staging and production value. |
| `[auth.external.google]` | `enabled = false`, `client_id` and `secret` from `env(...)` | Waits for the owner's OAuth setup (ADR-0008 §4). `GET /auth/v1/settings` shows `external.google = false`. |
| everything in `auth-email.v1.md` | unchanged | Email confirmation stays on for email identities. |

`GET /auth/v1/settings` reports `external.anonymous_users = true`, `external.email = true` and every
other provider `false`.

## Identity types

| Kind | How it is made | JWT | `auth.users` |
|---|---|---|---|
| Guest | `signInAnonymously()` = `POST /auth/v1/signup` with `{}` | `role = authenticated`, `is_anonymous = true` | `is_anonymous = true`, `email` null (the sign-up response's `user.email` is `""`), `raw_app_meta_data = {}`, no `auth.identities` row |
| Permanent | email sign-up (auth-email.v1), a linked email, or Google | `is_anonymous = false` | `is_anonymous = false` |

The client reads the identity type from `Session.user.isAnonymous`. A token without the claim is
treated as permanent by the database (`is not true`).

## What a guest can do

A guest is an owner like any other user (ADR-0008 §2), with exactly one exception.

| Area | Guest | Wire result for a denied call |
|---|---|---|
| reference data, legal documents, catalog, programmes, workouts | read | n/a |
| `profiles`, `user_goals`, `user_equipment`, `user_consents` | own rows, the S09 statement shapes | n/a |
| the six RPCs, the metrics views and `metrics_current_streak` | own data | n/a |
| `user_entitlement_grants` | read own, always empty | n/a |
| `body_measurements` | **denied** for every command, even its own rows | `GET` → `200 []`; `POST` → `403`, `code 42501`, message names `body_measurements_permanent_users_only`; `PATCH`/`DELETE` affect zero rows (`T-142`; not called over the wire) |

The client hides body-measurement entry for guests and offers "save progress" instead. It must not
treat a `403 42501` on this table as an error state for a guest.

## Consent order (interim, ADR-0008 §5)

1. Language choice: local only.
2. The "before you start" screen with **four separate** controls (`age_eligibility`, `health_notice`,
   `terms`, `privacy`) until the legal review answers.
3. `signInAnonymously()`.
4. Immediately, the four `user_consents` inserts in the existing shape:
   `POST /rest/v1/user_consents?on_conflict=user_id,legal_document_version_id` with
   `Prefer: resolution=ignore-duplicates` (a replay answers `201` and inserts nothing; `T-080`).
5. Then the shortened onboarding, the suggested programme and the first workout.

If step 3 or 4 fails (offline, `429`), the client stays on the consent screen and records nothing
locally as a substitute for consent.

## Saving progress (linking, same user id)

Nothing is copied: every owned row keeps its `user_id` (`T-143`). No consent is re-recorded.

| Path | Client call | Server result |
|---|---|---|
| Google (when configured) | `google_sign_in` ID token, then `linkIdentityWithIdToken(provider: google, idToken, accessToken)` = `POST /auth/v1/token?grant_type=id_token` with `link_identity: true` and the guest's bearer token | success: the same user becomes permanent, `is_anonymous = false`. Measured while the provider is disabled: `400`, `error_code = provider_disabled`. The client hides the Google button when no client ID is configured. |
| Email/password | `updateUser(UserAttributes(email: …))` = `PUT /auth/v1/user` with `emailRedirectTo: com.azm.fit://auth/confirm`; after the confirmation link, `updateUser(password: …)` from Settings → Account | GoTrue emails a confirmation link (D-013: no custom SMTP yet, so real delivery is `NOT_RUN`). The password can be set only after the email is verified: measured by SA1f, a guest's `PUT /auth/v1/user {password}` answers `422 validation_failed` ("Updating password of an anonymous user without an email or phone is not allowed"). |

## Identity conflict (no merge)

| Case | Server answer (measured on development) | Client behaviour |
|---|---|---|
| the email already belongs to a permanent account (case-insensitive) | `PUT /auth/v1/user` → `422`, `error_code = email_exists` | warn that this device's guest progress will not move to the existing account; if a workout is active, finish or abandon it first; then sign in to the existing account |
| the Google identity already belongs to another user | `identity_already_exists` (GoTrue's documented code; `NOT_RUN` until Google is configured) | same as above |

After the user confirms, the client signs out of the guest and signs in to the existing account. The
abandoned guest is removed by the cleanup below.

## Returning users

- Email: `signInWithPassword` (`POST /auth/v1/token?grant_type=password`). A wrong password answers
  `400 invalid_credentials` (measured). The S07–S09 confirmation and reset deep links are unchanged.
- Google: `signInWithIdToken(provider: google, idToken, accessToken)` (`NOT_RUN` until configured).
- Signing in replaces the guest session on this device; the guest's data is not merged.

## Guest retention

- `private.delete_idle_guests()` runs daily at 03:17 UTC (pg_cron job `azm_delete_idle_guests`, as
  `postgres`). It deletes an anonymous user when **all** of these are older than 30 days:
  `created_at`, `last_sign_in_at`, every `auth.sessions` `created_at`/`updated_at`/`refreshed_at`,
  and every `workout_sessions` `started_at`/`finished_at`/`updated_at`. It never deletes a permanent
  user. **(SA1c, SA1b-D01)** An `active` workout session exempts a guest only while
  `started_at + 24 h` is still in the future, the runtime contract's completion cap: a guest who
  uninstalled mid-workout is still cleaned up once that session can no longer be completed, instead
  of being protected forever. The `on delete cascade` chain removes every owned row (`T-145`).
- A guest who opens the app refreshes its session at least hourly (`jwt_expiry = 3600`), so only a
  guest that has not opened the app for 30 days is deleted. Its refresh token then fails, and the
  client starts over at the consent screen.
- No client role can call the function (`T-147`).

## Fixtures for the client mock (S18 rule)

`MockBackend` must reproduce, on the same record, what the server answered here. SA1f implemented
and tests each line (`frontend/test/core/mocks/mock_guest_identity_test.dart`):

- a guest session has `isAnonymous = true` and no `profiles` row; linking sets it to false and keeps
  the user id and every row;
- `updateUser(email)` with an email of another account fails `422 email_exists`
  (`AuthFailureReason.emailAlreadyRegistered`), case-insensitively;
- `linkIdentityWithIdToken` and `signInWithIdToken` while Google is disabled fail
  `400 provider_disabled` (`AuthFailureReason.providerDisabled`);
- the `body_measurements` denial has no client counterpart: no `AzmBackend` method and no screen
  reads or writes body measurements yet, so there is nothing to hide or to mock. A future body-data
  screen must hide itself for a guest and treat `403 42501` as "save your progress first".

## Client implementation (SA1f)

- `/welcome` ("before you start") is where a device with no session lands; `/auth` is one tap away
  for a returning user. The four consents are four separate, unticked checkboxes; Start calls
  `signInAnonymously()` then the four consent inserts; a retry after a failed consent write reuses
  the guest. Offline, nothing is kept.
- A guest's onboarding asks level, days and duration only, pre-selected to beginner, 3 days and
  20 minutes, and writes the `general_fitness` goal (the server needs a goal row).
- The save-progress sheet opens on Home after a guest's completed workout is closed, at most once per
  completed workout, and from Settings → Account. It offers Google (only when the build has
  `AZM_GOOGLE_WEB_CLIENT_ID`) and email, and shows the no-merge conflict warning.

The live transcript is in `docs/handoffs/evidence/sa1b/guest-live.txt`.
