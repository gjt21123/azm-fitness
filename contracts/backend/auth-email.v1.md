# Authentication email and deep-link contract v1

Status: Proposed by S08 (backend-owned); the frontend (S07 screens, S09 integration) consumes it. Becomes accepted when S09 proves the two flows end to end against the development project.
Version: `1.0.1` (SA1b, 2026-10-21: notes the D-029 change; no email flow changed)
Owner: data/backend owner
Configuration authority: `backend/supabase/config.toml` (`[auth]`, `[auth.email]`, `[auth.rate_limit]`) applied with `supabase config push`; email templates under `backend/supabase/templates/`. Product decision: D-001 (email + password only). Security baseline: [Security and privacy](../../docs/architecture/SECURITY_AND_PRIVACY.md) "Authentication email". Open decision: D-013 (custom SMTP provider and sending domain).

Compatibility: adding a template variable, an allow-listed URL or a documented error code is a minor bump. Changing a deep-link path or query shape, the password policy, a token lifetime the client relies on, or the meaning of an error code is breaking and needs an RFC plus an integration session.

## Scope

Supabase Auth (GoTrue) as reached by `supabase_flutter 2.17.2` with the project URL and publishable key. No OTP code entry, magic link or phone sign-in exists (D-001); guest (anonymous) sign-in and Google linking are specified separately in [auth-guest.v1.md](auth-guest.v1.md) (D-029), and this contract still governs every email flow, including the confirmation link a guest receives when it links an email; the server configuration below disables every provider except email/password and keeps email confirmation mandatory. Anything not listed here (email change, reauthentication, MFA, invites, SSO) is out of MVP scope and unconfigured.

## Server configuration (development, applied 2026-09-04)

| Setting | Value | Why |
|---|---|---|
| `auth.site_url` | `com.azm.fit://auth` | Base of the app deep links; the default `redirect_to` when the client passes none. The scheme is the provisional D-008 bundle id (S08-D01). |
| `auth.additional_redirect_urls` | `com.azm.fit://auth/confirm`, `com.azm.fit://auth/reset` | Exact allow-list; any other `redirect_to` silently falls back to `site_url`. |
| `auth.enable_signup`, `auth.email.enable_signup` | `true` | Self-service sign-up. |
| `auth.email.enable_confirmations` | `true` | No session until the confirmation link is used. |
| `auth.sms.enable_signup`, every `auth.external.*` except Google (still `false`), `auth.mfa.*` | `false` | D-001 exclusions. **Superseded for anonymous sign-in by D-029 (2026-10-21):** `auth.enable_anonymous_sign_ins` and `auth.enable_manual_linking` are now `true` and Google is configured but disabled; see [auth-guest.v1.md](auth-guest.v1.md). `GET /auth/v1/settings` now shows `external.email = true`, `external.anonymous_users = true` and everything else `false`. |
| `auth.minimum_password_length` | `8`, `password_requirements = ""` | Length over composition; equals the S07 client rule (S08-D03). |
| `auth.jwt_expiry` | `3600` s | Access token lifetime; the client refreshes silently. |
| `auth.enable_refresh_token_rotation`, `refresh_token_reuse_interval` | `true`, `10` s | Refresh tokens are single-use; no forced session timebox or inactivity logout in MVP. |
| `auth.email.otp_expiry` | `3600` s | Confirmation and reset links are valid for one hour. |
| `auth.email.otp_length` | `8` | The code is never rendered (only its hash travels in links). |
| `auth.email.max_frequency` | `1m0s` | Minimum gap between two emails to the same user (resend throttle). |
| `auth.email.secure_password_change` | `false` | The reset flow updates the password right after the recovery link (see below); reauthentication would break it. |
| `auth.email.double_confirm_changes` | `true` | Platform default; email change is out of MVP scope. |
| `auth.rate_limit.sign_in_sign_ups` | `30` / 5 min / IP | Platform default. |
| `auth.rate_limit.token_verifications` | `30` / 5 min / IP | Platform default. |
| `auth.rate_limit.email_sent` | `2` / hour (project-wide) | Platform default; the value only becomes configurable with custom SMTP (D-013). |

## Flows

Every link in an AZM email is `{{ .ConfirmationURL }}`: GoTrue's own verify endpoint (`https://<ref>.supabase.co/auth/v1/verify?token=<hash>&type=<type>&redirect_to=<deep link>`). GoTrue consumes the token server-side and redirects the browser to the allow-listed deep link, so the flow is identical with the platform default templates (development today) and with the branded templates (once custom SMTP exists). The client never receives a raw token or token hash and never calls `verifyOTP` (S08-D02).

### Sign-up and confirmation

