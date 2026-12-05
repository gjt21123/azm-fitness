# RFC-0009: Content parity at scale

- Status: **Accepted** 2026-10-29 by the coordinator under the owner's delegation (D-056; recommended answers Q-1..Q-16); coach and physiotherapist answers stay provisional until their reviews
- Proposed: 2026-10-29 (DOC7, docs lane, cloud)
- Author/owner: DOC7 docs session; accountable owner is the product owner (D-054). The coordinator accepts the
  recommended answers under the owner's delegation.
- Reviewers: backend lead (schema, import, RLS, pgTAP), frontend lead (data-access, filters, level selector,
  sections, placeholders), content owner, the certified coach and the physiotherapist (CONTENT_PLAN_V2 gate)
- Deadline: before the first authoring row (CNT4a, §I) starts
- Affected sessions/modules: `backend/content/**`, `backend/scripts/{catalog,programs}.mjs`, the content
  import functions, `contracts/backend/data-access.v1.md`, the frontend catalog, library, programme, Discover
  and Home features; rows CNT3a/b, CNT4a–g, CNT5a–d, CNT6, CL1a/b (§I)
- Builds on: [RFC-0001](RFC-0001-content-schema-v2.md) (**still Proposed**; this RFC asks for its acceptance
  with the amendments in §C.1), [RFC-0003](RFC-0003-free-workout.md), [RFC-0007](RFC-0007-parity-server-support.md),
  [RFC-0008](RFC-0008-custom-workouts.md), [ADR-0003](../adr/0003-immutable-content-releases.md),
  [CONTENT_PLAN_V2](../../product/CONTENT_PLAN_V2.md)

## Problem and non-goals

### A. Problem

The owner's direction of 2026-10-29 (D-054, recorded by the coordinator) is that AZM's content must
match the content of the design reference 1.8.0 with Premium. All of it is free under D-044. That means:

- the full exercise library;
- every programme and challenge;
- every Discover and Home section;
- body focus across 7 areas × 3 levels;
- the custom-builder library.

AZM writes its own text. Names of standard movements are generic, and nothing descriptive is copied.
Media come later (D-046, ART1, ART2), and placeholders are allowed until then.

The gap, from the 1.8.0 capture (the private design captures, REA2) against `main` at `185334c`:

| Content | Reference 1.8.0 | AZM today | Evidence |
|---|---|---|---|
| Exercise library | **369** ("كل المناطق (369)") | 30 (content 1.1.0) | p077, p078 |
| Library filters | 7 areas (abs, chest, back, arm, legs, glutes, shoulder), 3 difficulties, 3 types (warm-up, stretch, training), an equipment toggle | areas derived from muscles; type only on `custom_library_entries`; no stretch exists | p078, p028 |
| Shoulder area alone | 45 | 2 | p027, p028 "مصفّى (45)" |
| Programmes and challenges | **11** in the list; a 12th, "weight loss for women, 28 days", appears only in the fat-burn topic list | 8 (6 launch + 2 CNT1 challenges) | p016–p021, p076 |
| Programme level selector | beginner/intermediate wheel on the day-list programmes | none (one difficulty per programme) | p141, p043 |
| Body focus | 7 areas × 3 levels = **21** workouts (abs, arm, forearm, chest, legs, glutes, back & shoulders) | 5 × 3 = 15 (no forearm, no glutes) | p065–p071 |
| Standalone Discover/Home workouts | about 38 distinct named workouts seen (§B.4), plus lists not opened | 11 launch workouts | p005–p008, p012–p014, p076, p081–p093 |
| Custom-builder library | the whole 369 | 29 (RFC-0008, `kettlebell-swing` excluded) | p077 |

Three findings shape the design:

1. **The 369 counts sides separately.** The reference lists `LYING TWIST STRETCH RIGHT`,
   `SIDE-LYING FLOOR STRETCH LEFT` and `… RIGHT` as separate exercises (p077, p023, p024). AZM states
   one-sidedness with `per_side` (RFC-0001 §A, CONTENT_PLAN_V2 rule 9) and the player says "switch sides".
   So **369 is a count of reference rows, not of AZM entries**. A reference left/right pair is one AZM
   entry. The exact number of pairs is not visible in the captures, so it is **confirmed by REA3**.
2. **The library and body-focus area sets differ.** The library filter has seven exercise areas: abs,
   chest, back, arm, legs, glutes and shoulder (p078). Body focus has seven workout areas: abs, arm,
   forearm, chest, legs, glutes, and back & shoulders (p065–p071). AZM keeps them as two closed sets (§C.2).
3. **A latent import defect blocks re-releasing exercises.** `private.workout_release_canonical()`
   (`20260905180001_program_import.sql`) fingerprints a workout item by its exercise **slug**. When an
   exercise is re-released (`p_allow_new_release`), the old release is retired, but every workout whose
   items name it is `skipped` by the programme import. The workout keeps pointing at the **retired**
   exercise release, so its preview and player show the old name, steps and media while the catalog shows
   the new ones. Today this is harmless because no exercise has been re-released. It becomes certain once
   RFC-0001's tag backfill re-releases all 30. Found by reading the code; not executed (no database
   access). This is DOC7-F01, and §C.6 gives the fix.

### Non-goals

- **No copied text, media or names of programmes.** Programme, workout, section and banner names are
  AZM's own. Claims the reference makes and AZM cannot support are replaced, not translated (§B.3: height
  increase, sexual-performance Kegel copy, "immunity", spot fat reduction).
- **No media production.** Media stay with D-046/ART1/ART2/SF4/SF4i. This RFC fixes only the stable key
  and the binding that let media arrive without a content migration (§F).
- **No plan generation and no "personalised" algorithm.** The "for you" card shows the full-body challenge
  at the user's onboarding level (ONB-11 stays rejected).
- **No user health data.** `pregnancy_safe` and joint loads describe exercises (RFC-0001).
- **No pregnancy or postnatal programme** (CONTENT_PLAN_V2 §1). The pelvic-floor programme is a general
  physio-led programme, and it is gated on the physiotherapist (§B.3, Q-6).
- **Not the device or media rounds.** The device round is DV3; the media rounds are ART2 and SF4.
- **No new monetisation.** Everything is free under D-044. Entitlement columns stay null.

## User and system impact

- Users get the reference's breadth: about 350 exercises, about 70 listed workouts, 26 programme releases
  across 12 programme themes, 21 body-focus workouts, Home/Discover sections, a level selector, and a
  builder library over the whole catalog. All text is Arabic-first with English, with no ads and no
  paywall.
- Editors get one JSON shard per area with a fixed template, a validator that reports counts against the
  targets, pre-allocated ids so seven sessions can author in parallel without conflicts, and media keys
  that never change.
- The database gets the RFC-0001 tags and relations and five curation tables (§C.3). It keeps every
  published release immutable (ADR-0003). Placement (area, topic, section, level family, media binding)
  lives in curation tables keyed by stable identities, the RFC-0003 `free_workout_listings` pattern, so
  moving a workout between sections or attaching a video never creates a release.
- The reviewers get a large queue: about 320 new exercises and about 220 new workouts. §G stages it by
  row, so the review need not be a single block at the end.

## Proposed design

### B. Target counts and catalog shape

Counts marked **(REA3)** are not visible in the REA2 captures. REA3, the phone inventory capture running
in parallel, confirms them. The coordinator then adjusts the targets by editing §B and the row briefs; no
schema depends on an exact count.

#### B.1 Exercises: 350 AZM entries (planning target)

**Target.** 350 entries in total: the 30 of content 1.1.0 plus 320 new ones. That number is 369 minus an
estimated 19 left/right pairs. When REA3 reports the real number of reference movements with the pairs
folded, the target becomes that number:

- if it exceeds 360, an eighth authoring row is added (§I);
- if it falls below 330, the rows shrink.

Reference **movements** are covered one-to-one by an AZM movement with AZM's own name and text. Where the
reference has a movement AZM's coach rejects as unsafe or pointless, AZM substitutes a sound one and lists
the substitution in the row's handoff.

**By exercise area** (the library's seven areas, §C.2, plus `full_body` for whole-body and cardio
movements, which the library lists under "all"):

