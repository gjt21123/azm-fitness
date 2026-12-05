# ADR-0008: Guest first workout, Google Sign-In and deferred email confirmation

- Status: **Accepted** (product owner, 2026-10-20). §5's consent order is accepted as the **interim** order: the external legal review is still open and may change it, so SA1 keeps four separate consent controls until it answers.
- Date: 2026-10-16
- Owners: product owner (decision D-029); backend/data owner and frontend owner (review); external legal reviewer (consent order, §5)
- Supersedes on acceptance: the auth parts of D-001, D-015 and D-019; amends `SECURITY_AND_PRIVACY.md` (anonymous column) and `ACCESS_MATRIX.md` (new restrictive policy and tests)
- Implemented by: session `SA1` (integration) in `docs/delivery/SESSIONS.md`
- Amended: §5 step 4, 2026-10-29 (D-056 PAR1-Q1): guests answer the onboarding questions, kept on the phone until sign-up. See the amendment note at the end of §5.

## Context

On 2026-10-16 a four-lens audit (coordinator summary and market report, untracked, under
a private audit folder) measured about 19 taps and 9 screens from install to the first
exercise, with two blocking gates. One of them is a mandatory email confirmation before any workout.
D-013 (custom SMTP) is still undecided, so a real user outside the project team never receives that
email at all. The market leader on Saudi Google Play reaches a first workout in under a minute and
asks for no account. The owner answered the coordinator directly the same day: **adopt "guest +
Google"** (D-029). A new user starts the first workout without an account. Afterwards the app asks
them to save progress with Google Sign-In or email/password, so email confirmation moves after the
first value.

The constraints this ADR has to respect:

- `backend/supabase/config.toml` sets `enable_anonymous_sign_ins = false` and
  `enable_manual_linking = false`, and enables no external provider (S08, D-001).
- Every policy in `ACCESS_MATRIX.md` is written `to authenticated` with `user_id = (select auth.uid())`,
  and the `anon` role has no privilege on any application object (principle 2, D-015).
- Enrolment requires a completed onboarding. Completion requires the four current consents
  (`terms`, `privacy`, `health_notice`, `age_eligibility`), a goal, a fitness level and the training
  days (`T-004`, `T-108`). Today these consents are given in onboarding, after the account exists and
  before any workout.
- The development project `<dev-project-ref>` answered NXDOMAIN on 2026-10-16 (audit lens 04), so
  nothing in this ADR can be proven live until a development project is reachable again.

Verified on 2026-10-16 against the Supabase documentation (Anonymous Sign-Ins, Identity Linking, Dart
`signInWithIdToken`/`linkIdentityWithIdToken`), not assumed:

1. An anonymous user is a real `auth.users` row. It uses the **`authenticated`** Postgres role, not
   `anon`, and its JWT carries `is_anonymous: true`. The documented way to tell anonymous and
   permanent users apart in RLS is `(select (auth.jwt()->>'is_anonymous')::boolean)`, written as a
   **restrictive** policy so that it cannot be bypassed by another permissive policy.
2. Converting an anonymous user to a permanent one **keeps the same user id**. Email is added with
   `updateUser(email)`, the password only after the email is verified. OAuth is added with
   `linkIdentity`, or natively in Flutter with `linkIdentityWithIdToken(provider: google, idToken,
   accessToken)`. Manual linking must be enabled.
3. Supabase does not merge two users. If the identity already belongs to an existing account, the
   application must resolve the conflict itself.
4. Anonymous sign-in has an IP rate limit (default 30 per hour). Supabase recommends CAPTCHA/Turnstile
   against database-growth abuse. **No automatic cleanup of anonymous users exists**; the docs give a
   SQL delete instead.

## Decision

### 1. Identity model

- First launch creates an **anonymous Supabase user** (`signInAnonymously()`), but only after the
  consent step in §5. Every row the guest writes (profile, goals, consents, enrolment, sessions, set
  logs) is owned by that user id through the existing policies and RPCs. No local-only shadow store is
  built: the server path S15 proved stays the only path.
- **Saving progress is linking, not migrating.** Google: `linkIdentityWithIdToken` with the
  `google_sign_in` ID token. Email/password: `updateUser(email)`, then the password after the
  confirmation link. The user id does not change, so nothing is copied and every row carries over.
  Offline active-workout recovery (ADR-0004) is unaffected, because the local session document is
  keyed by session id and the owner id does not change.
- The prompt to save progress appears **after the first completed workout** (completion screen) and
  can be dismissed. It reappears at most once per later completed workout and in Settings → Account.
  It never blocks a workout.
