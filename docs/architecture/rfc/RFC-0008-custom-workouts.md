# RFC-0008: User-built custom workouts (CW1)

- Status: **Accepted** 2026-10-29 by the coordinator under the owner's delegation (D-052), recommended answers Q-1..Q-15; the coach and legal answers (Q-4, Q-5, Q-11) are provisional until their reviews
- Author/owner: DOC6 docs session. The product owner is accountable; the coordinator decides under the
  owner's delegation (D-040).
- Reviewers:
  - backend/data owner: the tables, RLS, RPCs and migration in §C and §F, the pgTAP rows in §G,
    `P-002`/`P-004`/`P-005`/`T-184`/`T-204`;
  - frontend owner: the builder flow (§D), the player and stored-document changes (§C.6), the reads in §E;
  - coach and physiotherapist: the library allow-list and exclusions, the safety copy (§B.5);
  - privacy reviewer and the external legal review (PDPL): §B.6 (consent scope of a definition, export,
    deletion);
  - the owner (or the coordinator under delegation) accepts.
- Deadline: before SESSIONS row CW1 (or the CW1a/CW1b split proposed in §I) starts.
- Affected sessions/modules:
  - backend: new `public.custom_library_entries`, `public.custom_workouts`, `public.custom_workout_items`;
    `public.workout_sessions` and `public.session_exercises` (nullable catalog links, two new session
    columns); new `public.save_custom_workout` and `public.start_custom_workout`; redefined
    `public.start_free_workout` (replay comparison), `private.session_json`, `public.export_my_data`;
    a new content file and its import;
  - contracts: `contracts/backend/{data-access,rpc-workout-runtime,error-codes,data-export,metrics}.v1.md`,
    a new `contracts/backend/rpc-custom-workout.v1.md`;
  - frontend: a new `features/custom_workouts`, the player runtime and stored session document
    (`features/workout`), history (`features/progress`), the Home entry card (`features/home`),
    `core/{backend,mocks,models}`.
- Builds on: D-033 (zero completed sets → abandoned), D-036 / RFC-0003 (free workout, streak M2, the
  `is distinct from` replay lesson), D-042 / RFC-0005 (consent withdrawal, export, deletion), D-044 (free,
  no paywall), D-046 / D-051 (exercise media, ART1 pilot), D-047 / RFC-0006 (Health Connect), D-048
  (parity target 1.8.0 with Premium; CW1 is its own row), D-049 / RFC-0007 (contract numbers this RFC
  continues from, device-only plan edits P-09/P-10 handed to CW1/RX1).

## Problem and non-goals

### A. Problem

The design reference 1.8.0 with Premium, as installed on the 425 dp test phone, lets a user build their own
workout from an exercise library and run it (ANALYSIS-1.8.0 §1.6 and §2; capture log `p077`–`p080`):

| Capture | What it shows [RUN] |
|---|---|
| `p077` | "أضف تمرينات" (add exercises), a full sheet: close ✕, a filter pill «كل المناطق (369)», search «البحث عن التمرينات», a «مستحسن» (recommended) section, then «الكل» (all); each row has a figure, the name, a default target (`x10` or `00:20`) and a selection circle; bottom pill «إغلاق» (close) |
| `p078` | the filter sheet «جميع التمرينات» with a live count «369 تمارين» and a clear (trash) icon: «منطقة التركيز» seven area tiles (abs, chest, back, arm, legs, glutes, shoulder), «الصعوبة» easy/medium/hard, «النوع» warm-up/stretch/training, «معدّات» (equipment, cut off), and «إلغاء»/«حفظ» |
| `p079` | one row selected (blue check); the pill reads «أضف 1 تمرينات» (sic: the reference does not pluralise) |
| `p080` | leaving the sheet before adding opens «تدريب مخصص» (custom workouts), empty: a coach photo, «يمكنك تصميم خططك الشخصية لتتماشى مع أهدافك.» and «إنشاء +» |

Limits of the evidence: no custom workout was created (ANALYSIS §1.6), so the builder screen itself
(name, list, targets, reorder, save), the edit and delete paths and the run were **not observed**. The
1.3.2 static strings (F31: "Customize workout / Edit exercises / Add warm-up / Add cool-down") are the
only other hint. §D is therefore a functional wireframe that fills the unobserved part, and every such
line is marked [WIREFRAME].

ANALYSIS §2 lists the builder and its 369-exercise library as a Premium feature. Under D-044 AZM ships it
free; under D-048 it is a separate row (CW1). AZM cannot run it today:

1. **No user-owned workout exists.** Workouts are published, immutable catalog releases (ADR-0003); a
   user can start one only from a programme day (`start_workout`) or a listing (`start_free_workout`).
2. **The execution tables require catalog rows.** `workout_sessions.workout_release_id` and
   `session_exercises.workout_item_id` are `not null` (migration `20260902190008`), and the snapshot is
   built from `workout_items` (`private.snapshot_session_exercises`, `20261021180001`).
3. **Two latent defects would appear the day a session without a release exists:**
   - `start_free_workout` step 3 compares `v_sess.workout_release_id <> p_workout_release_id`
     (`20261021180001`, lines 330 and 391). With a null release that is null, not true, so a custom
     session's id replayed through `start_free_workout` would be returned as a free session: the same
     defect class RFC-0003 fixed in `start_workout` (T-162).
   - `export_my_data` inner-joins `workout_releases` and `workouts` in its `workout_sessions` section
     (`20261022230001`), so a custom session would silently vanish from the user's export, which RFC-0005
     §D.2 forbids.
4. **The library is small.** AZM's exercise catalog is content 1.1.0 with **30** exercises (D-010),
   AI-drafted and still waiting for coach sign-off; CONTENT_PLAN_V2 §3 plans **80**. The reference shows
   369.

### Non-goals

- No new exercise content and no media; the gap and its owners are listed in §B.4.
- No editing of published workouts or programmes, no "replace exercise" or "edit plan" inside a
  programme (that is RX1), no music (MUS1), no coach video (VID1).