| Area | Existing (1.1.0) | New | Total | Reference | Row |
|---|---|---|---|---|---|
| abs (`abs`) | 5 | 50 | 55 | (REA3) | CNT4a |
| chest (`chest`) | 3 | 44 | 47 | (REA3) | CNT4b |
| back (`back`) | 4 | 44 | 48 | (REA3) | CNT4c |
| arm, incl. forearm and wrist (`arm`) | 2 | 46 | 48 | (REA3) | CNT4d |
| shoulder, incl. neck (`shoulder`) | 2 | 46 | 48 | **45** (p028) | CNT4e |
| legs (`leg`) | 9 | 46 | 55 | (REA3) | CNT4f |
| glutes and hips (`glute`) + whole-body/cardio (`full_body`) | 4 + 1 | 26 + 18 | 30 + 19 | (REA3) | CNT4g |
| **Total** | **30** | **320** | **350** | **369 rows** | |

**By type** (`library_kind`, §C.3.1). Stretches dominate because the reference ships many one-sided
stretches:

| Type | Target | Rule |
|---|---|---|
| `training` | 230 | work sets; may also appear as a "Prime" item in a warm-up |
| `warmup` | 42 | dynamic mobility and raise (CONTENT_PLAN_V2 rule 1); never a static hold |
| `stretch` | 78 | static and cool-down stretches and breathing; the only kind allowed in a cool-down block |

Each area row carries at least 6 stretches and 4 warm-ups. The abs row includes diaphragmatic breathing.
The shoulder row includes neck mobility.

**By level:** beginner 140, intermediate 130, advanced 80. Each row is within ±5 of 40 % B / 37 % I /
23 % A of its own new entries.

**By equipment.** At least 280 entries (80 %) have no `required` equipment; household fixtures are allowed,
as in CONTENT_PLAN_V2 §3. The 70 with equipment use only the existing codes: `dumbbells` about 40,
`resistance_band` about 15, `pull_up_bar` about 5, `kettlebell` about 5, `jump_rope` about 3, `bench` 0 and
`chair` 0, because of the SC1 rule that a sofa or stair is used instead. The reference's "with equipment"
lists (p089, p090 banner) are **(REA3)**.

**By impact.** Every `impact = high` entry has a `joint_friendly_swap` or a `regression` with
`impact ≠ high` (CONTENT_PLAN_V2 rule 7). Expect about 30 high-impact entries.

**Per side.** Every one-sided movement is one entry with `per_side = true`, and its last step says "per
side/leg/arm". A reference left/right pair is never authored as two entries.

#### B.2 Body focus: 7 areas × 3 levels = 21 workouts