1. `POST /auth/v1/signup` `{email, password}` with `emailRedirectTo = com.azm.fit://auth/confirm`. Response `200` with a user whose `email_confirmed_at` is null and no session. An email that already has a confirmed account also answers `200` with an obfuscated user (`identities: []`) and sends nothing: GoTrue's enumeration protection. The client therefore always shows "check your inbox" after sign-up and never a "this email is taken" message.
2. The confirmation email (type `signup`, subject below) carries the verify link.
3. Tapping the link verifies the token and redirects to `com.azm.fit://auth/confirm` with a session: `?code=<pkce code>` when the client started the sign-up with PKCE (the `supabase_flutter` default), otherwise `#access_token=…&refresh_token=…&expires_in=3600&token_type=bearer&type=signup`. `supabase_flutter` exchanges either form automatically through its deep-link observer and emits `AuthChangeEvent.signedIn`.
4. A used, expired or malformed link redirects (`303`) to the same deep link with the fragment `#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired&sb=` (proven on development); the client shows the "link expired" state and offers "resend". A `redirect_to` outside the allow-list is replaced by `site_url`, so the app must also accept `com.azm.fit://auth/` with the same fragment.
5. Sign-in before confirmation: `POST /auth/v1/token?grant_type=password` answers `400 email_not_confirmed`.
6. Resend: `POST /auth/v1/resend` `{type: "signup", email}` answers `200 {}` (also for an already confirmed or unknown address, sending nothing) or `429 over_email_send_rate_limit`; the response never reveals whether the address exists.

### Sign-in and sign-out

- `POST /auth/v1/token?grant_type=password` `{email, password}` → `200` with `access_token`, `refresh_token`, `expires_in`, `user`. Wrong password or unknown email → `400 invalid_credentials` (same message for both).
- `POST /auth/v1/logout` with the bearer token answers `204` and revokes the session and refresh token; the access token stays cryptographically valid until `jwt_expiry`, so the client clears local state itself regardless of the response.

### Password recovery and reset

1. `POST /auth/v1/recover` `{email}` with `redirectTo = com.azm.fit://auth/reset` → `200` whether or not the address exists (`429` when throttled).
2. The recovery email (type `recovery`) carries the verify link; tapping it redirects to `com.azm.fit://auth/reset` with a session as in the confirmation flow and `type=recovery`; `supabase_flutter` emits `AuthChangeEvent.passwordRecovery`.
3. The client shows the new-password form and calls `PUT /auth/v1/user` `{password}` with that session (`updateUser`). `weak_password` applies; success answers `200` with the user and all other sessions of the user are revoked by the platform default.
4. The old password stops working immediately (`400 invalid_credentials`).

## Deep links the client owns

| Path | Registered as | Arrives with | Client action |
|---|---|---|---|
| `com.azm.fit://auth/confirm` | `frontend/lib/app/router/routes.dart` `authConfirmPath` | `?code=` or `#access_token=…&type=signup`, or `error_code=otp_expired` | let `supabase_flutter` establish the session, then route to onboarding or home; on error show the expired-link state |
| `com.azm.fit://auth/reset` | `authResetPath` | `?code=` or `#access_token=…&type=recovery`, or `error_code=otp_expired` | show the new-password form bound to the recovery session |

Native registration (Android intent filter for scheme `com.azm.fit`, host `auth`; iOS `CFBundleURLSchemes`) is S09's task. Staging and production may move to `https` App Links / Universal Links once a domain exists; that is a new allow-list entry (minor) as long as the path and query shapes stay the same.

## Email templates

One template per type, bilingual in a single message (Arabic first, right-to-left; then English). GoTrue has no per-user locale, so the message is not localized per user; the client's locale does not affect the email. Variables used: `{{ .ConfirmationURL }}` only. `{{ .Token }}` (the raw OTP code) is never rendered, so no email can be used for code entry (D-001). Files: `backend/supabase/templates/*.html`; subjects in `backend/supabase/config.toml`.

| Type | Subject | Body (summary) |
|---|---|---|
| `confirmation` (sign-up) | `تأكيد بريدك في عزم \| Confirm your AZM email` | welcome, one link, "valid for one hour, single use, ignore if not you" |
| `recovery` (password reset) | `إعادة تعيين كلمة مرور عزم \| Reset your AZM password` | request notice, one link, "valid for one hour, single use; current password unchanged if ignored" |
| `magic_link` | `عزم لا يستخدم روابط الدخول \| AZM does not use sign-in links` | no link and no code: neutralises `POST /otp` and `/magiclink`, which GoTrue cannot switch off separately |
| `invite`, `email_change`, `reauthentication` | platform default | unused in MVP |