- No circuits, rounds, supersets or per-item sets in a custom workout (one pass, one set per item, as
  the reference's list implies); no load (kg) targets; no distance targets.
- No sharing of custom workouts between users, no templates from AZM, no recommendations.
- No paywall or entitlement (D-044); §H Q-9 keeps a hook for later pricing.
- No code, migration or contract change in this session; everything below is a design for CW1.

## User and system impact

- A user, guest or permanent, opens "Custom workouts" from Home, creates a workout, names it, adds
  exercises from the library with filters and search, sets reps or seconds per exercise, reorders,
  saves, edits, deletes and runs it.
- The run uses the existing player unchanged in behaviour: get-ready, timers, rest, voice, sound,
  pause, quit in steps, the result screen, resume after a kill and offline replay.
- A completed custom workout counts like a free workout: history, totals, weekly goal, streak (M2) and
  best streak; never programme progress. A zero-set run is abandoned (D-033) and counts nowhere.
- The definitions live on the server, so they survive a reinstall and follow the account to a new
  phone; they appear in the export and are deleted with the account.
- The server keeps every invariant it has: one active session per user, idempotent replays on
  `client_session_id`, immutable snapshots of what was run, writes through `security definer` RPCs
  (S04-D06), RLS on every exposed table.

## Proposed design

### B. Decisions

#### B.1 Storage: server (recommended), compared with device-only and device-then-sync

Whatever stores the **definition**, the **run** must reach the server: history, totals, the streak and
the export are server read models, and RFC-0003 already rejected a client-only session store (it
diverges from server totals and is lost on reinstall). So the choice below is only about where the
user's list of exercises lives.

| Criterion | (1) Device-only definitions | (2) Server definitions | (3) Device first, sync later |
|---|---|---|---|
| Survives reinstall and a new phone | No: the user loses what they built, while their history of running it stays | **Yes** | Only after the sync session ships |
| Guests | Yes | Yes (guests are `authenticated`, ADR-0008); removed by the guest cleanup cascade | Yes |
| Offline create/edit | Yes | No: build and edit need the network, as the library read already does (ADR-0004 keeps the catalog online); **running offline still works** from the cached definition | Yes |
| Server work | Start RPC and session columns only | Start RPC, session columns, two user tables, one save RPC, RLS, pgTAP, export section | (1) now, then (2) plus a merge protocol for two devices' offline edits |
| Export and deletion (RFC-0005) | Client-side `device` summary section only; the JSON omits definitions the user made | Automatic: a new export section, cascade on account deletion | Two stores to keep consistent; device section until the sync lands |
| Conflicts between two phones | None (each phone has its own list) | One user, rare: an optimistic `revision` answers it (§C.3) | Real merge logic: deletes vs edits made offline on two phones |
| Cost of being wrong | A later migration to the server must upload every phone's list once | A later "offline edit" feature adds a small outbox over the same idempotent RPC | Highest: two designs |

**Recommendation: (2) server.** The reference keeps a signed-in account in sync (`p117` shows a sync
time), and a user who rebuilds their phone expects the workouts they made back, as they get their
history back. The extra cost is two small user-owned tables, one RPC and their tests, all on patterns
AZM already has (RFC-0003 listings, RFC-0004 idempotent RPCs, RFC-0005 export). Building is online-only,
which matches the library read. Q-1 lets the owner pick (1) to ship sooner; §C.6 is written so the
player work is the same either way.

#### B.2 How a custom workout is identified in a session

- A **custom session** is a `workout_sessions` row with `workout_release_id`, `enrollment_id` and
  `program_day_id` null and a non-null `custom_title` (the name at start). `custom_workout_id` points at
  the definition and becomes null if the user deletes it; the title and the snapshot keep the history
  readable.
- The snapshot is what the user ran, not the definition: the start RPC takes the **items the device
  played** (exercise release, kind, target) and validates them, exactly as `start_free_workout` takes
  the release the device previewed. A definition edited or deleted on another phone while this phone
  ran offline therefore cannot change or refuse the run (§C.4 step 3 and step 5).
- `session_exercises.workout_item_id` becomes nullable; a custom row carries `"origin": "custom"` in its
  prescription snapshot. The snapshot keeps the version 1 shape (`block`, `item`), so no snapshot
  version number is used and RFC-0001's planned version 3 (RFC-0007 Q-7) is unaffected.

#### B.3 Counting: sessions, history, streaks and D-033

| Read model | A completed custom session | Change needed |
|---|---|---|
| `metrics_totals` | counted (scoped by `user_id`) | none; metrics contract states it |
| `metrics_weekly_goal` | counted (distinct `finished_local_date`) | none |
| `metrics_current_streak()` | a trained day; outside an enrolment's span the M2 rule applies (three untrained days break), inside it a custom session satisfies a scheduled day, exactly as a free session does (RFC-0003 §2.4) | none |
| `metrics_best_streak()` (RFC-0007, BEP1) | same rule as the current streak | none |
| `metrics_program_progress` | not counted (joins on `enrollment_id`) | none |
| History (UI-13, RP4b) | a row with the custom title and a "Custom / مخصص" chip; tap opens the custom preview if the definition still exists, otherwise a short notice "This workout was deleted" | client + data-access select |
| "Last time" (RP2b, RFC-0007 P-06) | matched by `custom_workout_id` | client |
| Calories (RFC-0006 §B.4) | same estimate from `active_duration_seconds` and the entered weight | none |
| Health Connect (RFC-0006, HC1) | written like any completed workout; title = the custom name | HC1 reads `custom_title` |

**D-033 applies unchanged:** the player's single completion path (`ActiveWorkoutController._beginCompletion`)
records a run with zero completed sets as `abandoned`, whatever started it. Abandoned custom sessions
count nowhere and are never written to Health Connect (RFC-0006).

#### B.4 The library: 30 exercises, not 369

**The library is a curated allow-list** `custom_library_entries`, keyed by the stable exercise id (the
RFC-0003 `free_workout_listings` pattern): the coach decides which exercises a user may build with, each
entry's default target (the `x10` / `00:20` the rows show), its type (training, warm-up, stretch) and
whether it is "recommended". An exercise not in the list cannot be added or run (§C.3, §C.4).

Area is **derived** from the exercise's primary muscle codes in the client, by a table fixed in
data-access (no enum, no stored column):

| Area (reference tile) | Primary muscle codes | Content 1.1.0 entries | Equipment-free (no `required` equipment; a mat is optional) |
|---|---|---|---|
| Abs (عضلات البطن) | `core` (+ RFC-0001 `obliques`) | plank, mountain-climber, bird-dog, dead-bug, side-plank (5) | 5 |
| Chest (الصدر) | `chest` | push-up, incline-push-up, knee-push-up (3) | 3 |
| Arm (الذراع) | `biceps`, `triceps` | dumbbell-biceps-curl, dumbbell-triceps-kickback (2) | 0 |
| Back (الظهر) | `back` (+ RFC-0001 `lats`, `upper_back`, `lower_back`) | superman-hold, dumbbell-bent-over-row, resistance-band-row, pull-up (4) | 1 |
| Shoulder (الكتف) | `shoulders` | dumbbell-shoulder-press, resistance-band-lateral-raise (2) | 0 |
| Legs (الساقين) | `quadriceps`, `hamstrings`, `calves` (+ RFC-0001 `adductors`, `hip_flexors`) | bodyweight-squat, forward-lunge, wall-sit, high-knees, calf-raise, step-up, dumbbell-romanian-deadlift, dumbbell-goblet-squat, jump-rope-basic-bounce (9) | 6 |
| Glutes (العضلات الألوية) | `glutes` (+ RFC-0001 `glute_medius`) | glute-bridge, reverse-lunge, hip-thrust, kettlebell-swing (4) | 3 |
| Full body (no tile; listed under "all") | `full_body` | jumping-jack (1) | 1 |

The eleven codes are the S06 reference set. The bracketed codes are RFC-0001 §C's proposed additions
(not yet in the database); the contract maps them now so a later content release needs no client
change. An exercise is placed by its first primary muscle (`exercise_muscles` role `primary`, lowest
`sort_order` of the muscle group); a code missing from the table lands under "all" only. Only areas with at least one listed entry show a tile (D-048's rule for body
focus). The type filter starts with **training** only: content 1.1.0 has no real stretch and no
mobility warm-up (backend/content/README "Missing exercises"); `jumping-jack` and `high-knees` are the
only plausible warm-ups and are proposed as `warmup` in the first list. Type chips with no entry are
hidden.

**The gap**, against the reference's 369 and AZM's own plan:

- After the recommended exclusion (§B.5) the first library has **29 entries** (7.9 % of 369), 19 of them
  equipment-free; arm and shoulder have no equipment-free entry at all.
- Missing for parity of the filters: real stretches (11 in the content README list), mobility warm-ups
  (6), equipment-free arm and shoulder work (`pike-push-up`, `prone-y-t-w`, `reverse-snow-angel`,
  `towel-door-row`, a sofa triceps dip, `diamond-push-up`), more abs (`knee-plank`, `reverse-crunch`,
  `bicycle-crunch`, `plank-shoulder-taps`, …), legs and glutes (`sumo-squat`, `split-squat`,
  `lateral-lunge`, `clamshell`, `donkey-kick`, `fire-hydrant`, …) and low-impact cardio (`step-jack`,
  `half-burpee`, `burpee`). The full list is in `backend/content/README.md`, "Missing exercises for the
  coach and media".
- CONTENT_PLAN_V2 §3 brings the catalog to **80** (67 equipment-free). That is the realistic launch
  target; 369 is not a goal (Q-3).
- **Every new exercise needs media before it can be listed:** a published exercise release must carry a
  `primary_image` (`private.validate_exercise_release_publish()`), and its look depends on **D-046**
  (custom-commissioned illustrations) and the **ART1** pilot under **D-051** (hand-authored vector
  keyframes, coach-checked poses). Until then the library shows AZM's current placeholder figures in the
  reference's row layout, as every other screen does. Adding an exercise to the library is a content
  import (§C.1), not a code change.

#### B.5 Safety

User-built workouts are not coach-reviewed. Decisions:

1. **What the app says** (draft copy for the coach and the legal review; final strings in CW1b's ARB
   block):
   - Once per account on this phone, before the first save, a sheet (title, body, one button
     «فهمت» / "Got it"):
     - AR: «أنت من صمّم هذا التمرين، ولم يراجعه مدربو عزم. ابدأ بالإحماء وبأعداد أقل مما تظن، وتوقّف
       فورًا إذا شعرت بألم حاد أو دوخة أو ضيق في الصدر.»
     - EN: "You built this workout yourself. AZM's coaches have not reviewed it. Warm up first, start
       with lower numbers than you think, and stop at once if you feel sharp pain, dizziness or chest
       tightness."
   - Always, on the custom preview under the title: «من تصميمك · لم يراجعه مدرب» / "Built by you · not
     coach-reviewed".
   - The player's existing pain rule and the quit reason "pain" (FB2a, `feedbackPainSafety`) apply
     unchanged.
   - Soft hints in the builder [WIREFRAME], never blocking: no warm-up entry first → "Add a warm-up"
     (shown only once `warmup` entries exist); estimated length over 45 minutes → "This is a long
     workout. Make sure you are used to this amount of training."
   - The health notice already accepted (ADR-0008 §5) is the legal basis; no new consent.
2. **Which exercises are excluded:** anything not on the coach's allow-list. For the first list the
   recommendation is to list all 30 exercises **except `kettlebell-swing`** (advanced, ballistic and
   loaded: technique errors load the lower back, and no AZM programme teaches it before a user could
   pick it alone). `pull-up` stays (advanced but self-limiting: a user who cannot do one cannot do
   one). The coach may exclude more (Q-4). When RFC-0001's tags land, the coach can also exclude by
   `pregnancy_safe = false` or `impact = high`; this RFC does not need those tags.
3. **Hard limits on the server** (§C.3): at most 30 items; reps 1–100; seconds 5–600; rest between
   exercises 0–180 s. These match RP3b's edit ranges (`TargetEditRange`) so the builder and the
   preview's Edit page agree.
4. **No difficulty claim:** a custom workout shows no level badge and no "recommended" label; only the
   library entries carry their exercise's difficulty.
5. **Content status:** the library inherits content 1.1.0's status (AI-drafted, coach sign-off pending,
   CNT1). The allow-list is therefore unapproved until the coach signs it, like CNT1's listings, and the
   staging/production gate is the same.