- **Returning users** ("I already have an account") sign in with Google (`signInWithIdToken`) or with
  email/password (`signInWithPassword`). The S07–S09 confirmation and reset deep links stay as they
  are for email accounts.
- **Identity conflict** (the Google identity or email already belongs to a permanent account, for
  example a returning user on a new device): there is **no merge in the MVP**. The app warns that this
  device's guest progress will not move to the existing account. If a workout is active, the user must
  first finish or abandon it. The app then signs in to the existing account. The orphaned guest is
  removed by the cleanup in §3. A server-side merge RPC is a later RFC, because it is a
  `security definer` write across two users and needs its own threat review.
- **Email confirmation** is required only to finish linking an email identity (Supabase does not allow
  a password before verification). It therefore still needs D-013 (custom SMTP) before external beta.
  Google linking needs no email.

### 2. RLS impact, table by table

Anonymous users already pass every `to authenticated` policy, so **enabling anonymous sign-in changes
access without any migration**. This is why the switch must not be turned on before `SA1`'s
migration and tests land. Each object in `ACCESS_MATRIX.md` was reviewed:

| Objects | Guest (`is_anonymous = true`) | Change |
|---|---|---|
| `profiles`, `user_goals`, `user_equipment`, `user_consents`, `legal_document_versions` | allowed, own rows only, as today | none; onboarding and consents must work for guests |
| `goals`, `equipment`, `muscle_groups` and their translations | read | none |
| exercise catalog (`exercises`, `exercise_releases` and children, `media_assets`, `exercise_media`), `storage.objects` in `exercise-media` | read, published/retired only | none. **D-015 is narrowed:** "signed out" now means *no session at all* (the `anon` role), which stays denied everywhere; a guest has a session |
| programs and workouts (`programs`, `program_releases`, `program_days`, `workouts`, `workout_releases` and children) | read | none |
| `program_enrollments`, `workout_sessions`, `session_exercises`, `set_logs` and the six RPCs | own rows; RPC writes allowed | none. Guests can be blocked from a release only by its entitlement (ADR-0009), never by identity type |
| metrics views and `metrics_current_streak` | own data through the invoker | none |
| `entitlement_definitions`, `program_release_entitlements`, `free_access_state` | read | none |
| `user_entitlement_grants` | read own (always empty for a guest, see ADR-0009) | none |
| `body_measurements` | **denied** | new **restrictive** policy on select/insert/update/delete: `(select (auth.jwt()->>'is_anonymous')::boolean) is not true`. Body data is optional (D-011), not needed for first value, and the most sensitive personal data in the schema. It should not sit in throwaway accounts that the cleanup deletes |
| `private.*`, the import functions, `runtime_config`, `release_events` | none | none |
| future billing/purchase objects (ADR-0009) | denied | permanent users only, by the same restrictive predicate |

The predicate uses `is not true` rather than `is false`, so a token without the claim is treated as
permanent. That matches the current behaviour of every user created before this change. The grant
inventory (`P-002`) is unchanged. The `security definer` count (`P-005`) stays at six unless ADR-0009
adds a function.

### 3. Abuse, rate limits and cleanup

- `[auth.rate_limit] anonymous_users`: keep the IP limit, but **measure before tightening**. Saudi
  mobile carriers use carrier-grade NAT, so many real users can share one IP and the default of 30 per
  hour can lock out legitimate first launches. `SA1` records the chosen value and its reason in
  `config.toml`.