| Workout area (`workout_area`) | Beginner / intermediate / advanced | AZM today | New | Reference duration • items (B / I / A) |
|---|---|---|---|---|
| `abs` | `abs-*` | 3 | 0 | 16 • 16 / 25 • 21 / 28 • 21 (p065) |
| `arm` | `arm-*` | 3 | 0 (CNT1's need equipment; equipment-free versions are standalone workouts, §B.4) | 18 • 19 / 23 • 25 / 31 • 28 (p066) |
| `forearm` (**new value**) | `forearm-*` | 0 | 3 | 20 • 24 / 23 • 24 / 24 • 24 (p067) |
| `chest` | `chest-*` | 3 | 0 | 8 • 11 / 13 • 14 / 18 • 16 (p068) |
| `leg` | `leg-*` | 3 | 0 | 23 • 23 / 31 • 36 / 40 • 43 (p069) |
| `glute` (**new value**, RFC-0007 Q-2 spelling) | `glute-*` | 0 | 3 | 16 • 15 / 19 • 17 / 20 • 18 (p070) |
| `shoulder_back` | `shoulder-back-*` | 3 | 0 | 15 • 17 / 19 • 17 / 21 • 17 (p071) |

The reference numbers are context, not targets. AZM's durations are derived from the recipe
(`programs.mjs`) and follow CONTENT_PLAN_V2 rules 1, 2 and 8: a real warm-up and cool-down, and honest
minutes. CNT1's `abs-advanced`, `chest-advanced` and `leg-advanced` keep a `level_reason` only until
advanced exercises exist. CNT5d then re-releases them with an advanced main block and drops the reason.

#### B.3 Programmes: 12 themes, 26 programme releases (AZM's own names)

Programme **families** group the levels of one theme (§C.3.3). Schedules follow the existing rule: whole
weeks, and exactly `sessions_per_week` days in each, so rest days are absent rows. Progression comes from
week-specific workouts, as in CNT1, never from editing a published one.

| # | Reference theme (evidence) | AZM family key | AZM name (ar / en) | Levels | Weeks × sessions | Map style | Status |
|---|---|---|---|---|---|---|---|
| 1 | Full-body sculpt, "for you", 28 d, 9–26 min (p002, p040) | `full-body-challenge` | تحدي الجسم كاملاً ٢٨ يوماً / 28-day full-body challenge | B (exists), **I, A** | 4 × 5 | week grid | extend |
| 2 | Belly-fat burn, 14 d, day list (p043) | `core-burn-14` | ١٤ يوماً: جذع أقوى / 14-day stronger core | **B, I** | 2 × 6 | day list | new |
| 3 | "Big body" upper body, 28 d (p045) | `upper-body-28` | ٢٨ يوماً: الجزء العلوي بلا معدات / 28-day upper body, no equipment | **I** | 4 × 5 | week grid | new |
| 4 | Calisthenics, 28 d (p047) | `calisthenics-28` | أساسيات وزن الجسم ٢٨ يوماً / 28-day bodyweight skills | **I** | 4 × 4 | week grid | new |
| 5 | Kegel, 14 d (p063) | `pelvic-floor-14` | قاع الحوض ١٤ يوماً / 14-day pelvic floor | **B** | 2 × 7 | week grid | new, **physio-authored gate** (Q-6) |
| 6 | Abs challenge, 30 d, day list (p049) | `core-30` (CONTENT_PLAN_V2 §4.2) | تحدي الجذع ٣٠ يوم تدريب / 30-day core challenge | **B, I** | 5 × 6 | day list | new |
| 7 | Dumbbell muscles, 30 d, day list (p055) | `dumbbell-30` | ٣٠ يوماً بالدمبل / 30 days with dumbbells | **B, I** | 5 × 6 | day list | new; `dumbbell-strength` stays |
| 8 | Lower body, 28 d (p053) | `lower-body-challenge` | تحدي الجزء السفلي ٢٨ يوماً / 28-day lower-body challenge | B (exists), **I** | 4 × 5 | week grid | extend |
| 9 | Height increase, 28 d (p061) | `posture-28` | ٢٨ يوماً: قامة مستقيمة / 28-day posture and mobility | **B** | 4 × 5 | week grid | new, **replaces the claim** (Q-5) |
| 10 | Weight loss for men, 30 d, 5–10 min (p059) | `fat-loss-men-30` | خسارة الوزن للرجال ٣٠ يوم تدريب / 30-day weight loss for men | **B, I** | 5 × 6 | day list | new |
| 11 | Full-body workout, 28 d, beginner (p051) | `full-body-28` | ٢٨ يوماً للجسم كله / 28-day whole body | **B** | 4 × 5 | week grid | new |
| 12 | Weight loss for women, 28 d (p076 only) | `fat-loss-women-28` | خسارة الوزن للنساء ٢٨ يوماً / 28-day weight loss for women | **B, I** (REA3) | 4 × 5 | (REA3) | new |

The table adds 18 new programme releases: two each for families 1, 2, 6, 7, 10 and 12, and one each for
3, 4, 5, 8, 9 and 11. Six existing programmes (`home-start`, `bodyweight-foundations`, `fat-loss-circuits`,
`dumbbell-strength`, `endurance-builder`, `advanced-conditioning`) stay published and listed as one-level
families. That makes **26 programme releases** in 18 families.

The following are **(REA3)**:

- the levels each reference programme offers (only the belly-fat picker was opened, p141: beginner and
  intermediate);
- the rest-day pattern of the week-grid programmes;
- whether programme 12 is in the programme list at all.

**Rules for the content rows.**

- **"30 days" copy.** Thirty training days are 5 weeks × 6 sessions (CONTENT_PLAN_V2 §4). A calendar-exact
  30 days would need a partial week, so the title says "٣٠ يوم تدريب" (Q-4).
- **Rest days.** The reference rests on days 4 and 8, three days on and one off, which gives unequal counts
  per week. AZM rests on day 4, or on days 4 and 7, of every week, so the existing "exactly
  `sessions_per_week`" rule holds with no schema change.
- **Honest copy.** Programme 2 does not promise spot fat loss (rule 8). Programme 9 says plainly that
  exercise does not make an adult taller and promises posture, mobility and back strength only (Q-5).
  Programme 5 makes no sexual-performance claim and carries the physiotherapist's referral line (Q-6).
  Programmes 10 and 12 are ordinary programmes that anyone may follow; only the names target a sex (Q-7).
- **Rules every programme follows.** CONTENT_PLAN_V2 §2 applies: RAMP warm-up, a real cool-down, the
  4-week cycle with a deload, push:pull 1:1, a no-jump variant through swaps, honest durations and
  explicit per-side. Exception: CNT1's W4 peak week stays as the coach decides (CNT1 handoff).
- **Workout budget.** These programmes need about 178 new week-specific workouts:
  - 8 per 28-day level, at 2 a week, in families 1, 3, 4, 8, 9 and 11, and in both levels of family 12;
  - 15 per 30-day level, at 3 a week, in families 6, 7 and 10;
  - 6 per level in family 2;
  - 4 in family 5.

**Programme list tabs** (p016, p057): All, muscle building, weight loss, full body.
D-062 replaces the original goal/focus-derived classification with independently curated,
many-to-many membership for each AZM programme. Eligibility is resolved before display order;
primary goal and personal level/focus identity remain unchanged. The observed p057
beginner/full-body template belongs to Muscle building and appears first with its personalized badge.
This does not classify the other eleven templates. Unverified mappings stay explicitly unverified;
coach approval for publishing workouts remains a separate gate.

**CT24 amendment — shared-contract design accepted for implementation.**
[Programme tab membership v1](../../../contracts/backend/program-tab-membership.v1.md)
defines explicit per-tab inclusion/exclusion, unknown-tab legacy fallback and an additive
relational read. It supersedes the goal/focus derivation in M5 below only for versioned membership
rows after frontend/backend acceptance. Existing deployments retain their current behavior until the
reviewed implementation is merged. No schema, import, published release or product code is changed
by this amendment. The approved p057 Muscle inclusion can ship alone; absent decisions for its other
tabs preserve their existing behavior without claiming new classification approval. Other tabs and editorial sections retain their independent rules.

#### B.4 Discover and Home sections, and their workouts

The reference composes Home and Discover from editorial sections. AZM reproduces the **structure** with
its own section names and workouts. A section is curation (§C.3.4), so its membership changes without a
release.

| Surface | Section (reference, evidence) | Layout | AZM content (own names, own workouts) | Items |
|---|---|---|---|---|
| Home | Challenge carousel + "more" (p002, p016) | carousel | programme families, "for you" first at the onboarding level | 12 families |
| Home | Body focus (p065–p071) | area tabs | §B.2 | 21 |
| Home | Topic chips: recent, with equipment, intermediate, keep fit, fat burn, advanced, beginner (p065) | chips | "recent" is history; levels filter listings; topics are §C.3.2; "with equipment" is derived | – |
| Home | Custom workout card (p004) | card | RFC-0008 builder | – |
| Home | Recommended: "height increase" card (p004) | card | AZM posture workout (`posture-daily`), never a height claim | 1 |
| Home | Just for you + more (p005, p081) | rows | upper-body stretch, arms without push-ups, 3-move core finisher, glute shaping, dumbbell core, plank ladder | 6 |
| Home | Stretch and warm up + more (p083) | rows | upper-body stretch, lower-back care, morning mobility, 5-minute pre-workout warm-up, full-body stretch, lower-body stretch, neck and shoulder release, bedtime stretch | 8 |
| Home | Popular goals: muscle building / fat burn / keep fit (p084–p086) | tabs × 3 | 3 each: broader shoulders, quad builder, glute builder; triceps in 7, core burn beginner, 3-move core finisher; lower-back care, gentle daily movement, shoulder tension release | 9 (some shared) |
| Discover | Banners (p087, p088) | banner | 3-move core finisher; "move more, stay fit" (5 exercises) | 2 (REA3 for more) |
| Discover | Picked for you (p087) | rows | core burn beginner; fat burn without jumping | 2+ (REA3) |
| Discover | For beginners (p088) | carousel | 4-move abs, legs without jumping, arms without push-ups | 3+ (REA3) |
| Discover | Quick workout (p088) | rows | Tabata 6 minutes; 3-move core finisher | 2 |
| Discover | Challenge (p089) | carousel | plank ladder, chest blast, advanced core HIIT | 3+ (REA3) |
| Discover | With equipment (p089) | banner → list | dumbbell/band workouts (the list behind the banner is REA3) | (REA3) |
| Discover | Stretch (p090) | grid 3 × 2 | full-body stretch, shoulder tension release, morning mobility, bedtime stretch, neck and shoulder release, knee-friendly mobility | 6 |
| Discover | Body focus tiles (p090, p091, p092) | tiles → area page | arm & shoulder (9 workouts seen: arms without push-ups, arms in 10, forearm B/I/A, broader shoulders B/I/A), chest, glutes & legs, abs (pages other than arm & shoulder are REA3) | 4 tiles |
| Search | Browse: body focus, type, level, duration (p012–p015) | filters | over every listing; topics §C.3.2; duration buckets ≤ 10, 11–20, 21–30 from `estimated_duration_seconds` | – |
| Topic | Fat burn list (p076) | list | the fat-burn families and the `fat_burn` topic listings | (REA3) |

**Standalone workouts.** The sections name about 38 distinct workouts outside body focus. AZM authors one
workout per theme, under its own name and content, and reuses one workout across sections. Themes:

- **Stretch and mobility (10):** upper-body stretch, lower-back care, morning mobility, 5-minute warm-up,
  full-body stretch, lower-body stretch, neck and shoulder release, bedtime stretch, shoulder tension
  release, knee-friendly mobility.
- **Core (6):** 3-move core finisher, 4-move abs, core burn B/I/A, advanced core HIIT.
- **Arms and shoulders (8):** arms without push-ups, arms in 10, arm circuit, triceps in 7, broader
  shoulders B/I/A, dumbbell core.
- **Lower body (4):** legs without jumping, quad builder, glute builder, glute shaping.
- **Conditioning (6):** Tabata 6, fat burn without jumping, chest blast, plank ladder, "move more", gentle
  daily movement.
- **Posture (1):** posture daily.
- **Equipment (3+):** dumbbell or band, with the rest of the list REA3.

That is **38 new standalone workouts**, plus 6 new body-focus workouts, plus 3 body-focus re-releases.
Listings grow from 26 to about **70**: the 26 existing, 38 new standalone and 6 new body focus.

**The "for you" card** is the full-body challenge family at the level that matches
`profiles.fitness_level`. It is a client rule with no stored recommendation and no plan generation (Q-8).

#### B.5 Custom-builder library: the whole catalog

The owner direction supersedes RFC-0008 Q-3 ("369 is not a goal"): **every published exercise is a library
entry unless the coach excludes it with a written reason.** `kettlebell-swing` stays excluded under
RFC-0008 Q-4 until the coach decides. Expect about 345 entries.

Each entry carries:

- its `library_kind` (type) and its `library_area` (§C.3.1);
- both default targets, reps and time, so the 1.8.0 reps/time mode switch (p140) has a value either way;
- an optional `recommended_rank`.

The authoring rows write these fields in the exercise shard (§D.1). The import writes the library from
the same file, so the library cannot drift from the catalog.

### C. Schema impact

#### C.1 What the current schema and RFC-0001 already cover

| Need | Today (`main`) | RFC-0001 (Proposed) | Gap → this RFC |
|---|---|---|---|
| Difficulty filter | `exercise_releases.difficulty` | – | none |
| Equipment filter | `exercise_equipment` + reference codes | – | none (no new code; Q-10) |
| Area filter (library) | derived in the client from primary muscle (data-access 1.6.0 table) | new muscle codes | ambiguous for whole-body and cardio movements → **stored `library_area`** (§C.3.1) |
| Type filter (warm-up / stretch / training) | `custom_library_entries.library_kind` | – | none, once every exercise is a library entry (§B.5) |
| Search | `ilike` on the localized name and summary (data-access 1.0.3) | `search_aliases` | aliases and Arabic spelling variants → **import-written `search_text`** (§C.3.6) |
| Per-side items | text only + `programs.mjs` `PER_SIDE` | `exercise_releases.per_side`, `workout_items.per_side` | none once RFC-0001 lands |
| Impact / noise / space / joints | none | §A | none once RFC-0001 lands |
| Typed relations | untyped `exercise_alternatives` | §B: regression, progression, no-equipment swap, joint-friendly swap | **`similar`** kind for RX1's "similar" (amendment) |
| Breathing cue, common mistakes | none | common mistakes, aliases (§F) | **`breathing_cue`** (amendment) |
| Muscle codes | 11 | +7 | **`forearms`, `neck`** (amendment) for the forearm area and neck mobility |
| Video, poster, variants | one `primary_image` per release | §E | **media bound to the stable exercise**, not the release (§F, amendment to §E) |
| 7 body-focus areas | `workout_area` with 5 values | – | append **`forearm`, `glute`** (RFC-0007 Q-2) |
| Workout topics (fat burn, HIIT, …) | none | – | **`free_workout_listing_topics`** (§C.3.2) |
| Level selector, programme tabs and order | none (each programme stands alone) | – | **`program_listings`** families (§C.3.3) |
| Home/Discover sections | client-coded (`discover_sections.dart`) | – | **`content_sections`** (§C.3.4) |

**RFC-0001 must be accepted first.** AGENTS.md requires an accepted RFC for schema and RLS changes, and
RFC-0001 is Proposed. Q-1 recommends accepting it **with four amendments**:

1. the relation kind `similar`;
2. `exercise_translations.breathing_cue text` (at most 200 characters, locale parity);
3. the muscle codes `forearms` (عضلات الساعد) and `neck` (الرقبة);
4. §E media variants bound through `exercise_media_slots` (§F) instead of a widened `exercise_media` key.
   `exercise_media` keeps exactly one development placeholder per release.

#### C.2 Two closed area sets

- `public.exercise_area` (**new**): `abs`, `chest`, `back`, `arm`, `shoulder`, `leg`, `glute` and
  `full_body`. These are the library's seven tiles (p078) plus `full_body`, which shows only under "all".
  The enum is append-only.
- `public.workout_area` (existing, RFC-0007): `abs`, `arm`, `chest`, `leg`, `shoulder_back`, **+ `forearm`,
  `glute`**, the seven body-focus tabs.

Two enums, because the sets differ (finding 2) and a shared enum would force the library to show a
`forearm` or `shoulder_back` tile the reference does not have.

#### C.3 Migrations

Every table below is curation keyed by a stable identity (`exercises.id`, `workouts.id`, `programs.id`),
mutable only by the trusted admin through a `security invoker` private import. Each import has
preconditions, a dry run and a `created`/`updated`/`unlisted`/`skipped` report (the S11-D02, S14-D02 and
RFC-0003 §3.1 pattern).

Every exposed table has:

- RLS enabled;
- a `select` policy for `anon` and `authenticated` that mirrors its parent's visibility (listed rows only,
  `unlisted_at is null`);