#### B.6 Data export and deletion (RFC-0005)

| Data | Consent basis (proposed; legal confirms, Q-5) | Export | `delete_training_history` (SET-10) and `health_notice` withdrawal | Account deletion |
|---|---|---|---|---|
| `custom_workouts`, `custom_workout_items` (the definition: a name and a list of exercises with targets) | a **preference** under `privacy` (core processing), like goals and equipment: it is a plan the user wrote, not a record of training | new section `custom_workouts` with items, exercise key and name in the export locale | **kept**, as goals and equipment are kept | cascade from `auth.users` |
| custom `workout_sessions` with `session_exercises`, `set_logs`, `session_feedback` | training records under `health_notice` (RFC-0005 §C.1) | in `workout_sessions`, with `custom_workout_id`, `custom_title`, `workout_key` null and `workout_title` = `custom_title` | destroyed by `private.destroy_training_records` (no change: it deletes every `workout_sessions` row of the user) | cascade |

- `export_my_data` changes: the two inner joins in the `workout_sessions` section become left joins
  (§A problem 3), and a `custom_workouts` section is added. T-204's structural rule then passes with
  sixteen user-owned tables.
- After a withdrawal, a user can still see, edit and delete definitions (preferences), but
  `start_custom_workout` refuses with `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`), as every start
  does.
- The local wipe (RFC-0005 §E.4) needs no new key for definitions: the device cache of the list is a
  cache of kept server data. The active-workout document it already wipes covers a custom run.
- The definition name is free text the user typed (≤ 50 characters). It is user content: exported,
  deleted with the account, shown only to its owner, and sent to Health Connect as the session title
  only when the user enabled that sync (RFC-0006). The privacy notice lists "custom workouts you build"
  (legal text in `release/privacy-notice-delta.md`, not here).

### C. Server design

#### C.1 Library curation table

```sql
create type public.custom_library_kind as enum ('training', 'warmup', 'stretch');

create table public.custom_library_entries (
  exercise_id uuid primary key references public.exercises (id) on delete restrict,
  library_kind public.custom_library_kind not null,
  default_target_kind public.target_kind not null,
  default_target smallint not null,
  recommended_rank smallint check (recommended_rank is null or recommended_rank >= 1),
  unlisted_at timestamptz,                         -- null = listed
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (recommended_rank),
  check ((default_target_kind = 'reps' and default_target between 1 and 100)
      or (default_target_kind = 'duration' and default_target between 5 and 600))
);
```

- RLS on; policy `custom_library_entries_select_listed` `for select to authenticated using (unlisted_at is
  null)`; column `grant select` to `authenticated`; nothing to `anon`; no write grant (S04-D03).
- Written only by `private.import_custom_library(p_manifest, p_payload, p_dry_run)` (`security invoker`,
  S11-D02/S14-D02 pattern: preconditions, dry run, created/updated/unlisted/skipped report). Source:
  `backend/content/custom-library.v1.json` (content 1.0.0), validated by `backend/scripts/catalog.mjs
  check` (every slug has a published release, targets in range, ranks unique) and rendered to
  `backend/supabase/seed/040_custom_library.sql`. Unlisting sets `unlisted_at`; rows are never deleted,
  which keeps offline replays decidable (§C.4 step 6).
- A re-released exercise stays listed (the key is the stable id).

#### C.2 Definition tables

```sql
create table public.custom_workouts (
  id uuid primary key,                                   -- client-generated, the idempotency key
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 50 and name = btrim(name)
                            and name !~ '[[:cntrl:]]'),
  rest_seconds smallint not null check (rest_seconds between 0 and 180),
  revision integer not null default 1 check (revision >= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);
create index custom_workouts_user_updated_idx on public.custom_workouts (user_id, updated_at desc);

create table public.custom_workout_items (
  custom_workout_id uuid not null,
  user_id uuid not null,
  sort_order smallint not null check (sort_order between 1 and 30),
  exercise_id uuid not null references public.exercises (id) on delete restrict,
  target_kind public.target_kind not null,
  target_value smallint not null,
  created_at timestamptz not null default now(),
  primary key (custom_workout_id, sort_order),
  foreign key (custom_workout_id, user_id)
    references public.custom_workouts (id, user_id) on delete cascade,
  check ((target_kind = 'reps' and target_value between 1 and 100)
      or (target_kind = 'duration' and target_value between 5 and 600))
);
create index custom_workout_items_user_idx on public.custom_workout_items (user_id);
create index custom_workout_items_exercise_idx on public.custom_workout_items (exercise_id);
```

- Items reference the **stable** exercise, so a definition follows re-releases; the start resolves the
  release (§C.4). The same exercise may appear twice (a plank first and last).
- The composite foreign key makes an item's `user_id` always its workout's owner, so the item policy is a
  plain `user_id` check (no subquery, no initplan advisory).
- `set_updated_at` trigger on `custom_workouts`.
- **RLS:**
  - `custom_workouts_select_own` and `custom_workout_items_select_own`: `for select to authenticated
    using (user_id = (select auth.uid()))`;
  - `custom_workouts_delete_own`: `for delete to authenticated using (user_id = (select auth.uid()))`,
    with `grant delete` on `custom_workouts` only; items go by the cascade;
  - no insert or update grant on either table: writes go through `save_custom_workout` (S04-D06, every
    user write with retry exposure is a `security definer` RPC). Delete is a direct PostgREST call
    because it is idempotent by nature and RLS is sufficient (AGENTS.md; `session_feedback` precedent).
