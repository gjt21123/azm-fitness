# ADR-0009: Freemium with a founders' membership (amends ADR-0005)

- Status: **Accepted** (product owner, 2026-10-20), with the free/Premium mapping and the launch prices as written below. Price **testing** stays blocked on D-009.
- Date: 2026-10-16
- Owners: product owner (decision D-030); backend/data owner and frontend owner (review)
- Amends on acceptance: ADR-0005 ("all MVP content is free", "the MVP mapping stays empty"). It replaces D-018's 12-month all-free window and the "payments out of MVP" half of D-002. It reactivates PAY-01..05 from D-022.
- Implemented by: `SE1` (backend: entitlement mapping and founders' grant job), `SP1` (frontend: paywall UI), and a later billing session (Play Billing with RTDN), all in `docs/delivery/SESSIONS.md`

## Context

D-018 makes everything free for 12 months from launch through the global window
`private.runtime_config.free_access_until`. The 2026-10-16 market lens (report `03-market.md` §5,
untracked, under a private audit folder) argued that a year with no paywall is a year with no
willingness-to-pay signal. It also argued that turning a base used to a free product into a paid one
invites one-star reviews. On 2026-10-16 the owner chose **"Freemium + founders' membership"**
(D-030): a permanent free tier; Premium free for 3 months for users who install in the first 60 days,
through the existing trusted entitlement grants (ADR-0005); then a paywall. The test prices are about
149–179 SAR annual, 29.99 SAR monthly, and a 7-day trial on the annual plan only.

What exists today and is reused unchanged:

- `entitlement_definitions` with the seeded `premium` key.
- `program_release_entitlements`: at most one requirement per release; absence means free.
- `user_entitlement_grants`: `source_type` is one of `manual_admin`, `promotion` or `billing_provider`.
  It has a unique key on `(source_type, source_reference, entitlement_id)`, and no Data API role can
  write it.
- `private.has_effective_entitlement` and `private.can_access_program_release`, re-checked by
  `enroll_in_program` and inline by `start_workout` (`T-022`, `T-110`, `T-121`).
- `public.free_access_state` and the client read path (G-07, S17).

The constraints:

- `program_release_entitlements` is a **release child guarded by `private.guard_release_child()`**.
  A requirement therefore cannot be attached to an already-published release (ADR-0003).
- ADR-0005 requires a monetisation decision on effective dates and grandfathering before any
  requirement is added.

## Decision

### 1. Entitlement model

- **One entitlement, `premium`.** No new definition is added, and compound `ANY`/`ALL` rules stay
  excluded (ADR-0005).
- **Gating is content data, not schema.** A Premium programme is a programme whose **new release**
  carries a `program_release_entitlements` row pointing to `premium`. The row is published through the
  reviewed import (S14 `p_allow_new_release`). This retires the old free release and publishes release
  `n+1` with the requirement. The guard on published children stays as it is.
- **Grandfathering follows from ADR-0003 and S14-D06, with no special code.** A user enrolled in the
  old, free release keeps it: it is now `retired`, it still serves the enrolment, and it has no
  requirement, so `start_workout` keeps succeeding until the enrolment ends. New enrolments get the
  gated release. The effective date of gating is the publish time of the gated release. This is the
  "effective dates and grandfathering" rule ADR-0005 asked for.
- **Grant sources:**
  - `promotion` for the founders' membership (§2).
  - `billing_provider` for verified store purchases and trials (§4, a later session).
  - `manual_admin` for support corrections.

  Every source writes through a trusted path only. Flutter keeps reading effective access and never
  grants it.
- **`free_access_until` (D-018) is unset at launch**, so `free_access_state` reads null. The mechanism
  and its tests (`T-120`..`T-122`, `T-135`) are kept as an operator switch for a global promotion,
  such as a Ramadan week. It is no longer the launch model.

### 2. Founders' membership and the grant job

- **Eligibility:** the account's `auth.users.created_at` (first launch, which under ADR-0008 is the
  guest's creation) falls inside the founders' window `[launch, launch + 60 days)`. The account must be
  **permanent** (`is_anonymous` false), because a grant on a throwaway guest could never be restored
  and would be an abuse target. The offer is then also the reason to save progress: "save your progress
  and get Premium for 3 months".
- **Grant:** `premium`, `source_type = 'promotion'`, `source_reference = 'founders-v1:' || user_id`,
  `valid_from = now()` at grant time, and `valid_until = valid_from + interval '3 months'` (calendar
  months, in UTC `timestamptz`). Because of the unique key, any number of retries produces exactly one
  grant per user (idempotent).
- **Configuration:** three `private.runtime_config` keys, managed in Studio exactly like
  `free_access_until`: `founders_window_start`, `founders_window_end` and `founders_grant_months`. The
  launch date sets the first two, so no code change is needed when the launch slips.
- **Trigger and job:** a `private` function, owned by `postgres` with `search_path = ''`, issues the
  grant. It runs in two places:
  - from a trigger on `auth.users`, when a row becomes permanent inside the window (so a guest who links
    Google sees Premium at once);
  - from a scheduled reconciliation, as a backstop for missed events and for the backfill on day 1.

  `SE1` verifies, before relying on the trigger, that it is permitted and safe on the `auth` schema in
  the target project. If it is not, the reconciliation alone runs at a short interval, and the brief
  latency is stated in the UI copy. No new client-callable `security definer` function is added, so
  `P-005` stays at six.
- **Expiry:** at `valid_until`, `has_effective_entitlement` turns false by itself, with no revoke and no
  job. The app shows the founders' end date ahead of time: a notice 7 days before, through the paywall
  surfaces only, never as a push, because notifications stay deferred (D-021). After expiry the user is
  on the free tier, with every grandfathered enrolment kept (§1).

### 3. Free versus Premium

From `03-market.md` §5.2, mapped onto the content that exists today. The rule itself is the decision;
which programme sits on which side is content data that the owner can change at the next release.

| Tier | Today's content | When the content exists |
|---|---|---|
| **Free, always** | The exercise catalog and every exercise detail. The programmes `home-start` and `bodyweight-foundations` (both beginner, no equipment). Workout history, progress metrics and the streak. | One beginner programme for women (the women's track is not built yet), "today's 7-minute workout", reminders (D-021 deferred) |
| **Premium** | `fat-loss-circuits`, `dumbbell-strength`, `endurance-builder` and `advanced-conditioning` | All further programmes (women's, Ramadan, core, …), the weekly personalised plan (ONB-11 stays rejected until an RFC), full coach voice (D-027 voice beyond the base cues), offline programme download (needs an RFC under D-006), advanced reports, special challenges |

The base audio and haptic cues from D-027 stay free, because they are part of a usable player, not a
premium feature. No ads at launch (§5.5).

### 4. Billing (a later session, not `SE1`/`SP1`)

- Google Play Billing subscriptions only (D-018: no external gateway). The plans are monthly
  (29.99 SAR) and annual (149–179 SAR, the exact value set by the owner in Play Console), with a 7-day
  free-trial offer on the annual base plan only. Store prices, trials and offers live in Play Console,
  not in Git.
- **Server-side validation is mandatory.** A purchase token is sent to a trusted endpoint, which is an
  Edge Function per ADR-0002 (secrets and webhooks), never PostgREST. That endpoint verifies the token
  with the Google Play Developer API using a service account whose key lives only in Supabase secrets.
  It then writes or extends a `billing_provider` grant whose `source_reference` is derived from the
  purchase token (idempotent). **RTDN** (Real-Time Developer Notifications through Cloud Pub/Sub)
  drives renewals, cancellations, grace periods, account holds and refunds through the same endpoint.
  Raw tokens and receipts never become entitlement identity (ADR-0005).
- That session needs its own RFC, because it adds billing tables (purchase records), a webhook and a
  third party. The RFC covers the threat model, data residency for Pub/Sub, refund and revoke rules,
  and restore-purchases.
- **Owner prerequisites, not verified here:** a Play Console merchant account with a Saudi payments
  profile; whether an individual developer account can sell subscriptions (D-018's open note); and the
  ZATCA/freelance tax position (marked "unverified, needs an adviser" in `03-market.md`).

### 5. Paywall placement rules (`SP1`)

1. **Never before the first free workout is completed.** This is a hard rule and is tested: a fresh
   guest reaches the end of their first workout without seeing a price.
2. **When a Premium programme is opened**, the paywall is shown in place of the enrol action. Browsing
   the programme detail stays open, because content discovery is free.
3. **After the third completed workout:** one soft, dismissible offer, at most once.
4. **At the end of onboarding** (a soft offer) only once rule 1 is satisfied, which in practice means
   for returning users. A first-time guest does not see it.
5. **Founders:** while a founders' grant is active, no paywall appears. Instead, a status card shows the
   end date. The 7-day pre-expiry notice is the only paywall-adjacent surface during the grant.
6. Every paywall can be closed, shows the price the store returns (never a hard-coded price), states the
   trial terms and renewal plainly in Arabic and English, and offers "restore purchases". Guests
   (ADR-0008) are asked to save progress first: a purchase is tied to a permanent account.
7. Until the billing session lands, `SP1` builds the paywall against a mock billing interface. The
   purchase button is disabled with "coming soon" copy, so placement and copy can ship and be measured
   without a fake purchase.

### 6. Analytics dependency (blocker for price testing)

Price discovery (149 versus 179 SAR, a 7-day versus a 14-day trial, and the paywall position) needs a
measured funnel: paywall view → trial start → conversion, by cohort. **D-009 currently says no
third-party analytics or crash provider for the MVP.** Under D-009 as it stands:

- Play Console's own subscription reports give aggregate conversions and cancellations. This is a
  partial signal with no in-app funnel.
- **No A/B price test can be run or attributed.** Price testing is therefore **blocked on reopening
  D-009** through an analytics RFC that covers purpose, events, consent, retention and data residency
  (the privacy rule in `MVP_SCOPE.md`: no analytics events before their purpose, retention and privacy
  are documented).

The paywall and the founders' membership themselves are **not** blocked by D-009.

## Alternatives considered

- **Keep D-018 (12 months free).** Rejected by the owner (D-030).
- **Shorten `free_access_until` to 3 months for everyone.** This is the market lens's fallback. It is
  simpler (one config value), but it is global: a user who installs in month 3 gets almost nothing, and
  there is no per-user expiry or founder identity to message. The per-user grant model already exists
  and is tested (`T-020`..`T-022`), so it costs little more.
- **An `is_premium` flag or a client-side trial.** Rejected again for the reasons in ADR-0005: it cannot
  be audited and the client could self-grant.
- **Gate by mutating the published release's requirement.** This is blocked by the release-child guard,
  and correctly so: it would silently change what an enrolled user was promised (ADR-0003).

## Consequences

- Positive: willingness-to-pay data from month 3 of launch; no schema change for gating (content
  data plus a grant function); grandfathering falls out of release immutability.
- Negative: four programmes become Premium for new users after the founders' window. The free tier is
  thin until the women's track and "today's workout" exist, which is a product risk the owner accepts.
  Founders who never save their account do not get the membership; this is intended, but the copy must
  say it.
- Operational: the founders' window keys must be set on the launch date; until they are, nobody is
  eligible. The `SE1` runbook covers setting the keys, the backfill and how to check a user's grant.
- Sequencing: gated releases are new content releases, so `SE1` must run **after** `SC1` (content
  corrections, in flight in parallel), or rebase onto its releases. Two sessions must not each publish
  release `n+1` of the same programme.
- Reversal: un-gating publishes release `n+2` without a requirement (ADR-0003); nothing is deleted. Founders' grants can be extended by a later `promotion` grant; they are never mutated.

## Test plan (pgTAP; ids from `T-150`)

Positive cases:

- A permanent user created inside the window receives exactly one `founders-v1` grant, even after
  replaying the job.
- The grant makes a gated release enrollable and startable.
- On a gated programme, a user enrolled in the old free release still starts workouts after the gated
  release is published (grandfathering).

Negative cases:

- A guest (`is_anonymous` true) receives no grant.
- An account created before or after the window receives no grant.
- A user cannot insert, update or delete any grant (`T-020` extended to guests).
- An expired founders' grant is `ENTITLEMENT_REQUIRED` on new enrolment and on `start_workout` of a
  gated release.
- Gating a published release by inserting a requirement row raises `RELEASE_IMMUTABLE` (`T-051`).

Client (`SP1`), where each paywall rule in §5 has a widget test:

- a fresh guest completes workout 1 without a paywall;
- tapping a Premium programme shows it;
- the founders' state hides it;
- RTL/LTR goldens for each paywall state.

## Evidence and review

- Market lens `03-market.md` §5.1–§5.5 (2026-10-16); ADR-0005; `DATA_MODEL.md` entitlement boundary;
  `ACCESS_MATRIX.md` `T-020`..`T-022`, `T-110`, `T-120`..`T-122`.
- Required reviewers: backend/data owner (grant job, `auth.users` trigger safety), frontend owner
  (paywall), and the product owner (free/Premium mapping and prices), who accepts.
- Acceptance date: **2026-10-20**. The product owner accepted it in the coordinator session ("موافق على ADR-0008 و ADR-0009"). The backend/data and frontend reviews happen at SE1's and SP1's merge gates.