- no client write grant (S04-D03);
- positive and negative pgTAP.

Rows are never deleted; unlisting sets `unlisted_at`. Every migration is forward-only (§H). Each needs an
accepted RFC before it is implemented, which means RFC-0009, and RFC-0001 where noted.

| # | Migration (proposed name) | Content | Constraints and indexes | RLS / grants | pgTAP | Needs |
|---|---|---|---|---|---|---|
| M1 | `…_rfc0001_content_schema_v2` (several files) | RFC-0001 §A–§D, §F with amendments 1–3 | as RFC-0001 | as RFC-0001 | RFC-0001 test plan | RFC-0001 + RFC-0009 Q-1 |
| M2 | `…_workout_area_forearm_glute` | `alter type public.workout_area add value 'forearm'`, `… 'glute'`, alone in its own migration because a new enum value cannot be used in the transaction that adds it | – | unchanged | T-256 | RFC-0009 |
| M3 | `…_exercise_library_area_targets` | `create type public.exercise_area`; on `custom_library_entries`: `library_area public.exercise_area` (backfilled from the data-access 1.6.0 table, then `not null`), `default_reps smallint`, `default_duration_seconds smallint`, `check (default_reps is not null or default_duration_seconds is not null)`, `check (default_reps between 1 and 100)`, `check (default_duration_seconds between 5 and 600)`, and the existing `default_target_kind` naming one that is non-null; `private.import_custom_library()` replaced | partial index `(library_area, library_kind) where unlisted_at is null` | unchanged policy; column grants extended to `anon`/`authenticated` select | T-257–T-259 | RFC-0009 |
| M4 | `…_free_workout_listing_topics` | `create type public.workout_topic as enum ('fat_burn', 'muscle_building', 'keep_fit', 'hiit', 'warm_up', 'stretch', 'mobility')`; `free_workout_listing_topics (workout_id → free_workout_listings, topic, primary key (workout_id, topic))`; the listing import takes `topics` | index `(topic, workout_id)` | select when the parent listing is listed; no write | T-260–T-261 | RFC-0009 |
| M5 | `…_program_listings` | `program_listings (program_id pk → programs, family_key text check slug and ≤ 80, level fitness_level, focus workout_focus, map_style text check in ('week_grid', 'day_list'), sort_order smallint ≥ 1, unlisted_at, timestamps)`; `unique (family_key, level)`; `unique (sort_order) deferrable initially immediate`; new `private.import_program_listings()`; goal-derived tabs are legacy behavior; CT24 §B.3 defines independent membership | `(family_key)`, `(focus)` | select listed; no write | T-262–T-265 | RFC-0009 |
| M6 | `…_content_sections` | `create type public.section_surface ('home', 'discover', 'search', 'topic')` and `public.section_layout ('banner', 'carousel', 'rows', 'grid', 'tiles', 'tabs', 'card')`; `content_sections (id, key text unique slug, surface, layout, sort_order, parent_section_id → content_sections null for one level of tabs, unlisted_at, timestamps)`, `unique (surface, parent_section_id, sort_order) deferrable`; `content_section_translations (section_id, locale, title ≤ 80, subtitle ≤ 200, primary key (section_id, locale))`; `content_section_items (section_id, sort_order ≥ 1, workout_id → workouts null, program_id → programs null, workout_area null, check exactly one non-null, primary key (section_id, sort_order))`; new `private.import_content_sections()` | `(workout_id)`, `(program_id)` on items | select listed sections and their items; translations of listed sections; no write | T-266–T-270 | RFC-0009 |
| M7 | `…_exercise_media_keys_slots` | `exercises.media_key text`, backfilled `ex-0001`…`ex-0030` from the 1.1.0 ids, then `not null unique check (media_key ~ '^ex-[0-9]{4}$')`, immutable by trigger; `exercise_media_slots (exercise_id → exercises, model_variant, media_role, media_asset_id → media_assets, approved_at timestamptz not null, primary key (exercise_id, model_variant, media_role))`; `media_assets` object-path check widened to `exercises/<media_key>/<variant>/<role>-v<NN>.<ext>` (old pattern still accepted); the `media_assets` select policy and the Storage read policy also admit an asset bound by a slot of a published exercise; new `private.import_media_slots()` | `(media_asset_id)` | select when the exercise has a published release; no write | T-271–T-274 | RFC-0001 §E as amended + RFC-0009 |
| M8 | `…_import_exercise_release_in_fingerprint` | DOC7-F01 fix: `private.workout_release_canonical()` and `workout_payload_canonical()` add the **current published exercise release number** to each item. A re-released exercise therefore re-releases the workouts that use it, and their programmes, under `p_allow_new_release`. | – | – | T-275–T-276 | RFC-0009 |
| M9 | `…_exercise_search_text` | `exercise_translations.search_text text not null default ''`, written by the import (§C.3.6), covered by the release-child guard | none (about 700 rows; `ilike` scans are cheaper than a trigram index at this size) | same as the parent | T-277 | RFC-0001 §F + RFC-0009 |

**Tests that must change, not just grow:**

- T-090 asserts "exactly 30" published exercise releases (`800_content_import.sql:56`). It becomes the
  payload's count, read from the generated seed.