- **CAPTCHA:** Supabase supports hCaptcha/Turnstile for anonymous sign-in, but a visible challenge on
  first launch defeats the purpose of this decision. Proposed: no CAPTCHA at beta, with growth of
  `auth.users` where `is_anonymous` watched by the operator runbook. An invisible Turnstile is added
  when a threshold is crossed (the threshold is set in `SA1`'s runbook).
- **Cleanup of orphaned guests:** a scheduled trusted job (`postgres`, inside `private`, never
  client-callable) deletes users where `is_anonymous` is true and **no session has been refreshed for
  30 days**. Age alone (`created_at`) is not the test, because that would delete a guest who trains
  every day without saving. The exact `auth.sessions` activity column is verified by `SA1` before use.
  The existing cascade (`T-071`) removes every owned row. The 30-day window is disclosed in the guest
  copy and the privacy policy, and is subject to the legal review (§5).
- Guests receive no entitlement grant, can start no purchase and get no founders' membership (ADR-0009).
  Mass-creating guests therefore gains an attacker nothing beyond the free tier.
- Account deletion (D-024, SB2) applies to guests as well: deleting a guest deletes its anonymous user.

### 4. Google OAuth prerequisites (owner actions, none in Git)

Android first; iOS later.

1. A Google Cloud project for AZM and an **OAuth consent screen**: app name, support email and a
   **public privacy-policy URL**. That URL does not exist yet; it overlaps with the public web link
   S21 must ship for D-024. Scopes are `openid`, `email` and `profile` only. Before external users can
   sign in, the publishing status must be set to *In production*.
2. A **Web application** OAuth client ID. It is passed as `serverClientId` to `google_sign_in`, and
   Supabase verifies the ID token's audience against it.
3. An **Android** OAuth client ID for package `com.azm.fit` (D-008, still provisional) with the
   **SHA-1** of each signing key in use: the debug keystore, the upload key and the Play App Signing
   key. Today the release build is debug-signed (SF0/SF1 known issue), so the production SHA-1s only
   exist after S21's signing setup. Until then, Google Sign-In works on debug builds only.
4. In Supabase, per environment: the Google provider enabled, the Web client ID (and later the iOS
   client ID) as authorised client IDs, and the client secret stored in Supabase or in
   `env(...)`-referenced CLI variables, **never in `config.toml` or Git**. Also
   `enable_anonymous_sign_ins = true` and `enable_manual_linking = true`, applied with
   `supabase config push` after `SA1`'s migration (ADR-0006 workflow).
5. **iOS later:** an iOS client ID, the reversed client ID URL scheme in `Info.plist`, and a Mac or
   macOS CI (already a standing blocker). App Store guideline 4.8 probably requires Sign in with Apple
   as an equivalent option once Google is offered. This is **not verified here** and must be checked
   against the live guideline before any iOS submission.

### 5. Privacy, PDPL and consent order

Today the four consents are recorded during onboarding, after an account exists and before any
workout. A guest has no email, but the guest is still a data subject: the anonymous user id, IP logs
at Supabase, workout logs and onboarding answers are personal data, and workout logs may count as
health-related data under PDPL. **Proposed order**, which keeps every consent before the first
server-side processing of the user's data:

1. Language choice (local only, nothing sent).
2. A single "before you start" screen: confirm being 16 or older (`age_eligibility`), acknowledge the
   health notice (`health_notice`), and accept the terms and privacy policy (`terms`, `privacy`), with
   links to the full texts. The guest-data retention window (§3) and Google as an optional identity
   provider are named in the privacy text.
3. Only then `signInAnonymously()`, immediately followed by the four `user_consents` inserts (the
   existing `on_conflict` contract, `T-080`). If the network is unavailable, the app waits on this
   screen and records nothing locally as a substitute for consent.
4. A shortened onboarding (level, days, duration; D-026), a suggested programme, then the first
   workout.
5. Linking an identity (§1) records **no new consent**, because the documents do not change. It brings
   in the Google email and name, which Supabase stores in `auth.identities`. AZM does not copy them into
   `profiles` (data minimisation).

**Amendment to step 4 (2026-10-29, D-056 PAR1-Q1; recorded by DOC9, implemented by ONB2).** This note
records a decision that was already taken; it changes nothing else in this section. Step 4 now reads: **the
onboarding questions an account answers, without the account's age and consent steps** (gender, focus
areas, goal, level, activity, weekly goal, weight and height), each skippable to its default, then the
suggested plan and Day 1. The age attestation and the four consents stay in step 2, before
`signInAnonymously()` and before any answer, so the consent order of steps 1–3 is unchanged. The answers
the server keeps for every account (level, training days, goal, first day of the week) go to the anonymous
account's rows, as before. Gender, focus areas, activity, weight and height stay on the phone until sign-up,
and they survive linking because the user id does not change (§1). Defaults: 4 training days, Sunday first,
75 kg and 175 cm (D-056 Q12, D-057 SC-1, RFC-0010 §H).

Consequences for SA1f:

- **SA1f-D02 is retired.** It pre-selected beginner, 3 days and 20 minutes to keep an 8-tap budget. Now the
  level is asked, the days default to 4 and the session stays 20 minutes. The measured guest path to the
  first workout grows from 8 to at most 15 taps: 5 on the welcome screen, 7 questions, START NOW and Start,
  plus "Maybe later" on a phone whose OS was never asked about notifications.
- **SA1f-D03 still holds:** `general_fitness` is written when no goal is chosen.

Sources:

- the decision: `docs/product/OPEN_DECISIONS.md` D-056 (2) Q1;
- the question: the private design captures Q1 and row ONB2;
- the implementation note: ONB2 handoff `docs/handoffs/ONB2-onboarding-parity.md`, implementation `46656a6`.
  At this note's commit that handoff is on `codex/onb2-onboarding-parity` and not yet merged.