- **Limits:** at most **50** definitions per user and **30** items per definition (Q-6).

#### C.3 RPC `public.save_custom_workout`

```sql
public.save_custom_workout(
  p_custom_workout_id uuid,
  p_base_revision integer,   -- null = create
  p_name text,
  p_rest_seconds smallint,
  p_items jsonb)             -- [{"exercise_id": uuid, "target_kind": "reps"|"duration", "target_value": int}, ...]
returns jsonb
```

`security definer`, `set search_path = ''`, owner `postgres`, `revoke all … from public, anon`,
`grant execute … to authenticated`. Ordered behaviour:

1. `AUTH_REQUIRED` when `auth.uid()` is null.
2. `INVALID_ARGUMENT` (`field: required_parameters`) when the id, name, rest or items are null.
3. Validate the payload, first failure wins:
   - `p_items` not an array, or empty → `INVALID_ARGUMENT` (`field: p_items`);
   - more than 30 items → `PAYLOAD_TOO_LARGE`;
   - name outside the column rule after `btrim` → `INVALID_ARGUMENT` (`field: p_name`); rest out of
     range → `INVALID_ARGUMENT` (`field: p_rest_seconds`);
   - an item with a missing key, an unknown kind, `distance`, or a target out of range →
     `INVALID_ARGUMENT` (`field: p_items`, `index`);
   - an item whose exercise has no listed `custom_library_entries` row →
     `CUSTOM_EXERCISE_UNAVAILABLE` (`index`, `exercise_id`, `reason: not_in_library`).
4. Look up `id = p_custom_workout_id and user_id = v_user`.
   - **Found and its content equals the payload** (name, rest, ordered items): return it with
     `replayed = true`, whatever `p_base_revision` says. This makes every retry of an applied save a
     no-op.
   - Found, `p_base_revision` null → `IDEMPOTENCY_PAYLOAD_MISMATCH` (`existing_id`).
   - Found, `revision <> p_base_revision` → `CUSTOM_WORKOUT_CONFLICT` (`current_revision`).
   - Found, revision matches → replace name, rest and all items in one transaction, `revision + 1`.
   - Not found, `p_base_revision` not null → `CUSTOM_WORKOUT_NOT_FOUND` (deleted on another phone).
   - Not found, `p_base_revision` null: 50 definitions already → `CUSTOM_WORKOUT_LIMIT_REACHED`
     (`limit: 50`); otherwise insert with revision 1. A primary-key collision with **another** user's
     row (only possible with a forged id) answers `IDEMPOTENCY_PAYLOAD_MISMATCH` without `existing_id`.
5. Return `{"custom_workout_id", "revision", "name", "rest_seconds", "items": [...], "updated_at",
   "replayed"}`.

Concurrency: a row lock (`select … for update`) on the found row; the per-user count check runs after
`pg_advisory_xact_lock(hashtext('custom_workouts:' || v_user))` so two parallel creates cannot pass 50.

#### C.4 Schema change on execution, and RPC `public.start_custom_workout`

```sql
alter table public.workout_sessions
  alter column workout_release_id drop not null,
  add column custom_workout_id uuid,
  add column custom_title text check (custom_title is null
    or (char_length(custom_title) between 1 and 50 and custom_title = btrim(custom_title))),
  add constraint workout_sessions_custom_fk foreign key (custom_workout_id)
    references public.custom_workouts (id) on delete set null,
  add constraint workout_sessions_kind_ck check (
    (workout_release_id is not null and custom_title is null and custom_workout_id is null)
    or (workout_release_id is null and custom_title is not null and enrollment_id is null)) not valid;
alter table public.workout_sessions validate constraint workout_sessions_kind_ck;
create index workout_sessions_custom_idx on public.workout_sessions (custom_workout_id);

alter table public.session_exercises
  alter column workout_item_id drop not null,
  add constraint session_exercises_origin_ck check (
    (workout_item_id is null) = (coalesce(prescription ->> 'origin', 'catalog') = 'custom')) not valid;
alter table public.session_exercises validate constraint session_exercises_origin_ck;
```

Every existing row satisfies both checks (a release and no custom columns; an item and no `origin`).
`workout_sessions_plan_ck` (both-or-neither enrolment/day) is unchanged and holds for custom rows.

```sql
public.start_custom_workout(
  p_client_session_id uuid,
  p_custom_workout_id uuid,
  p_title text,
  p_rest_seconds smallint,
  p_items jsonb,            -- [{"exercise_release_id": uuid, "target_kind": ..., "target_value": int}, ...]
  p_started_at timestamptz)
returns jsonb
```

Same hardening as §C.3. Ordered behaviour (mirrors `start_free_workout`):

1. `AUTH_REQUIRED`.
2. `INVALID_ARGUMENT` (`required_parameters`) when any parameter is null.
3. Replay on `(user_id, client_session_id)`: if the row is not a custom session (`custom_title is
   null`), or its ordered `(exercise_release_id, target_kind, target)` list differs from `p_items` →
   `IDEMPOTENCY_PAYLOAD_MISMATCH`; otherwise return it with `created = false`, whatever its status.
   `custom_workout_id` is **not** compared: the definition may have been deleted since the first
   arrival, which stored null.
4. Consent gate: the caller's four consents in force (`private.has_required_consents` and the SB3a
   in-force rule) → else `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`). No full onboarding needed
   (RFC-0003 Q-5).
5. Payload: items as an array of 1–30 (else `INVALID_ARGUMENT` / `PAYLOAD_TOO_LARGE`); title and rest as
   in §C.3; every item's kind and target in range (`INVALID_ARGUMENT`, `index`).
6. Availability, per item → `CUSTOM_EXERCISE_UNAVAILABLE` (`index`, `exercise_release_id`, `reason`):
   - `not_found`: no such release;
   - `not_published`: neither `published` nor `retired` with `p_started_at < retired_at`;
   - `not_in_library`: its exercise has no `custom_library_entries` row with `unlisted_at` null or later
     than `p_started_at`.

   The "started before" clauses keep an offline run that was valid when it started landing after a
   retire or unlist (at most 14 days, S04-D19), as `start_free_workout` step 5 does.
7. No entitlement check (D-044); see Q-9.
8. Another active session of any kind → `SESSION_ACTIVE_EXISTS` (also on the unique-index race).
9. `p_started_at` outside `[now() - 14 days, now() + 5 minutes]` → `TIMESTAMP_OUT_OF_RANGE`.
10. `p_custom_workout_id` is kept only if it is the caller's existing row; otherwise (deleted, or another
    user's id) the session stores null. Never an error, never a leak.
11. Insert the session (`active`, enrolment/day/release null, `custom_workout_id`, `custom_title =
    p_title`) and, through a new `private.snapshot_custom_session_exercises(p_session, p_rest_seconds,
    p_items)`, one `session_exercises` row per item in payload order: `sort_order` = index + 1,
    `workout_item_id` null, `prescribed_exercise_release_id = exercise_release_id`,
    `substitution_reason` null, and

    ```json
    {"snapshot_version": 1, "origin": "custom",
     "block": {"sort_order": 1, "kind": "straight", "rounds": 1, "rest_between_rounds_seconds": 0},
     "item": {"sort_order": <n>, "target_kind": "<kind>", "target_min": <value>, "target_max": null,
              "sets": 1, "rest_seconds": <p_rest_seconds>, "tempo": null}}
    ```

12. Return `private.session_json(...)` with `created = true`: the `start_free_workout` shape with
    `workout_release_id`, `enrollment_id`, `program_day_id` null and `custom_workout_id`, `custom_title`
    added.

**Changes to existing functions** (forward `create or replace`, each from the body current on `main`):