- `2200_custom_workouts.sql:114` asserts 29 listed library entries; it becomes the library payload's count.
- T-236's negative (`"glutes"` refused) still holds, because the new value is `glute`.
- No test may skip or weaken a negative (AGENTS.md).

#### C.3.1 Library area and both default targets (M3)

`library_area` is written by the import from the shard's `area` field (§D.1). The data-access 1.6.0
derivation table stays only as a fallback for entries imported before M3, and M3's backfill makes those
none. Contract data-access 1.7.0 drops the derivation. CW1b, if it starts before CNT3b, implements the
derivation, and CL1a replaces it.

#### C.3.2 Workout topics (M4)

Topics answer "Workout type" in search (p012) and "Popular goals" (p084). Two topics are derived, not
stored:

- "With equipment" means at least one item's exercise has `required` equipment.
- "Quick" means `estimated_duration_seconds ≤ 600`.

#### C.3.3 Programme families and the level selector (M5)

- A family is the programmes that share a `family_key`, one per level. The selector (p141) lists the
  family's levels. Single-level families show no selector.
- **Switching level** (client, RFC-0004's option C4 made real):
  - **Nothing done yet:** if the active enrolment has no completed day, the client calls `leave_program`
    and then `enroll_in_program` with the sibling's published release. Both are existing RPCs, and the
    second carries a fresh `client_enrollment_id`. Because there is one active enrolment per user
    (`ENROLLMENT_ACTIVE_EXISTS`), the calls must run in that order. A retry of the enrol call after a
    lost answer is answered by its existing `client_enrollment_id` replay.
  - **Some days done:** a sheet says the new level starts at day 1 and that the history is kept.
  - **Later:** keeping the position across levels needs a new RPC and an enrolment start offset. That is a
    separate RFC if the owner wants it (Q-9).
- RFC-0004's per-enrolment adjustment (−2…+2) stays as it is, and it resets to 0 with the new enrolment
  (RFC-0004 Q-6).

#### C.3.4 Sections (M6)

- One mechanism serves Home, Discover, the search browse page and topic pages.
- The client renders a section by its `layout`, in `sort_order`.
- An item points at exactly one of: a workout (listed), a programme (listed) or a workout area (a body-focus
  tile).
- A section whose items are all unlisted is hidden.
- Banner images are media (§F) and stay placeholders until ART or a studio provides them; the banner
  shows the section title on the area's placeholder colour.
- The client keeps a built-in fallback order. If the read fails or is empty, it shows today's
  client-coded sections, so an empty table never blanks Discover.

#### C.3.5 Search

- **Exercises.** The search covers the localized name, the summary and the aliases, in one column.
- **Workouts and programmes.** `title.ilike` on their translations. The client merges the three lists.
  This is the same `ilike` and escaping rule as data-access 1.0.3; no full-text engine is needed at this
  scale.

#### C.3.6 `search_text` (M9)

The import writes `search_text` as the lower-cased name, summary and aliases with Arabic normalisation:

- tashkīl and tatweel are removed;
- أ, إ and آ become ا;
- ى becomes ي;
- ة becomes ه.

The client applies the same normalisation to the query (a contract rule in data-access 1.7.0). So "تمارين
البطن", "تمارين البطن" written with diacritics, and "بلانك" all match. No index is needed at about 700
rows; revisit above 5,000.

#### C.4 Contracts

| Contract | From → to | Change |
|---|---|---|
| `data-access.v1.md` | 1.6.0 → **1.7.0** | RFC-0001 embeds (tags, joint loads, relations incl. `similar`, `breathing_cue`, `common_mistakes`); `search_text` and the normalisation rule; `custom_library_entries.library_area` and both defaults; `free_workout_listing_topics`; `program_listings`; `content_sections` (+ translations, items); `exercise_media_slots` and `exercises.media_key`; the two new `workout_area` values. Additive, except that the library area becomes stored. |
| `rpc-workout-runtime.v1.md` | 1.4.0 → **1.5.0** | RFC-0001 §D snapshot version (per side, RPE). |
| `error-codes.v1.md` | unchanged | the new imports reuse `CONTENT_IMPORT_INVALID`. |

### D. Authoring pipeline at scale

#### D.1 Per-exercise JSON template (format v2)

Each authoring row owns **one shard** under `backend/content/exercises/`:

- `abs.v2.json`, `chest.v2.json`, `back.v2.json`, `arm.v2.json`, `shoulder.v2.json`, `leg.v2.json`, and
  `glute-fullbody.v2.json`;
- then `core-1-1.v2.json`, the 30 existing entries converted by CNT4a with their tags and relations
  backfilled.

Shards never touch each other, so seven rows merge without conflicts. The shard header carries:

- `format: 2`;
- `shard`;
- `row`;
- `id_block`;
- `content_version`, for the shard;
- `review.status: "unapproved"`.

One entry:

```json
{
  "slug": "reverse-crunch",
  "media_key": "ex-1012",
  "exercise_id": "60000000-0000-4000-8000-000000001012",
  "release_id": "61000000-0000-4000-8000-000000001012",
  "media_asset_id": "62000000-0000-4000-8000-000000001012",
  "area": "abs",
  "library_kind": "training",
  "difficulty": "intermediate",
  "impact": "none",
  "noise": "quiet",
  "space": "mat",
  "per_side": false,
  "pregnancy_safe": null,
  "joint_loads": ["lower_back"],
  "muscles": [{ "code": "core", "role": "primary" }, { "code": "hip_flexors", "role": "secondary" }],
  "equipment": [{ "code": "mat", "requirement": "optional" }],
  "defaults": { "mode": "reps", "reps": 12, "seconds": 30 },
  "recommended_rank": null,
  "relations": {
    "regression": ["dead-bug"],
    "progression": [],
    "similar": ["bicycle-crunch"],
    "no_equipment_swap": [],
    "joint_friendly_swap": ["dead-bug"]
  },
  "review": { "status": "unapproved", "physio_required": true, "note": "lower-back load: physio checks the range" },
  "translations": {
    "ar": {
      "name": "الطحن العكسي",
      "summary": "تمرين للجذع يرفع الحوض نحو الصدر بتحكّم بدل أرجحة الساقين.",
      "instruction_steps": [
        "الاستلقاء على الظهر والركبتان مثنيتان فوق الوركين والذراعان على الأرض بجانب الجسم.",
        "شدّ البطن ورفع الحوض قليلاً عن الأرض بتقريب الركبتين من الصدر.",
        "إنزال الحوض ببطء حتى يلامس الأرض دون أن تسقط الساقان."
      ],
      "coaching_cues": ["الحركة صغيرة ومن الحوض لا من الساقين", "أسفل الظهر يعود إلى الأرض بهدوء"],
      "breathing_cue": "زفير مع رفع الحوض، وشهيق مع الإنزال.",
      "common_mistakes": ["أرجحة الساقين لرفع الحوض", "دفع الأرض بالكفّين بقوة"],
      "search_aliases": ["ريفيرس كرنش", "كرنش عكسي"]
    },
    "en": {
      "name": "Reverse crunch",
      "summary": "A core exercise that curls the pelvis toward the chest under control instead of swinging the legs.",
      "instruction_steps": [
        "Lie on your back with the knees bent over the hips and the arms on the floor beside you.",
        "Brace the abs and curl the pelvis a little off the floor, bringing the knees toward the chest.",
        "Lower the pelvis slowly to the floor without letting the legs drop."
      ],
      "coaching_cues": ["Keep the movement small and from the pelvis, not the legs", "Let the lower back return softly"],
      "breathing_cue": "Breathe out as the pelvis lifts and in as it lowers.",
      "common_mistakes": ["Swinging the legs to lift the pelvis", "Pushing hard into the floor with the hands"],
      "search_aliases": ["reverse crunches"]
    }
  }
}
```

**Field rules.** These are enforced by the validator (§D.2) and, where marked, by the database:

| Field | Rule |
|---|---|
| `slug` | lower-case kebab, ≤ 80, unique across all shards and the v1 file; a generic movement name; never a reference brand phrase (DB check) |
| `media_key` | `ex-NNNN`, equal to the id suffix, inside the row's `id_block`, never reused or renamed (DB check, M7) |
| ids | `60…`/`61…`/`62…` + the 12-digit suffix `00000000NNNN` with the same `NNNN` as `media_key`; lowercase UUID |
| `area` | `exercise_area` (§C.2) |
| `library_kind` | `training` / `warmup` / `stretch`; a static hold is never `warmup` (CONTENT_PLAN_V2 rule 1) |
| `difficulty`, `impact`, `noise`, `space`, `per_side`, `joint_loads` | RFC-0001 §A enums; `pregnancy_safe` must be `null` (only a physiotherapist sets it) |
| `muscles` | ≥ 1 primary; active codes only, including the RFC-0001 and amendment codes; no duplicates |
| `equipment` | existing codes; `required`/`optional` |
| `defaults` | `mode` ∈ `reps`/`seconds`; the named one non-null; `reps` 1–100; `seconds` 5–600; a `stretch` defaults to `seconds` |
| `relations` | kinds as amended RFC-0001 §B; targets exist in some shard or v1; no self; a `regression` is not harder and a `progression` not easier; a `no_equipment_swap` has no `required` equipment; an `impact = high` entry has a non-high `joint_friendly_swap` or `regression`; progression chains are acyclic |
| `review.status` | `unapproved` in every authoring row; only the import row writes signer names from the owner's signed list (§G) |
| `translations.ar/en` | both present; name ≤ 120; summary ≤ 300; **3–5 steps, 2–4 cues, 1 breathing cue ≤ 200, 2–3 common mistakes, ≤ 5 aliases**; the same counts in both locales; a one-sided entry's last step names the side ("لكل جهة/ساق/ذراع", "per side/leg/arm"); Arabic copy uses neutral verbal-noun phrasing until D-022 decides gendered imperatives (CONTENT_PLAN_V2 §3.4); no Latin letters in Arabic text other than unit symbols |

**Workouts, programmes, listings and sections** keep the v1 formats:

- `program-catalog.v1.json` grows to v2 only for RFC-0001 §D (`per_side`, `target_rpe` on items);
- `free-workouts.v1.json` gains `topics`;
- new files `program-listings.v1.json`, `content-sections.v1.json` and `media-slots.v1.json`.

The programme and section rows (CNT5a–d) each own **one** programme shard under
`backend/content/programs/<row>.v2.json`. The import row merges the shards into the payload, which keeps
the existing single-payload import functions.

#### D.2 Validation tooling (extending `catalog.mjs` and `programs.mjs`)

`node backend/scripts/catalog.mjs check` keeps its v1 checks and adds a v2 pass over
`backend/content/exercises/*.v2.json`:

1. **Structure.** Every rule of §D.1, with the first failing path printed. The checks are pure Node with no
   dependency, as today.
2. **Uniqueness across shards.** Slugs, every id, media keys, and normalized names per locale. Normalized
   means case-folded and stripped of punctuation and tashkīl, so "Push-up" and "Push up" collide.
3. **Id blocks.** Each entry's suffix lies in its shard's `id_block`, so parallel rows cannot collide.
4. **Relation integrity** across shards and v1. A target may be in another row's shard. A row whose target
   does not exist yet uses the `pending_relations` list, reported as a warning and not imported until the
   target exists.
5. **No copied text.** The validator collects every UI string of 25 characters or more from
   `docs/design/reference-ui/` (private, not published). It fails on any authored string that contains one of them,
   or is equal to one after normalisation. Reference descriptions are in the dumps; exercise steps are
   not, so step originality also rests on review (§G).
6. **Count report.** It prints `RESULT: PASS (N exercises: area × level × kind × equipment-free table)`
   and warns, without failing, when a row is outside its §B.1 quota.
7. **Safety rules.** It checks the measurable CONTENT_PLAN_V2 rules: high impact has a swap, per-side
   wording, no static hold as `warmup`, and `pregnancy_safe` null.

`catalog.mjs build` renders the v2 seed only after M1–M9 exist (CNT3b). Until then, authoring rows run
`check` only and commit no generated SQL.

`programs.mjs check` adds the following:

- the shard merge;
- `topics`;
- programme families (one release per `(family_key, level)`; `level` equals the programme's `difficulty`);
- sections (every item resolves; a `tabs` child has a parent);
- the CONTENT_PLAN_V2 §2 measurable checks: warm-up ≥ 180 s, cool-down ≥ 180 s, cool-down items are
  `stretch`, push:pull ± 20 % per week, W4 volume ≤ 70 % of W3 (or a recorded `cycle_reason`, for CNT1's
  peak week), and per-side items stated.

#### D.3 Content-version bumps

| File | From → to | When |
|---|---|---|
| exercise catalog (v1 file + v2 shards) | 1.1.0 → **2.0.0** | format change (CNT4a sets it in the shard header; CNT6 records it in the import manifest) |
| `program-catalog` | 1.3.0 → **2.0.0** | per-side/RPE items; new workouts and programmes (CNT5a–c) |
| `free-workouts` | 1.1.0 → **1.2.0** | topics, new listings, new areas (CNT5d) |
| `custom-library` | 1.0.0 → **2.0.0** | written from the shards (area, both defaults); the v1 file is then generated, not authored |
| `program-listings`, `content-sections`, `media-slots` | new **1.0.0** | CNT5d (listings and sections); `media-slots` by the first media import (ART2/SF4i) |

Each bump is stated in the row's handoff with its reason (content README rule).

#### D.4 Import through the existing release path

CNT6 runs the import on the development project with the existing tools, in order:

1. Exercises with `AZM_IMPORT_ALLOW_NEW_RELEASE=1`. The 30 existing entries become release 2, now
   tagged, and the 320 new ones are created.
2. Programmes and workouts with the same flag. M8 re-releases the workouts that use a re-released
   exercise, and through them their programmes. Enrolled users keep their pinned release (S14-D06).
3. Listings with their topics.
4. The custom library.
5. Programme listings.
6. Sections.

Every step runs `import --dry-run` first, then `import --apply`, then a replay that must report every item
`skipped`. The report counts go into the handoff. Development only: staging and production refuse
`unapproved` content (§G).

### E. Review and safety gate

- **Everything stays `unapproved`** until the certified coach, and the physiotherapist where CONTENT_PLAN_V2
  says so, sign. The physiotherapist signs every joint-load entry, every back and neck entry, the pelvic-floor
  programme, the low-impact and posture programmes, and any `pregnancy_safe` value. Their names and dates go
  into the provenance (RFC-0001 §F) only through the import row, from a signed list the owner keeps outside
  Git (MEDIA_SPEC §8.3 pattern).
- **Staged review.** Each authoring row's merged shard is a review batch, so the coach reviews about 50
  entries at a time while later rows are still being written. Corrections go back as a fix row on the same
  shard. A row's merge is not blocked on its review, but CNT6's staging/production path is.
- **Development** (the owner's trial phone and the cloud sessions) imports everything. The app shows the
  content normally. It also shows the existing RFC-0008 "not coach-reviewed" sheet and preview line for
  custom workouts, and adds no new banner. The debug and development builds already identify themselves.
- **Beta and staging** import only signed releases. The import refuses to publish outside development
  without `coach_reviewed_by` (RFC-0001 §F). If nothing new is signed, beta users see the content that was
  last signed, and none of the 320.
- **A conflict to record.** The current 1.x content is also AI-drafted and unsigned (CNT1, CW1a). CONTENT_PLAN_V2
  already says it must not reach beta users. Q-11 recommends holding external beta until a launch subset is
  signed, and keeping the owner's own trial on development.
- **Copy safety.**
  - No medical promise.
  - A pain rule is shown by the player for every exercise ("ألم حاد؟ توقّف واختر البديل"), not repeated
    in each entry.
  - Programme copy for back, knee, posture and pelvic floor says to see a clinician when pain persists.
  - The fasting note follows CONTENT_PLAN_V2 §4.9.
  - Gendered names never imply that content is unsafe for the other sex.

### F. Media placeholders at scale

- **Stable key.** Every exercise has a `media_key` of the form `ex-NNNN`, allocated once in its shard and
  never reused or renamed. M7 enforces this with a check and an immutability trigger. Slugs remain the
  human name, and media files are named by both. MEDIA_SPEC §8.1 becomes
  `<media_key>__<slug>__<variant>__<media_role>__vNN.<ext>`, and the studio reads both from the shot list.
- **Binding outside the release.** `exercise_media_slots(exercise_id, model_variant, media_role,
  media_asset_id, approved_at)` binds an approved asset to the **stable exercise**, never to a release.
  - Attaching or replacing a video therefore creates no exercise, workout or programme release and no
    content migration: `media-slots.v1.json` is imported with `private.import_media_slots()`.
  - A slot requires the asset to carry `azm_proprietary`, a `rights_reference` (S11-D06) and the
    coach/physio approval date.
- **Storage path.** `exercises/<media_key>/<variant>/<media_role>-v<NN>.<ext>`, with no `release_number`.
  This replaces RFC-0001 §E's path, so a re-release never moves media.
- **Placeholders until then.**
  - Each release keeps exactly one `development_placeholder` `primary_image`, which satisfies the existing
    publish precondition and so needs no relaxation.
  - `placeholder_key` becomes `placeholder_<area>_<library_kind>`, for example `placeholder_abs_stretch`.
    That gives 8 areas × 3 kinds = **24 bundled generic figures**, not 350.
  - The client maps any unknown key to one neutral figure.
  - The 30 existing per-slug keys keep resolving until their release 2.
- **Client resolution order.** An approved slot for the viewer's variant, then the `neutral` slot, then the
  release's placeholder. RFC-0001 §E keeps the variant preference on the device.
- **ADR-0003 reading** (Q-12). Media show a movement; they do not define the prescription or the history,
  because the snapshot records the release, not the pixels. Binding them outside the release follows
  ADR-0003's own exception for things that are not training content, as with commercial access and
  listings. The coach still approves every file before it is bound.

### G. Alternatives

- **Author all 369 reference rows, left and right separately.** Rejected: it contradicts `per_side` and
  rule 9, doubles the review and media cost of every one-sided stretch, and makes the player unable to say
  "switch sides".
- **Stay at CONTENT_PLAN_V2's 80.** Rejected by the owner (D-054). The 80 remain the first rows' core:
  every §3.2 slug is in some shard.
- **Area and type as release columns.** Rejected: a placement change would re-release the exercise and,
  through M8, its workouts and programmes. Curation is mutable by design (RFC-0003 §3.1).
- **Client-coded sections only.** Rejected: about 70 workouts in more than 20 editorial slots would need a
  client release for every edit. The client keeps a fallback (§C.3.4).
- **Levels inside one programme release** (days per level). Rejected: it breaks `program_days` uniqueness,
  enrolment pinning and the RFC-0004 snapshot.
- **Media on `exercise_media` per release, as in RFC-0001 §E.** Rejected at this scale: every new video
  would re-release the exercise and, through M8, cascade into workouts and programmes, which is the
  "content migration" the owner wants to avoid.
- **Full-text search (`tsvector`).** Deferred: there is no Arabic stemmer in stock Postgres, and `ilike`
  over a normalized column is enough below 5,000 rows.
- **One authoring session.** Rejected: 320 entries far exceed AGENTS.md's session budget. Seven area rows
  run in parallel with disjoint files.

## Data, contracts and compatibility

- Additive except two changes:
  - the stored `library_area` replaces the client derivation (data-access 1.7.0, pre-launch exception as
    in 1.1.0 and 1.6.0, because no client is released before S21);
  - M8 changes when workouts re-release. That is a correctness fix: published releases are still never
    edited.
- `exercise_alternatives` stays, written by the import as the union of relations, including `similar`.
  `start_workout`'s substitution rule therefore accepts RX1's "similar" suggestions, and the 1.0.x embed
  keeps working (RFC-0001 §B).
- Snapshots: RFC-0001 §D's version applies. Media slots never enter a snapshot.
- Seeds: `010_exercise_catalog.sql` (v2), `020`, `030` and `040` are regenerated. `050_program_listings.sql`
  and `060_content_sections.sql` are new. `supabase db reset --linked --include-seed` stays the development
  rebuild (ADR-0006).
- The v1 exercise file stays the 30-entry source until CNT6, and is then generated from the shards for
  compatibility, or retired by CNT6 with a README note (Q-13).

## Security, privacy and abuse

- No user data is added. Every new table is public catalog or curation. RLS gives read access to listed or
  published rows only, and no client role can write (S04-D03). Writes go through `security invoker` private
  imports run by the trusted admin (ADR-0002, S04-D02).
- `media_assets` and Storage: the read policy is widened only to assets bound by a slot of an exercise with
  a published release. A pgTAP negative proves that an unbound or draft-bound asset stays unreadable.
- `pregnancy_safe` stays `null`. Joint loads describe exercises, not people (RFC-0001).
- Content safety is the §E gate. The validator's "no copied text" check reduces the risk of copying the
  reference; it does not replace review (D-003).
- No secret, token or user data is used or produced by any row. The import reads `SUPABASE_DB_URL` from the
  environment only (content README).

## Rollout, migration and rollback/forward fix

### H. Order, rollback and forward fix

1. **Accept.** The owner or coordinator decides RFC-0001 with Q-1, and this RFC.
2. **CNT4a** (cloud) builds the v2 validator and the abs shard, and converts the 30 existing entries.
   **CNT3a** (local) runs in parallel and implements M1 (RFC-0001 as amended).
3. **CNT4b–g** (cloud, parallel) author the other six shards once CNT4a has merged. **CNT3b** (local)
   implements M2–M9 and the v2 renderer/import once CNT3a has merged.
4. **CNT5a–d** (cloud) write programmes, workouts, listings, sections and the library curation once the
   CNT4 rows they cite have merged.
5. **CNT6** (local) runs the development import (§D.4), once CNT3b and CNT5a–d have merged.
6. **CL1a/CL1b** (cloud) build the client against contract 1.7.0. They may start on mock fixtures after
   CNT3b's contract merges, and are proven on development after CNT6.

**Rollback** is forward-fix only:

- No applied migration is edited.
- An enum value is never removed (append-only).
- A broken import function gets a corrective migration that restores the previous body.
- Wrong content is corrected by a new release (ADR-0003), and M8 carries it into the workouts.
- Wrong placement is corrected by re-importing the curation file; unlisting sets `unlisted_at` and hides
  the row without a release.
- A bad media file is rebound or unbound by re-importing `media-slots.v1.json`. The asset row stays for
  audit.
- A client that misreads a new table falls back to its built-in sections and derived areas, because both
  stay in code until CL1b removes the derivation.
- The development project is rebuilt from Git with `supabase db reset --linked --include-seed`.

## Test and observability plan

- **pgTAP T-256–T-277** (§C.3): positive and negative for every table and import:
  - RLS reads of listed versus unlisted rows;
  - `anon`/`authenticated` write refusals;
  - the import preconditions (unknown enum, dangling id, duplicate position, `exercise_area` mismatch,
    a slot without rights or approval);
  - dry run writes nothing;
  - replay is `skipped`;
  - M8 re-releases a workout when its exercise is re-released and skips it otherwise;
  - the `media_key` immutability trigger;
  - a Storage negative for an unbound asset.

  T-090 and the custom library count change as §C.3 says.
- **Validator self-tests.** `catalog.mjs check` and `programs.mjs check` run on the committed shards, and
  each new rule has one deliberately broken fixture under `backend/scripts/fixtures/` that must fail.
- **Advisors.** The Supabase security and performance advisors stay clean, or each new entry is explained
  (CW1a pattern).
- **Client.** Widget and golden tests cover:
  - the 7-area library filter with type and equipment;
  - search with Arabic normalisation;
  - the level selector in four states (single level, switch with nothing done, switch with progress, offline);
  - the 7 body-focus tabs;
  - sections with their fallback;
  - placeholder resolution, in Arabic RTL and English LTR, with loading, empty, error and success states.

  The integration test waits for the device round.
- **Observability.** Each import report is recorded in the CNT6 handoff, and the validator's count table is
  recorded in every authoring handoff.

## Open questions and decision

### I. Bounded rows (proposed SESSIONS rows)

Every row commits implementation plus directly related docs, then the handoff. Every cloud row pushes only
its `codex/*` branch. ARB keys go in one row-prefixed block at the end of each file.

| Row | Lane / where | Allowed paths | Inputs | Acceptance checks |
|---|---|---|---|---|
| **CNT4a** tooling + abs | content, cloud | `backend/content/exercises/{abs,core-1-1}.v2.json`, `backend/scripts/catalog.mjs` (v2 `check` only), `backend/scripts/fixtures/**`, `backend/content/README.md`, handoff/STATUS | this RFC accepted; CONTENT_PLAN_V2 §3; RFC-0001 as amended; the 1.1.0 catalog | the validator implements §D.2 rules 1–7 with a failing fixture per rule; `abs.v2.json` has 50 new entries, id block 1001–1999, in quota; `core-1-1.v2.json` carries the 30 existing entries in v2 with tags, relations, both defaults and `media_key` `ex-0001…0030`, ids unchanged; `catalog.mjs check` PASS with the count table; v1 checks still PASS; no generated SQL changed |
| **CNT4b** chest | content, cloud | `backend/content/exercises/chest.v2.json`, handoff/STATUS | CNT4a merged | 44 new entries, block 2001–2999; check PASS; quota |
| **CNT4c** back | content, cloud | `…/back.v2.json` | CNT4a merged | 44, block 3001–3999 |
| **CNT4d** arm, forearm, wrist | content, cloud | `…/arm.v2.json` | CNT4a merged | 46, block 4001–4999; ≥ 12 equipment-free arm entries (the RFC-0008 gap) |
| **CNT4e** shoulder, neck | content, cloud | `…/shoulder.v2.json` | CNT4a merged | 46, block 5001–5999; ≥ 15 equipment-free |
| **CNT4f** legs | content, cloud | `…/leg.v2.json` | CNT4a merged | 46, block 6001–6999 |
| **CNT4g** glutes, hips, whole body, cardio | content, cloud | `…/glute-fullbody.v2.json` | CNT4a merged | 44, block 7001–7999; every high-impact entry has its swap |
| **CNT3a** RFC-0001 schema | backend, local | `backend/supabase/migrations/**` (new files), `backend/supabase/tests/database/**`, `backend/supabase/seed.sql` (reference rows), contracts (data-access, rpc-workout-runtime), DATA_MODEL | RFC-0001 + Q-1 accepted | M1 applied on development; pgTAP green, including the RFC-0001 plan; advisors clean; contracts bumped |
| **CNT3b** RFC-0009 schema + v2 import | backend, local | the same paths, plus `backend/scripts/{catalog,programs}.mjs` (renderers), `backend/supabase/seed/**` | CNT3a merged | M2–M9 applied; T-256–T-277 green; T-090 and the library count derived; renderers produce v2 seeds from the shards; the 1.1.0 → 2.0.0 dry run on development reports the expected creates and re-releases; contracts data-access 1.7.0 |
| **CNT5a** programme families 1, 3, 4, 8 | content, cloud | `backend/content/programs/cnt5a.v2.json`, handoff/STATUS | CNT4a–g merged | releases and workouts per §B.3; `programs.mjs check` PASS, including the §2 rules |
| **CNT5b** families 2, 6, 7 | content, cloud | `…/programs/cnt5b.v2.json` | CNT4a–g merged | as CNT5a |
| **CNT5c** families 5, 9, 10, 11, 12 | content, cloud | `…/programs/cnt5c.v2.json` | CNT4a–g merged | as CNT5a; family 5 drafted for the physiotherapist and flagged `physio_required` |
| **CNT5d** standalone, body focus, listings, sections, library curation | content, cloud | `…/programs/cnt5d.v2.json`, `backend/content/{free-workouts.v1,program-listings.v1,content-sections.v1}.json` | CNT4a–g merged | 38 standalone + 6 body-focus workouts + 3 re-releases; about 70 listings with topics; 18 families listed; every §B.4 section; check PASS |
| **CNT6** development import | content/backend, local | `backend/supabase/seed/**` (regenerated), content manifests, handoff/STATUS | CNT3b and CNT5a–d merged | §D.4 dry run, apply and replay with counts; pgTAP green; PostgREST reads of every new resource with a synthetic user |
| **CL1a** library, search, placeholders | frontend, cloud | `frontend/lib/features/{catalog,custom_workouts}/**`, `frontend/lib/core/{backend,models,mocks}/**`, `frontend/assets/placeholders/**`, ARB block `cl1a*`, tests | contract 1.7.0 merged | 7-area/type/level/equipment filters; normalized search; 24 generic placeholders; slot resolution; RTL/LTR goldens listed for Windows; non-golden tests pass |
| **CL1b** programmes, sections, body focus | frontend, cloud | `frontend/lib/features/{programs,home,discover}/**`, models/mocks, ARB block `cl1b*`, tests | CL1a merged | level selector (4 states); programme tabs; server sections with fallback; 7 body-focus tabs; as CL1a |

### J. Open questions (recommended answers; the coordinator accepts under the owner's delegation)

| # | Question | Who | Recommended answer |
|---|---|---|---|
| Q-1 | Accept RFC-0001, and with which amendments? | coordinator | **Accept, with the four amendments of §C.1** (`similar`, `breathing_cue`, `forearms`/`neck`, media slots instead of a widened `exercise_media` key). RFC-0001 Q-1..Q-4 keep their own recommendations: female modest wear first, a nullable boolean, RPE, `back` kept as the parent. |
| Q-2 | What does "369" mean as a target? | owner | **Reference movements, with left/right pairs folded into `per_side`**. Planning target 350; REA3 fixes the final number (§B.1). |
| Q-3 | Should area be stored for exercises? | coordinator | **Yes**: `custom_library_entries.library_area` (M3), a coach-chosen placement. The muscle-derived table becomes a fallback only. |
| Q-4 | What do "30-day" titles say? | owner | **"٣٠ يوم تدريب" / "30 training days"**, 5 weeks × 6 sessions (CONTENT_PLAN_V2 §4). There is no partial-week schema. |
| Q-5 | How is the height-increase programme handled? | owner | **Replaced** by `posture-28` with honest copy. Exercise does not increase adult height. |
| Q-6 | Is the pelvic-floor (Kegel) programme included? | owner + physio | **Yes, as a general pelvic-floor programme** with no sexual-performance claim. The physiotherapist authors or signs it before any non-development import, and it is hidden from beta until signed. |
| Q-7 | Gendered programme names? | owner | **Keep "للرجال"/"للنساء"** as names, with content suitable for anyone and no copy saying the other sex should not use it. |
| Q-8 | What is the "for you" card? | coordinator | **The full-body family at the onboarding `fitness_level`**, decided by the client with no stored recommendation. |
| Q-9 | Does switching level keep progress? | owner | **No for now.** With nothing done, it switches freely; with progress, it restarts at day 1 with history kept (§C.3.3). Position-preserving switching is a later RFC if wanted. |
| Q-10 | New equipment codes (e.g. `chair`, `towel`)? | coordinator | **None.** Household fixtures stay named in the steps (CONTENT_PLAN_V2 §3). |
| Q-11 | What does beta show before sign-off? | owner | **Only signed releases.** Hold external beta until a launch subset (at least CONTENT_PLAN_V2's 80 and its programmes) is signed; the owner's trial stays on development. |
| Q-12 | Is binding media outside the release consistent with ADR-0003? | coordinator | **Yes** (§F): media are presentation, approved per file, and never part of a snapshot. Record it as an ADR-0003 clarification in DATA_MODEL when CNT3b lands. |
| Q-13 | What happens to the v1 exercise file? | coordinator | **CNT6 retires it**: the shards become the only source and the README says so. The generated seed is unchanged in role. |
| Q-14 | Should DOC7-F01 (workouts pinned to retired exercise releases) be fixed before any re-release? | coordinator | **Yes, in CNT3b (M8), before CNT6.** No exercise may be re-released on development before then. |
| Q-15 | What review capacity and order? | owner | **Per row, in the CNT4 order**, coach first and then the physiotherapist for flagged entries. The launch subset (CONTENT_PLAN_V2 §3 slugs) is reviewed first. |
| Q-16 | What if REA3 contradicts a count? | coordinator | **Edit §B and the row briefs; no re-acceptance needed** unless a new schema need appears. |

### Decision

Pending. Implementation of M1 must not start until RFC-0001 and Q-1 are accepted, and M2–M9 must not start
until this RFC is accepted (AGENTS.md: schema and RLS changes need an accepted RFC). The authoring rows
CNT4a–g touch no schema and may start once this RFC is accepted, because their template depends on its §D.1.