**Legal-review dependency (blocking acceptance of §5, not of the rest):** the external PDPL review
already open in `SECURITY_AND_PRIVACY.md` must confirm (a) that one combined screen is valid consent or
that the four acknowledgements must stay separate controls, (b) the lawful basis and retention period
for guest data, including the 30-day cleanup, (c) the 16–17 limited-capacity question, which this
change does not resolve, (d) whether workout logs are sensitive (health) data, and (e) disclosure of
Google as a processor and the Data Safety form changes. Until that answer, `SA1` builds the screen with
four separate checkboxes (the conservative reading) and the existing placeholder legal copy.

### 6. Test plan (pgTAP over `runtests()` plus the client E2E)

Identities: the existing `ANON`, `A` and `B`, plus a new guest `G` and guest `H`. The JWT claims are
set as `authenticated` with `is_anonymous: true`, and `auth.users.is_anonymous` is true. New ids start
at `T-140` (the next free block after `T-138`).

Positive cases:

- `G` completes the `T-080` onboarding sequence, reads the catalog and programmes, enrols in a free
  release, and starts, records and completes a workout. The metrics read `G`'s own history.
- Converting `G` to permanent on the same uid (set `is_anonymous = false` and drop the claim) keeps
  every row readable with no copy, and `G` can then write `body_measurements`.
- The cleanup job deletes a guest idle for over 30 days, and the `T-071` cascade leaves no orphan in any owned
  table.

Negative cases:

- `G` cannot read `H`'s or `A`'s rows, and `A` cannot read `G`'s (mirrors `T-001`/`T-041`).
- `G` is denied select/insert/update/delete on `body_measurements`, even though a permissive owner
  policy exists (this proves the restrictive policy).
- `ANON` stays denied everywhere (`T-008`, `T-132` unchanged).
- `G` cannot insert or update `user_entitlement_grants` (`T-020` for a guest).
- The cleanup never deletes a permanent user, a guest with a session refreshed within 30 days, or a
  guest with an active workout session.
- `P-001`..`P-008` still pass with the updated expected counts.

Client (`SA1`, on a device or emulator against a reachable development project):

- Install → first set in no more than 8 taps with no email.
- Complete the workout → link Google → kill and relaunch → the history is intact under the same user
  id.
- The conflict path with an existing Google account shows the warning, and no guest data is lost
  without it.
- The email link path waits for the confirmation link.
- Arabic RTL and English LTR, with loading, empty, error, success and offline states on every new
  screen.

## Alternatives considered

- **Keep D-001 and only fix SMTP (D-013).** This removes the dead email but keeps the wall before first
  value, which is the measured problem. Rejected by the owner.
- **Local-only guest mode with an upload on sign-up.** No server data for unsaved users, but it needs a
  second persistence and sync path for profile, enrolment and sessions, plus a migration step at
  sign-up. That doubles the code S15 proved and invents conflict rules. Rejected: anonymous users keep
  one path, and linking moves nothing.
- **Google only, no email/password.** Simpler, but it excludes users without a Google account on the
  device, and existing email accounts already exist. Rejected; email stays for linking and sign-in.
- **Phone OTP.** Excluded by D-001 ("D1 — no OTP"), which the owner did not reopen, and it costs per
  SMS.

## Consequences

- Positive: no email before first value; no data migration on save; the RLS change is a single
  restrictive policy; `anon` stays fully closed.
- Negative: `auth.users` grows with abandoned guests, so the cleanup job is mandatory, not optional.
  The identity-conflict case loses guest progress in the MVP (stated, not hidden). Google adds a
  third-party identity provider to the privacy surface.
- Operational: the Google client secret and the SHA-1 set are per environment (ADR-0006, S21). Enabling
  anonymous sign-in **before** the restrictive policy lands would expose `body_measurements` to guests,
  so `SA1` must apply the migration first and `config push` second, and the runbook says so.
- Reversal: setting `enable_anonymous_sign_ins = false` stops new guests. Existing guests keep their
  sessions until expiry and are then cleaned up. The restrictive policy is harmless to keep.

## Evidence and review

- Supabase docs read on 2026-10-16: `guides/auth/auth-anonymous`, `guides/auth/auth-identity-linking`,
  `reference/dart/auth-signinwithidtoken`.
- Required reviewers: backend/data owner (RLS, cleanup job, config), frontend owner (flow, l10n, RTL),
  external legal reviewer (§5), and the product owner, who accepts.
- Acceptance date: **2026-10-20**. The product owner accepted it in the coordinator session ("موافق على ADR-0008 و ADR-0009"). The backend/data and frontend reviews happen at SA1's merge gate; the legal review of §5 is pending.