- `start_free_workout` steps 3 and the unique-violation branch: `v_sess.workout_release_id is distinct
  from p_workout_release_id`, so a custom id answers `IDEMPOTENCY_PAYLOAD_MISMATCH` (T-246 fails on
  today's body).
- `start_workout`: no change; its `is distinct from` on enrolment/day already refuses a custom id.
- `private.session_json`: adds `custom_workout_id` and `custom_title` (null for other kinds).
- `record_set_logs`, `complete_workout`, `abandon_workout`: no change; they resolve the session by
  `(user_id, client_session_id)` and sets by `session_exercise_id`. `private.completion_json` already
  answers `"enrollment": null` without an enrolment.
- `export_my_data`: §B.6.
- `private.destroy_training_records`: no change (it already deletes every session of the user).

#### C.5 Reads (PostgREST, RLS)

- Library: `GET /rest/v1/custom_library_entries?select=exercise_id,library_kind,default_target_kind,
  default_target,recommended_rank,exercise:exercises(slug,releases:exercise_releases!exercise_releases_exercise_id_fkey(<catalog row: id, difficulty, translations, muscles, equipment, primary media>))&exercise.releases.status=eq.published&order=recommended_rank.asc.nullslast,exercise_id.asc`.
  The embed and its locale filter follow data-access 1.2.3's exercise shapes; CW1a **executes** it
  before the contract is final (the S12-D01 lesson). About 30 rows: not paged.
- Definitions: `GET /rest/v1/custom_workouts?select=id,name,rest_seconds,revision,updated_at,
  items:custom_workout_items(sort_order,exercise_id,target_kind,target_value)&order=updated_at.desc,id.asc&items.order=sort_order.asc`.
- Delete: `DELETE /rest/v1/custom_workouts?id=eq.<id>` with `Prefer: return=minimal`; a second call
  deletes zero rows (idempotent).
- History and resume reads: the select gains `custom_workout_id,custom_title`; `workout_release` is null
  for custom rows.

#### C.6 Client (design only)

- **Stored session document** (`local_workout_session.dart`): additive keys `custom_workout_id`,
  `custom_title`, `custom_rest_seconds`, `custom_items` (the exact start payload). `schema_version` is
  not bumped (RFC-0003 §4.2 rule: older documents still parse). Replay step 1 calls
  `startCustomWorkout` when `custom_title` is present, else the existing routing. This is the
  offline-sync shape change this RFC covers.
- **Plan** (`workout_plan.dart`): `WorkoutPlan.fromCustom(definition, exercises, restSeconds)` builds
  one `straight` block from the same rule as the server snapshot. `PlannedExercise.workoutItemId` is a
  synthetic key `custom:<sort_order>`, and server rows are matched by `sort_order` (unique per session,
  inserted in payload order). A shared vector file (§G, other checks) proves client plan = server
  snapshot.
- **Resolving releases:** the definition stores exercise ids; at "Start" the client uses the published
  release of each exercise from the library read it cached with the definition (names, media, release
  id). Starting offline uses the cache; the server validates it (§C.4 step 6).
- **The preview's Edit page** (RP3b) edits the definition through the builder for a custom workout
  (one source of truth), instead of the per-enrolment device overlay. The player's reps ⇄ time chip
  stays a device-only play choice; `set_logs` record what was done.
- **Unchanged:** timers, get-ready, rest and its settings, voice, sound, haptics, pause, previous/next,
  the quit steps and reasons, the 24-hour close rule, the result screen (no "plan progress" card, as for
  a free session), store review (D-034), sync banners.
- `SESSION_ACTIVE_EXISTS` keeps its "end the other workout" action across kinds. The "refused for good"
  list (S15-D05) gains `CUSTOM_EXERCISE_UNAVAILABLE` with a localized discard message.

### D. Builder flow (functional wireframe)

Observed screens keep their 1.8.0 layout and RP1b tokens (D-048); [WIREFRAME] screens use the existing
`core/ui` components (pills, cards, sheet, steppers, choice dialog) and need no new token. RTL mirrors
per D-050; every string is localized with ICU plurals (AZM writes «أضف تمرينًا واحدًا» / «أضف 3 تمارين»,
not the reference's «أضف 1 تمرينات»).

1. **Entry:** a Home card «أنشئ خطتك الخاصة» / "Create your own plan" (the `p077` entry) opens
   **Custom workouts** («تدريب مخصص», `p080`).
2. **Custom workouts list:**
   - empty (`p080`): AZM illustration slot (never the reference photo, D-043), «يمكنك تصميم خططك الشخصية
     لتتماشى مع أهدافك.», gradient pill «إنشاء +»;
   - with workouts [WIREFRAME]: one card per definition (name, "N exercises · ~M min"), newest first; a
     card opens the preview; its overflow menu has Edit and Delete; a «إنشاء +» pill below the list
     (disabled at 50 with "You can keep up to 50 custom workouts");
   - states: loading skeleton; error with retry; offline shows the cached list with the offline banner,
     creation, edit and delete disabled ("Connect to the internet to change your workouts"), Start
     still enabled.
3. **Create:** «إنشاء» opens the **builder** with a default name «تمريني N» / "My workout N" (lowest
   free N) and immediately opens the add sheet.
4. **Add exercises sheet** (`p077`/`p079`): close ✕; filter pill «كل المناطق (N)» or the active filter
   summary; search (active-locale name, Arabic folding as RP2b's search); «مستحسن» (entries with a
   rank, in rank order) then «الكل» (all, by name in the active locale); a row = thumbnail, name,
   default target (`x10` / `00:20`), selection circle; tapping the row body opens the existing exercise
   info sheet; bottom pill «إغلاق» with nothing selected, «أضف N …» otherwise. Selected exercises are
   appended to the builder in selection order with their default targets. States: loading, error with
   retry, offline (sheet cannot open; the builder is online-only), no results ("No exercises match.
   Clear filters").
5. **Filter sheet** (`p078`): title «جميع التمرينات», live count, clear (trash); sections area tiles
   (only areas with entries, §B.4), difficulty chips (easy/medium/hard = beginner/intermediate/advanced),
   type chips (only types with entries), equipment chips (none + each equipment code present, names
   from the equipment reference table); «إلغاء» discards, «حفظ» applies. Multi-select within a section
   is OR, across sections AND [INFERRED].
6. **Builder** [WIREFRAME]:
   - top bar: back, the name as an editable field (pencil), and a summary line "N exercises · ~M min";
     estimate = Σ(reps × 3 s or seconds) + rest × (N − 1) + 10 s per exercise change (the content
     README recipe);
   - one row per item: drag handle, thumbnail, name, target chip; the chip opens a stepper sheet (−/+
     on `TargetEditRange`: reps 1–100 by 1, seconds 5–600 by 5) with a reps/seconds switch whose
     starting value is the entry's default for the other kind;
   - reorder by drag; for TalkBack each row also exposes "Move up" / "Move down" custom actions;
   - delete by the row's trash icon, with an undo snackbar (local until Save);
   - «+ أضف تمرينات» reopens the add sheet; "Rest between exercises" row (0–180 s by 5, default 20 s);
   - soft hints (§B.5);
   - bottom pill «حفظ» / "Save": disabled with no item, an empty name or offline; a spinner while saving;
     the first save shows the one-time safety sheet first;
   - back with unsaved changes → choice dialog "Discard changes?" (Discard / Keep editing).
7. **Save outcomes:** success → the list (create) or the preview (edit); `CUSTOM_WORKOUT_CONFLICT` →
   dialog "This workout changed on another device" with "Load latest" and "Keep mine" (Keep mine
   re-saves on the returned `current_revision`); `CUSTOM_WORKOUT_NOT_FOUND` → "This workout was deleted
   on another device" with "Save as new" (new id, base null); `CUSTOM_EXERCISE_UNAVAILABLE` → the row is
   marked "No longer available" and must be removed; `CUSTOM_WORKOUT_LIMIT_REACHED` → the limit
   message; network error → stay in the builder with retry (the same id and base revision make the
   retry safe).
8. **Edit:** from the list overflow or the preview's Edit → the builder loaded with the definition and
   its `revision`.
9. **Delete:** overflow → confirm «حذف هذا التمرين؟ لن يُحذف سجلك.» / "Delete this workout? Your history
   stays." → `DELETE`; history rows keep their title.
10. **Run:** card → preview (RP3b layout with one «تدريب» section, the "Built by you" line, total time,
    exercise list) → Start → get-ready → player → result. A definition with an unavailable exercise
    shows it marked and disables Start until it is removed.

## Data, contracts and compatibility

### E. Contracts

Numbers assume BEP1 (RFC-0007) merges first; if CW1a merges first, each contract takes the next minor
of whatever is on `main` at that time.

| Contract | Version | Change |
|---|---|---|
| `data-access.v1.md` | 1.5.0 → **1.6.0** | new readable `custom_library_entries` and its query; owner reads and delete of `custom_workouts` with embedded items; the area table of §B.4; history and resume selects gain `custom_workout_id`, `custom_title`; **`workout_release` is null for a custom session** (a semantics change for a 1.5.x reader that assumed a release when the enrolment is null: bumped in place under the recorded pre-launch exception of RFC-0003 Q-6) |
| `rpc-custom-workout.v1.md` | **1.0.0 (new)** | `save_custom_workout`: ordered steps, payload, response, errors, replay and conflict rules |
| `rpc-workout-runtime.v1.md` | 1.3.0 → **1.4.0** | new `start_custom_workout` (steps 1–12); `start_free_workout` step 3 refuses a custom id; `session_json` gains `custom_workout_id`, `custom_title`; the custom prescription snapshot (`origin: "custom"`, version 1 shape); client recovery notes (replay routing by `custom_title`) |
| `error-codes.v1.md` | 1.6.0 → **1.7.0** | four new codes: `CUSTOM_WORKOUT_NOT_FOUND` (`PT404`, `custom_workout_id`, not retryable), `CUSTOM_WORKOUT_CONFLICT` (`PT409`, `current_revision`), `CUSTOM_WORKOUT_LIMIT_REACHED` (`PT409`, `limit`), `CUSTOM_EXERCISE_UNAVAILABLE` (`PT422`, `index`, `exercise_id` or `exercise_release_id`, `reason`); both RPCs listed as raisers of the existing codes they use |
| `data-export.v1.md` | 1.2.0 → **1.3.0** | new section `custom_workouts` (`[{id, name, rest_seconds, revision, created_at, updated_at, items: [{sort_order, exercise_key, exercise_name, target_kind, target_value}]}]`, in `p_sections` too); `workout_sessions` entries may be custom (`workout_key` null, `workout_title` = `custom_title`, `custom_workout_id`); the custom snapshot |
| `metrics.v1.md` | 1.2.0 → **1.2.1** | wording only: custom sessions are counted like free sessions (totals, weekly goal, current and best streak), never in programme progress; no SQL change |

`contracts/README.md` gains one change-log row per bump. `DATA_MODEL.md`: the inventory gains three
tables, one enum, two RPCs and two private functions; `P-005` reads fourteen. `ACCESS_MATRIX.md` gains
the rows of §G.

### Compatibility

- Schema changes are loosenings plus checks every existing row satisfies; no applied migration is
  edited.
- Older clients never call the new RPCs. A 1.5.x reader meets a null `workout_release` only for a user
  who ran a custom workout with a newer build (a second phone). No released client exists before S21.
- The stored session document gains optional keys only.
- The prescription snapshot keeps version 1; `origin` is a new optional key that 1.x decoders ignore
  (CW1b checks the client decoder tolerates unknown keys, with a test).

## Security, privacy and abuse

- **Access boundary (ADR-0002):** two new `security definer` RPCs (P-005 twelve → **fourteen**), each
  resolving `auth.uid()` first and scoping every read and write to it; both named in the P-005 test.
  One direct write (delete own definition) under RLS. No `service_role` path, no Edge Function.
- **Leaks checked:** another user's definition can be neither read (RLS), deleted (RLS), overwritten
  (lookup by `id and user_id`; a foreign id is a mismatch without detail) nor linked to a session (step
  10 stores null). A user cannot run an excluded, unlisted or draft exercise (step 6, server-side
  allow-list). A client-chosen `origin` cannot reach `session_exercises` (RPC-only writes).
- **Abuse and size:** 50 definitions × 30 items bound the stored data per user (≈1 500 item rows);
  saves rewrite the same rows. Sessions stay bounded by one active session at a time, as today. Free
  text is one 50-character name with no control characters, rendered as plain text (never as markup).
  No rate limit is added; the save path is listed for the S19 rate-limit audit item with the others.
- **Privacy:** §B.6. No new sensitive category: a definition is the user's chosen exercises and a name.
  No analytics event (D-009). `THREAT_MODEL.md` gains a row at implementation: user-entered names in
  history, export and Health Connect.

## Alternatives

- **Device-only or device-then-sync definitions** (§B.1 options 1 and 3): workable; rejected for
  durability and for the two-store cost. Q-1 keeps option 1 open.
- **Custom workouts as private `workout_releases`:** reuses the player and the snapshot helper
  untouched, but puts user rows in the immutable, publicly readable catalog: every catalog policy, the
  release guards, the import fingerprints and the publish preconditions would need an owner exception.
  Rejected.
- **The definition as a JSONB column:** fewer tables, but AGENTS.md reserves JSONB for snapshots and
  external payloads, not for the exercise relationship; and `exercise_id` would lose its foreign key.
  Rejected.
- **Running a custom workout through `start_free_workout` with an items parameter:** one RPC fewer, but
  two validation trees in one function and a changed signature (drop and recreate, the PGRST203
  overload problem RFC-0003 §1 avoided). Rejected for a separate RPC.
- **Server snapshots the definition at a revision** (`start_custom_workout(p_custom_workout_id,
  p_revision)`): smaller payload, but an offline run edited or deleted on another phone before the
  replay would be refused or would snapshot items the device never played. Rejected for the
  client-sent, server-validated item list.
- **Direct PostgREST insert/update of definitions** (RFC-0007's body-measurements pattern): fewer
  functions, but the replace-all-items write is transactional, needs the count limit and the revision
  check, and is retried; S04-D06 and AGENTS.md put that behind an RPC. Rejected.
- **No allow-list, every published exercise usable:** closer to the reference, but leaves the coach no
  way to keep a technique-dependent exercise out of unsupervised workouts. Rejected; the allow-list can
  hold every exercise if the coach wants that.

## Rollout, migration and rollback/forward fix

### F. Migration order

One file, `supabase migration new custom_workouts`, forward only:

1. `create type public.custom_library_kind`; `create table public.custom_library_entries` with its
   trigger, RLS, policy, grants and revoke from `anon`.
2. `create table public.custom_workouts`, `public.custom_workout_items`, indexes, trigger, RLS,
   policies, grants (`select`; `delete` on `custom_workouts` only).
3. `workout_sessions` and `session_exercises` changes of §C.4 (`not valid`, then `validate`).
4. `private.snapshot_custom_session_exercises`; `create or replace private.session_json`.
5. `create function public.save_custom_workout`, `public.start_custom_workout`, revoke/grant.
6. `create or replace public.start_free_workout` from the body current on `main` (`is distinct from`
   only).
7. `create or replace public.export_my_data` from the body current on `main` (left joins, the new
   section, `v_all_sections` gains `custom_workouts`).
8. `create function private.import_custom_library`.
9. The `private` revoke sweep (S06-D06).

Content and seed: `backend/content/custom-library.v1.json` (content 1.0.0: 29 entries, §B.4/§B.5,
`unapproved` until the coach signs), `backend/supabase/seed/040_custom_library.sql` (generated), one
`[db.seed] sql_paths` entry in `backend/supabase/config.toml`, the `catalog.mjs` check and render.

### Rollback / forward fix

- **Turn the feature off without a schema change:** unlist every library entry (an import with an empty
  list): saves and new starts are refused with `CUSTOM_EXERCISE_UNAVAILABLE`; history and definitions
  stay. The client hides the Home card behind a const flag in the same release.
- **A broken RPC:** a corrective migration revokes `execute` or redefines it.
- **The nullability is not reverted** once a custom session exists: re-adding `not null` would delete
  user history. The checks can be dropped by a corrective migration if one proves wrong.
- **Dropping the tables** is a privacy action (it deletes user content) and needs its own decision; it is
  never a rollback step.
- **A broken client** stops calling the new RPCs; old documents and reads stay valid.

## Test and observability plan

### G. pgTAP (new file `backend/supabase/tests/database/2200_custom_workouts.sql`, rows `T-238`…)

`A` and `B` are permanent users, `G` a guest, `ANON` anonymous, `PG` the trusted admin.

| Row | Actor | Case | Expected |
|---|---|---|---|
| T-238 | `A`, `ANON` | read `custom_library_entries`; read an unlisted row; insert/update/delete it | listed rows only; unlisted hidden; writes `42501`; `ANON` denied |
| T-239 | `A`, `B`, `ANON` | own definitions and items read; `B` reads `A`'s; direct insert/update of either table | `A` sees own; `B` zero rows; writes `42501`; `ANON` denied |
| T-240 | `A`, `B` | `A` deletes own definition twice; `B` deletes `A`'s | 1 then 0 rows, items gone by cascade; `B` 0 rows and `A`'s row intact |
| T-241 | `A` | create via `save_custom_workout`; replay the same call; same id with other content and base null | revision 1 with ordered items; `replayed = true`, same revision; `IDEMPOTENCY_PAYLOAD_MISMATCH` |
| T-242 | `A`, `B` | update with base 1 (reorder, changed target, one removed); replay; stale base; base for a deleted id; `B` saves with `A`'s id | revision 2, items replaced; `replayed = true`; `CUSTOM_WORKOUT_CONFLICT` with `current_revision`; `CUSTOM_WORKOUT_NOT_FOUND`; `IDEMPOTENCY_PAYLOAD_MISMATCH` without `existing_id`, `A`'s row unchanged |
| T-243 | `A` | name empty, 51 characters, a control character; rest 181; empty items; 31 items; reps 0 and 101; seconds 4 and 601; `distance`; an excluded exercise (`kettlebell-swing`); an unlisted one | `INVALID_ARGUMENT` with `field`/`index`; `PAYLOAD_TOO_LARGE`; `CUSTOM_EXERCISE_UNAVAILABLE` `not_in_library` with `index` |
| T-244 | `A` | the 50th and 51st create; an update at 50; a create after one delete; two creates in parallel at 49 | ok; `CUSTOM_WORKOUT_LIMIT_REACHED` (`limit: 50`); ok; ok; exactly one succeeds |
| T-245 | `A` | `start_custom_workout` happy path | session with enrolment/day/release null, `custom_title`, `custom_workout_id`; rows in payload order with null `workout_item_id`, `origin: custom` and the exact §C.4 snapshot; response shape |
| T-246 | `A` | replay same items; replay other items; a custom id through `start_free_workout` and `start_workout`; a free and a programme id through `start_custom_workout` | `created = false`; `IDEMPOTENCY_PAYLOAD_MISMATCH` five times. The `start_free_workout` case **fails on today's body** (regression for `<>`) |
| T-247 | `A`, `PG` | draft release; unknown id; retire or unlist before / after `p_started_at`; definition deleted before the call; `B`'s definition id | `not_published`, `not_found`, `not_in_library`; the "after" cases start; session stores `custom_workout_id` null in the last two, no error |
| T-248 | `A`, `G`, new user | no consents; withdrawn health notice; a guest with the four consents; active free or programme session then a custom start (and the reverse); `p_started_at` 15 days ago or 10 minutes ahead | `ONBOARDING_INCOMPLETE` (`["consents"]`) twice; the guest starts; `SESSION_ACTIVE_EXISTS` both ways; `TIMESTAMP_OUT_OF_RANGE` |
| T-249 | `A` | log sets, complete, replay completion; abandon another custom session | totals by the shared formula, `"enrollment": null`, `finished_local_date` stamped; `already_completed = true`; abandoned has no local date |
| T-250 | `A` | a completed and an abandoned custom session, each metric | completed counted in `metrics_totals`, `metrics_weekly_goal`, `metrics_current_streak()`, `metrics_best_streak()` (M2 vectors: two untrained days keep, three break); absent from `metrics_program_progress`; abandoned counted nowhere |
| T-251 | `PG` | a session with a release and a custom title; a custom session with an enrolment; a `session_exercises` row with a null item and no `origin`, or an item and `origin: custom`; delete the definition of a completed session | `23514` four times; the session keeps its title and snapshot, `custom_workout_id` null |
| T-252 | `A`, `B` | `export_my_data` full and paged with `p_sections = ['custom_workouts', 'workout_sessions']` | `custom_workouts` with items, keys and names; custom sessions present with `workout_key` null and the title; nothing of `B`; T-204 passes with sixteen tables |
| T-253 | `A`, `G` | `delete_training_history`; health-notice withdrawal; `delete_my_account`; the guest cleanup | custom sessions destroyed and definitions kept (twice); then definitions removed with the account; the guest's removed |
| T-254 | `PG` | invariants | `P-004` 43 tables (40 + 3); `P-005` fourteen named functions, pinned `search_path`, no `PUBLIC`/`anon` execute; RLS on the three new tables; T-184 sixteen user-owned tables, every edge cascading **except** `workout_sessions_custom_fk` (`set null`), which T-184 now allows by name because `workout_sessions` also cascades from `auth.users` |
| T-255 | `PG` | `import_custom_library`: dry run; create; change a default; unlist; unknown slug; an exercise with no published release; a target out of range; a duplicate rank | report counts and no write on dry run; `CONTENT_IMPORT_INVALID` / `CONTENT_REFERENCE_MISSING` on the bad payloads |

The existing rows stay green unchanged, apart from T-184/T-204 (sixteen tables) and the P-005 list,
which CW1a updates with the reason.

### Other checks

- `node backend/scripts/catalog.mjs check` and `build` (library digest recorded); `programs.mjs check`
  unchanged.
- `supabase db lint` and `supabase db advisors`: no new finding beyond two more `0029` WARN rows for the
  new `security definer` RPCs.
- A shared vector file `contracts/backend/custom-snapshot-vectors.v1.json` (definition → expected
  snapshot rows), read by pgTAP T-245 and by a client unit test, so the plan and the snapshot cannot
  drift (the S16/S18 lesson).
- Every contract example executed over PostgREST on development with a synthetic user's JWT, the user
  deleted afterwards.
- **Client:** unit tests for the save state machine (create, replay, conflict, not found, limit,
  unavailable), plan building from vectors, both replay paths and the stored document (old and new);
  widget tests for every state of the list, the add sheet, the filter sheet and the builder, including
  reorder by the TalkBack actions; goldens AR/EN at 100 % and 200 % (rendered on Windows by the
  coordinator); one integration test (create → run offline → force-stop → replay → history) compiled
  and run in the device round.
- **Observability:** no analytics (D-009). The coordinator measures use with SQL on development or
  staging (`count(*) where custom_title is not null` by status; definitions per user).

## Open questions and decision

### H. Open questions (with recommended answers)

| # | Question | For | Recommended answer |
|---|---|---|---|
| Q-1 | Where do definitions live? | owner | **Server** (§B.1). Device-only is the fallback if the owner wants CW1 without a database session; the start RPC and the player work are the same. |
| Q-2 | Save through a `security definer` RPC, delete directly under RLS? | backend | **Yes** (S04-D06 for the retried transactional write; delete is idempotent). |
| Q-3 | Library size target | owner | **AZM's catalog, not 369:** 29 now, CONTENT_PLAN_V2's 80 at launch content; each new exercise enters the library by content import after coach review and media (D-046/ART1). |
| Q-4 | Which exercises are excluded? | coach | **Allow-list; exclude `kettlebell-swing`** in the first list; the coach may add exclusions, and later use RFC-0001 tags. |
| Q-5 | Is a definition a preference (kept on withdrawal and reset) or a training record (destroyed)? | legal, owner | **Preference** under `privacy`, kept like goals and equipment; deleted with the account; custom **sessions** are training records and are destroyed as today. |
| Q-6 | Limits | coordinator | **50** definitions, **30** items, name **50** characters, reps 1–100, seconds 5–600, rest 0–180 s (default 20 s). |
| Q-7 | Offline behaviour | coordinator | Build, edit and delete **online only**; run offline from the cached definition (replayed later). An offline-edit outbox is a later row if users ask. |
| Q-8 | Counting | owner | Like a free workout: history, totals, weekly goal, current and best streak (M2); **not** programme progress; D-033 unchanged. |
| Q-9 | Entitlement | owner | **None** under D-044. If pricing later gates it, `start_custom_workout` gains the `start_free_workout` step-6 check against a new entitlement key, behind `free_access_until`. |
| Q-10 | Contract versioning | coordinator | In-place bumps after BEP1 (data-access 1.6.0, rpc-workout-runtime 1.4.0, error-codes 1.7.0, data-export 1.3.0, metrics 1.2.1) and a new rpc-custom-workout 1.0.0, under the pre-launch exception. |
| Q-11 | Safety copy and where it shows | coach, legal | The §B.5 texts: a one-time sheet before the first save and a permanent line on the preview; final wording by the coach and the legal review. |
| Q-12 | Health Connect title for a custom run | privacy | **The custom name**, as the user typed it (only when they enabled the sync). |
| Q-13 | Snapshot version for custom rows | backend | **Keep version 1** with an `origin: "custom"` key; RFC-0001 keeps 3 (RFC-0007 Q-7). |
| Q-14 | Sessions | coordinator | **Split:** CW1a (backend, local, database) then CW1b (frontend, cloud, on mocks once CW1a's contracts are reviewed), as RFC-0003 and RFC-0007 did; the SESSIONS row CW1 (integration) is replaced by the two. A separate integration session is not needed if CW1a executes every contract example and CW1b's integration test runs in the device round against development. |
| Q-15 | A history row whose definition was deleted | coordinator | Show it with its title; tapping it shows "This workout was deleted"; no re-creation. |

### I. Bounded implementation briefs

#### I.1 CW1a (backend, local, database)

- **Recommended model/effort:** Claude Opus / high. Runs on the owner's machine (database-bound).
- **Objective:** implement §C.1–§C.5 and §F, the library content file and import, pgTAP T-238…T-255,
  the contract changes of §E and the snapshot vectors.
- **Non-goals:** any `frontend/` change; new exercises or media; entitlement; offline edit.
- **Depends on:** this RFC `Accepted` with Q-1, Q-2, Q-4, Q-5, Q-6, Q-10, Q-13 answered; BEP1 merged
  (contract numbers; not concurrent with BEP1 because both edit the contracts, `ACCESS_MATRIX.md` and
  `DATA_MODEL.md`).
- **Allowed paths (≈15 files):** `backend/supabase/migrations/<new>_custom_workouts.sql`,
  `backend/supabase/tests/database/2200_custom_workouts.sql` and the existing test files that pin
  T-184/T-204/P-005, `backend/content/custom-library.v1.json`, `backend/scripts/catalog.mjs`,
  `backend/supabase/seed/040_custom_library.sql` (generated), `backend/supabase/config.toml` (`[db.seed]
  sql_paths` only), `backend/content/README.md` and `backend/supabase/seed/README.md` (the new file's entry), `contracts/backend/{data-access,rpc-workout-runtime,error-codes,data-export,metrics}.v1.md`,
  `contracts/backend/rpc-custom-workout.v1.md` (new), `contracts/backend/custom-snapshot-vectors.v1.json`
  (new), `contracts/README.md`, `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,THREAT_MODEL}.md`,
  `docs/handoffs/**`, `docs/STATUS.md`.
- **Acceptance criteria:**
  1. The migration applies on development with `supabase db push` (dry run first); no applied
     migration edited.
  2. T-238…T-255 pass; the full pgTAP suite passes with T-184/T-204/P-005 updated and explained;
     `db lint` clean; advisors show only the two expected `0029` rows.
  3. `catalog.mjs check` passes; the library import (dry run, then real) lists 29 entries on
     development.
  4. Every example of §C.5 and both RPCs executed over PostgREST with a synthetic user's JWT, responses
     recorded in the contracts' change log, the user deleted.
- **Verification commands:** `supabase db push --dry-run`; `supabase db push`; `supabase test db`
  (or the pgTAP runner on development); `supabase db lint`; `supabase db advisors`;
  `node backend/scripts/catalog.mjs check`; `node backend/scripts/programs.mjs check`;
  `pwsh docs/delivery/verify-governance.ps1`; `git diff --check`.

#### I.2 CW1b (frontend, cloud)

- **Recommended model/effort:** Claude Opus / high. Split into CW1b-1 (data, builder, list) and CW1b-2
  (player, history, stored document) if it passes about 15 hand-written files.
- **Objective:** §C.6 and §D on the CW1a contracts: `features/custom_workouts` (list, builder, add and
  filter sheets, safety sheet), the Home entry card, `AzmBackend` methods `fetchCustomLibrary`,
  `fetchCustomWorkouts`, `saveCustomWorkout`, `deleteCustomWorkout`, `startCustomWorkout` in
  `SupabaseBackend` and `MockBackend` (mock answers every §C.3/§C.4 error), the plan builder and
  vectors, the stored-document keys and replay routing, history labels, an ARB block with prefix
  `cw1b` appended at the end of both files.
- **Non-goals:** backend changes; new media; music, video, replace exercise.
- **Depends on:** CW1a's contract bumps reviewed (AGENTS.md: frontend in parallel once the contract is
  accepted); RP3b and RP4b merged (they own the preview, player and history surfaces).
- **Allowed paths:** `frontend/lib/features/custom_workouts/**` (new),
  `frontend/lib/features/{workout,progress,home}/**`, `frontend/lib/core/{backend,mocks,models}/**`,
  `frontend/lib/app/router/**`, `frontend/lib/app/l10n/app_{en,ar}.arb` (one appended block),
  `frontend/test/**`, `frontend/integration_test/**`, `docs/design/UI_CONTRACT.md` (a new UI row naming
  `p077`–`p080` and the [WIREFRAME] screens), `docs/handoffs/**`, `docs/STATUS.md`.
- **Acceptance criteria:**
  1. Create, name, add with filters and search, set reps or seconds, reorder (drag and TalkBack
     actions), edit, delete and run a custom workout, in Arabic RTL and English LTR, against the mock.
  2. Every state of §D has a widget test (loading, empty, error, offline, success, saving, conflict,
     not found, unavailable, limit).
  3. The plan built on the device equals the shared vectors; an old stored document still restores; a
     custom run survives force-stop and offline replay (integration test compiled, awaiting device).
  4. History shows custom rows with the chip and the deleted-definition case; D-033 holds for a custom
     run (unit test).
  5. Goldens AR/EN at 100 % and 200 % listed for the coordinator's Windows render; accessibility
     guideline tests pass.
- **Verification commands:** `cd frontend && flutter pub get && flutter gen-l10n`;
  `dart format --output=none --set-exit-if-changed lib test integration_test`; `flutter analyze`;
  `flutter test`; `pwsh docs/delivery/verify-governance.ps1`; `git diff --check`; device steps in the
  batched round.

### Decision

**Proposed.** No implementation may start until the coordinator (under the owner's delegation) records
`Accepted` with the answers to at least Q-1, Q-2, Q-4, Q-5, Q-6, Q-10, Q-13 and Q-14, and the backend and
frontend owners review §C and §D. AGENTS.md requires an accepted RFC for this work: it adds tables and
RLS, changes the offline-sync document and touches privacy (export and deletion).