Platform constraint recorded on 2026-09-04: `supabase config push` rejected the whole auth update with "Email template modification is not available for free tier projects using the default email provider" for the development project. The template sections are therefore committed but commented out in `config.toml`, and the development project sends the platform default English templates (`Confirm your signup` / `Reset your password`, same `{{ .ConfirmationURL }}` link). They become active on the first project that has custom SMTP (D-013) by uncommenting the sections (or copying them into that project's `[remotes.<name>]` override) and pushing again.

## SMTP requirement (D-013)

- Development: the platform default provider (`noreply@mail.app.supabase.io`). It is enough for integration proofs but limited to 2 emails per hour project-wide, offers no template customization on the free plan, and Supabase reserves the right to restrict delivery to team addresses. S09's end-to-end proof must budget for that limit (one sign-up plus one recovery per hour).
- Staging and production: custom SMTP with a verified AZM sending domain is mandatory before external beta (security baseline). Configure it as `[auth.email.smtp]` with `enabled = true`, `host`, `port`, `user`, `sender_name`, `admin_email` and `pass = "env(SUPABASE_AUTH_SMTP_PASS)"` inside the `[remotes.<name>]` section of that project; the secret lives only in the owner's environment or the CI secret store. Agents never enter SMTP credentials. Raise `auth.rate_limit.email_sent` (for example `30`) in the same change.
- Sender identity, DKIM/SPF/DMARC and the domain are the D-013 decision; the templates and links above do not change with the provider.

## Error surface

GoTrue answers `{"code": <http>, "error_code": <string>, "msg": <text>}`; `supabase_flutter` raises `AuthException(message, statusCode, code)`. The client maps `code` in `frontend/lib/features/auth/domain/auth_failure.dart` (frontend-owned; this table is the server side it must match).

| `error_code` | HTTP | Raised by | Client reason | Proven on development |
|---|---|---|---|---|
| `weak_password` | 422 | signup, update user | `weakPassword` (`weak_password.reasons` lists `length`) | yes (signup and `PUT /user`) |
| `email_address_invalid` | 400 | signup, recover | `invalidEmail` (also for reserved domains such as `example.com`) | yes |
| `validation_failed` | 400 | any endpoint with a missing or malformed field | `invalidEmail` | yes |
| `invalid_credentials` | 400 | password grant | `invalidCredentials` | yes |
| `email_not_confirmed` | 400 | password grant before confirmation | `emailNotConfirmed` | yes |
| `user_already_exists` / `email_exists` | 422 | signup only when confirmations are off, or `PUT /user` email change | `emailAlreadyRegistered`; never returned by sign-up under this configuration (enumeration protection) | n/a |
| `otp_expired` | 403 | verify with a used, expired or unknown token; also delivered as `error_code=otp_expired` on the deep link | `linkExpired` | yes (unknown hash, and replay of a consumed confirmation or recovery link) |
| `over_email_send_rate_limit` | 429 | signup, recover, resend beyond `email_sent` or `max_frequency` | `tooManyRequests` | yes |
| `over_request_rate_limit` | 429 | sign-in/sign-up or verification bursts per IP | `tooManyRequests` | not triggered |
| `bad_json`, `unexpected_failure`, 5xx | 400 / 500 | malformed body, platform failure | `unknown` / `server` | not triggered |

Sign-up of an existing confirmed email is `200` with `identities: []`, not an error; the client must not infer "already registered" from it.

## Server-side checks that follow authentication

Proven over PostgREST with the synthetic user's JWT on 2026-09-04: profile upsert `201` then `200` on replay (`Prefer: resolution=merge-duplicates`, `on_conflict=user_id`), goal/equipment delete `204` + insert `201`, consents `201`, completion `PATCH` `200` with the server stamp, replayed completion keeps the stamp, a non-existent consent version answers `422 CONSENT_VERSION_NOT_CURRENT`, and the anon role gets `401 42501` on `profiles`. The onboarding writes after sign-in are governed by [Data access v1](data-access.v1.md) and [Error codes v1](error-codes.v1.md), unchanged: `CONSENTS_MISSING` and `ONBOARDING_INCOMPLETE` (`PT412`, HTTP 412) from the profile trigger, `CONSENT_VERSION_NOT_CURRENT` (`PT422`, HTTP 422) from the consent trigger. pgTAP `T-080` to `T-082` (`backend/supabase/tests/database/210_onboarding_sequence.sql`) prove the exact S07 statement shapes and their replay behaviour on the applied schema.

## Client obligations (for S09)

1. Pass `emailRedirectTo: 'com.azm.fit://auth/confirm'` to `signUp` and `redirectTo: 'com.azm.fit://auth/reset'` to `resetPasswordForEmail`; any other value falls back to `site_url`.
2. Do not call `verifyOTP` with a bare `token`: the endpoint requires `email + token` (code entry, excluded by D-001) or `token_hash`, and this contract never delivers either to the app. Replace `confirmEmail(token)` by handling `AuthChangeEvent.signedIn` from the deep link, and `resetPassword(token, newPassword)` by `updateUser(password)` after `AuthChangeEvent.passwordRecovery`.
3. Register the `com.azm.fit://auth/*` scheme natively and keep `supabase_flutter`'s deep-link session detection enabled (the default).
4. Treat sign-up `200` as "confirmation email sent" in every case; keep the resend action and map `429` to the throttled state.
5. Insert consents with `ignoreDuplicates: true` **and** `onConflict: 'user_id,legal_document_version_id'` (`POST /rest/v1/user_consents?on_conflict=user_id,legal_document_version_id` with `Prefer: resolution=ignore-duplicates`). Proven on development: without the `on_conflict` target PostgREST resolves duplicates on the surrogate primary key `id` and a retried insert still fails with `23505`; with it the replay answers `201 []`. `user_goals` and `user_equipment` have composite primary keys, so `ignoreDuplicates` alone is enough there.
6. Client-side password validation stays at 8 characters minimum; a server-side tightening needs the same wave to update the client rule.
