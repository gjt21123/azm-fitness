# RFC-0011: Media and map content

- Status: **Accepted** 2026-11-05 by the coordinator under the owner's delegation (D-061), recommended answers; Q-2 waits for ART3's benchmark; coach answers stay provisional
- Author/owner: DOC10 (docs lane, cloud session, D-040), for the coordinator and the owner
- Reviewers: coordinator (delegated acceptance), backend lead (§C.3, §F), frontend lead (§C.4–§C.6, §E.4, §F.5), content lead and coach (§D, §E, §G), owner (§D.6 budget, Q-1..Q-4)
- Deadline: before DR6, DR7, DR11 and DR12 start (D-060)
- Affected sessions/modules: DR2 (media slot), DR6 (day-list map), DR7 (Restart plan), DR11 (media lane), DR12 (content shape), ART3, VID1; `backend/supabase` (two migrations), `backend/content/**`, `backend/scripts/programs.mjs`, `contracts/backend/*`, `frontend/lib/features/{programs,catalog,workouts,onboarding}/**`

Start commit `e8ee547` (`main`). Sources: D-003, D-006, D-046, D-051, D-053, D-056–D-060
([OPEN_DECISIONS](../../product/OPEN_DECISIONS.md)); [MEDIA_SPEC](../../product/MEDIA_SPEC.md);
[ART2 README](../../design/art-pilot-3d/README.md), [LICENSES](../../design/art-pilot-3d/LICENSES.md) and
[handoff](../../handoffs/ART2-3d-pilot.md); the [ART1 handoff](../../handoffs/ART1-illustration-pilot.md);
[RFC-0001](RFC-0001-content-schema-v2.md) §E and Q-1; [RFC-0009](RFC-0009-content-parity-at-scale.md) §C.3 and §F;
[RFC-0010](RFC-0010-progress-rules-parity.md) §E and §F;
PARITY-AUDIT-2 (private, not published) (X1, X4, p040–p071, DR6, DR7, DR11, DR12).
Facts about the schema were read from the migrations on `main`
(`20261029200006_exercise_media_keys_slots.sql`, `20261029220005_sequential_unlock_streak_m3.sql`,
`20261029220006_reset_progress.sql`, `20260902190009_rpcs.sql`, `20261022210001_data_subject_rights.sql`); counts
were computed from `backend/content/**` at `e8ee547`.

## Problem and non-goals

### A. Problem

D-060 accepted the owner's answers to PAR2's Q1–Q9 and chose **3D media in ART2's style**. Three of those answers
need a written design before any row can start:

1. **Q1, the media lane (PAR2 row DR11).** PAR2 measured that placeholder media explain about half to two-thirds
   of the visual distance on content screens (X1, X4). The schema for exercise media exists (RFC-0009 M7), but
   nothing says how media for 346 exercises, the heroes, the banners, onboarding and the body map are produced,
   delivered, cached, approved and licensed, or what it costs.
2. **Q5, numbered seven-day maps (DR12, DR6).** The reference numbers every day of a programme map; AZM draws a
   bed icon in each gap. Of the 38 listed programme releases, 26 have gaps, from 2 to 14 per programme.
3. **Q6, a per-plan Restart plan (DR7).** The reference's ⋮ menu restarts *this* plan (p042). AZM only has
   `reset_progress`, which deletes all training history for every plan.

DR12 also asks for abs-beginner's depth and a few content retitles; they ride the same release path as Q5 (§G).

### Non-goals

- No implementation here: no migration, contract, content file, code or media. This RFC proposes rows (§I).
- No offline-download feature. D-006 closed it; caching of what the user has already seen is not a download (§C.5).
- No coach video (VID1) or recorded voice: both need people on camera or microphone (MEDIA_SPEC §1 path ج, §7).
  The info sheet's Tutorial tab stays VID1's.
- No change to the streak rule M3, the sequential unlock rule or `reset_progress` (RFC-0010).
- No third model variant (uncovered female head). RFC-0001 Q-1's recommendation stands: `male` and `female`,
  female in modest wear with a sports hijab (MEDIA_SPEC §4).
- No AI-generated motion or faces (D-003). Media are keyframe animation authored as numbers (ART2 §1).
- ART3 is not written here. At `e8ee547` there is no ART3 handoff on `main` or on a branch, so every estimate
  below uses ART2's measurements and is re-baselined when ART3 reports (§D.6).

## User and system impact

- **Users** see AZM-owned 3D people where black squares are today: exercise loops in the preview, player, rest card
  and info sheet; heroes on programme maps and workout previews; figures on challenge cards; banners; onboarding
  people; a body map in filters and the Muscles tab. Until a file is approved, DR2's light media slot shows.
- **Programme maps** number every day. Day lists show numbered rest rows («يوم ٤ · يوم راحة»); grids show seven
  numbered cells a week. New releases fill grid gaps with short light days where the coach agrees (§E).
- **Restart plan** starts the current plan again from day 1 without deleting history or the streak (§F).
- **Server:** one migration for non-exercise media slots (§C.3), one for Restart plan (§F). No change to
  `start_workout`. Storage grows by about 120 MB of media (§C.2).
- **Content:** new programme releases for 26 releases with gaps and for abs-beginner; enrolled users stay on their
  pinned release (§E.5).
- **People:** a coach must sign every pose and clip; a physiotherapist signs the flagged ones; the owner approves
  the look once and each batch (MEDIA_SPEC §9). This, not rendering, is the critical path (§D.6).

## Proposed design

### B. What is needed (inventory)

Counts from `backend/content/**` at `e8ee547`.

| Asset | Count | Variants | Form | Where it lives | Notes |
|---|---|---|---|---|---|
| Exercise loop (`primary_video`) | 346 exercises (248 training, 58 stretch, 40 warm-up; 84 holds) | `male`, `female` | MP4 H.264 720×720, 4–8 s (MEDIA_SPEC §2.1) | Storage, `exercise_media_slots` | 692 loops. Holds and stretches loop a breathing motion; `per_side` shows the right side (MEDIA_SPEC §2.1). |
| Exercise poster (`poster`) | 346 | both | WebP 512×512 = frame 0 | Storage, slot | 692. Required with a loop (`MEDIA_POSTER_MISSING`). |
| Exercise thumbnail (`thumbnail`) | 346 | both | WebP 256×256, cropped frame 0 | Storage, slot | 692. Rows, search, custom builder. |
| Programme hero | 19 families | one picture per family; level siblings share it | WebP 1080×560, figure in the end-side 60 % | Storage, `content_media_slots` (§C.3) | p040: a person filling the end side of the hero. |
| Challenge-card figure | 19 families (12 shown on Home) | per family | WebP with alpha 600×720, breaks out of the card top | Storage, `content_media_slots` | X9, p057. |
| Workout hero / row image | 70 listed workouts | one each | hero WebP 1080×560; row thumbnail 320×280 | Storage, `content_media_slots` | Preview hero (X4), Home/Discover rows. The 21 body-focus workouts may share one picture per area (7). |
| Section banner | 2 (`discover-featured`, `discover-with-equipment`) + Home Recommended card | one each | WebP 1080×540 | Storage, `content_media_slots` | RFC-0009 §C.3.4. |
| Area tile / stretch tile | 8 areas | one each | WebP 400×400 | bundled | Discover body-focus tiles, search wells (PI2b-F04). |
| Onboarding people | about 16 (goal 4, focus areas 7, level 3, welcome 2) | per option; gendered where the answer is | WebP ≤ 600 px | bundled | Shown before sign-in and offline. |
| Body-fat pictures (RFC-0010 §G.4) | 12 (6 per gender) | `male`, `female` | WebP 300×400 | bundled | Torso renders in clothing, never nude; coach and physio sign. |
| Body map | 2 SVG (front, back) | neutral body | SVG ≤ 30 KB each, `id` = muscle code (MEDIA_SPEC §6) | bundled | Muscles tab and the area filters. |
| Generic placeholders | 24 (RFC-0009 §F) | – | as CL1a | bundled | Stay as the last fallback. |

Totals: **2,076 exercise files** (692 × 3) and about **130 stills** for the server, plus about 50 bundled pictures and
2 SVGs. Every still and every loop uses the same character, light, camera language and background, rendered by
the same pipeline (§D.1); stills are single frames, so they are cheap next to loops.

### C. Delivery

#### C.1 Exercise media: RFC-0009 §F, unchanged

M7 is applied on `main` and needs no change:

- **Stable key.** `exercises.media_key` (`ex-NNNN`), immutable (`MEDIA_KEY_IMMUTABLE`); derived from the stable id.
- **Binding outside the release.** `exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id,
  approved_at)`; a slot binds only an `azm_proprietary` asset with a `rights_reference`, at
  `exercises/<media_key>/<variant>/<media_role>-vNN.<ext>` (`MEDIA_SLOT_INVALID`); a variant with a video has a
  poster (`MEDIA_POSTER_MISSING`, deferred).
- **Import.** `private.import_media_slots(manifest, payload, dry_run)` from a new
  `backend/content/media-slots.v1.json`: created / updated / skipped / unbound, so attaching or replacing a clip
  creates no exercise, workout or programme release.
- **Read.** `authenticated` (guests included) reads a slot of an exercise with a published release; the
  `media_assets` and `storage.objects` policies admit the bound asset; `anon` reads nothing (P-001).
- **Naming.** Production files are named `<media_key>__<slug>__<variant>__<media_role>__vNN.<ext>` (RFC-0009 §F);
  upload renames them to the Storage path.

#### C.2 Sizes and Storage budget

ART2 measured 80–131 KB per 4 s loop at CRF 20 on the flat `#FAFAFA` background, far under MEDIA_SPEC's 1 MB cap,
and posters of 2.8–3.7 KB.

| Item | Per file (planning) | Files | Total |
|---|---|---|---|
| Loop, 4–6 s | 150 KB (holds up to 200 KB) | 692 | ≈ 110 MB |
| Poster 512 WebP | 5 KB | 692 | ≈ 3.5 MB |
| Thumbnail 256 WebP | 3 KB | 692 | ≈ 2 MB |
| Stills (heroes, figures, rows, banners) | 60–120 KB | ≈ 130 | ≈ 12 MB |
| Bundled (onboarding, body-fat, tiles, map) | – | ≈ 55 | ≤ 2.5 MB added to the app |

- The encoder keeps CRF 20 and only raises it when a loop exceeds 800 KB (MEDIA_SPEC target).
- A 20-exercise workout costs a first-time viewer about 3 MB; later views come from the cache.
- **No 1080 px master render** for code-authored media (Q-6): the master is the source (scripts, `.blend`,
  joint tables) plus a deterministic re-render, which ART2 showed pixel-identical. MEDIA_SPEC §2's master row
  exists for studio deliveries.

#### C.3 Non-exercise media: `content_media_slots` (new migration MED-M1)

Heroes, card figures, row images and banners belong to workouts, programmes and sections. They are presentation,
not training content, so they bind outside releases exactly as RFC-0009 §F and Q-12 decided for exercises.

```sql
create type public.content_media_role as enum ('hero', 'card_figure', 'row_image', 'banner');

create table public.content_media_slots (
  id uuid primary key default gen_random_uuid(),
  workout_id uuid references public.workouts (id) on delete restrict,
  program_id uuid references public.programs (id) on delete restrict,
  section_id uuid references public.content_sections (id) on delete restrict,
  media_role public.content_media_role not null,
  model_variant public.media_model_variant not null default 'neutral',
  media_asset_id uuid not null references public.media_assets (id) on delete restrict,
  approved_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (num_nonnulls(workout_id, program_id, section_id) = 1)
);
create unique index content_media_slots_workout_uidx on public.content_media_slots (workout_id, media_role, model_variant) where workout_id is not null;
create unique index content_media_slots_program_uidx on public.content_media_slots (program_id, media_role, model_variant) where program_id is not null;
create unique index content_media_slots_section_uidx on public.content_media_slots (section_id, media_role, model_variant) where section_id is not null;
create index content_media_slots_asset_idx on public.content_media_slots (media_asset_id);
```

- **Why typed foreign keys, not one polymorphic key:** the same shape as `content_section_items` (one non-null
  subject, real foreign keys), and AGENTS.md keeps relationships out of JSONB and free text.
- **Check trigger** (as `private.exercise_media_slot_check`): the asset is `azm_proprietary` with a
  `rights_reference`, an image, at `content/<workout|program|section>/<stable slug or key>/<variant>/<role>-vNN.webp`.
  `media_assets_object_path_convention_ck` is widened once more, keeping the two existing patterns.
- **Variants:** `neutral` for pictures without a gendered person; `male` and `female` when the picture shows one and
  both are made. The client resolves the viewer's variant, then `neutral`, then DR2's slot.
- **RLS:** select for `authenticated` when the subject is visible — a workout with a listed
  `free_workout_listings` row or used by a published programme release, a programme with a listed
  `program_listings` row, a listed section. `anon` nothing; no client write (S04-D03). `media_assets` and
  `storage.objects` gain the matching "bound by a visible content slot" select policy.
- **Import:** `private.import_content_media_slots(manifest, payload, dry_run)`, `security invoker`, from a
  `content` block in the same `media-slots.v1.json`; created / updated / skipped / unbound; unbound asset rows stay
  for audit.
- **Family heroes:** a programme family's levels are separate `programs`; the import binds one asset to each of
  them (an asset may be bound by several slots).
- **Contracts:** data-access **1.12.0** (the table, its read, the path rule); additive.

#### C.4 Bundled media

Onboarding people, body-fat pictures, area tiles, the body map and the 24 generic placeholders ship in
`frontend/assets/` because they appear before sign-in, before the first network answer, and offline. They change
only with an app release; each carries a rights reference in the manifest like a server file. Budget: ≤ 2.5 MB
added to the APK.

#### C.5 Client delivery and caching (DR2 and the media rows)

- **One resolver** for every slot: approved slot for the viewer's variant → `neutral` slot → release placeholder
  or bundled asset → DR2's `AzmMediaSlot`. A missing or failing file never blocks a screen or the player.
- **Download:** Storage objects are read with the user's JWT, as the existing policies require. Paths carry
  `-vNN`, so a file never changes in place: upload sets `Cache-Control: max-age=31536000, immutable`, and the
  client caches by object path with no revalidation.
- **Cache:** an on-disk LRU of 150 MB for loops and 30 MB for images, separate from the history caches that
  `reset_progress` clears (media are not user data, so a reset or a data deletion does not purge them; a sign-out
  of a guest does).
- **Prefetch:** when a workout starts, the client fetches that workout's loops in item order for the viewer's
  variant, next item first. Posters and thumbnails load with the list that shows them. This is the cache the
  player needs anyway, not a download feature (D-006).
- **Offline:** a cached loop plays; otherwise the cached poster; otherwise the placeholder. No error state for
  media alone.
- **Playback:** only the player, the preview hero and the info sheet's Video tab autoplay a loop, one decoder at a
  time; lists show posters or thumbnails. With the system's reduce-motion setting, the poster replaces the loop.
- **Variant preference:** stored on the device only (RFC-0001 §E). Default: the onboarding gender answer when
  given (device-only already, RFC-0007), else `female` (Q-5). Settings → Workout settings offers the choice.
- **Direction:** media are never mirrored in RTL (MEDIA_SPEC §3.1); layout mirrors, pixels do not.

#### C.6 Body map

- Two SVGs, front and back, of a neutral body traced from AZM's own character (an orthographic render of the
  ART pipeline's base body, never the reference's drawing), with one `<path>` or `<g>` per muscle code and the
  `id` equal to the code (MEDIA_SPEC §6), covering the codes on `main` including `forearms` and `neck`.
- The client colours `primary`, `secondary` and inactive from `exercise_muscles`; `full_body` lights every region
  as secondary; `back` groups `lats`, `upper_back`, `lower_back`.
- The area filters reuse it: an area chip highlights the area's muscle codes (the same table the library area
  fallback used).
- The map is decorative to screen readers; the muscle list is read as text (MEDIA_SPEC §6).

### D. Production plan

#### D.1 Pipeline

ART2's pipeline (`docs/design/art-pilot-3d/source/`) is the production method, extended by ART3:

1. **Pose authoring:** one `Exercise` class per movement: a joint-angle table, timing, planted contacts.
2. **Pose proof:** three keyframe stills and the measured angle table at 8 samples, minutes per exercise.
3. **Coach pose sign-off** on the table and stills, before any final render (§D.4).
4. **Final render:** Cycles, 720×720, 32 samples with denoising, both variants in one run; posters and thumbnails
   from frame 0; checks (`checks.json`: ffprobe, ΔE00, seam, poster = frame 0).
5. **Coach clip sign-off** on the loop (MEDIA_SPEC §9 checklist).
6. **Upload and bind:** a coordinator-run script on a trusted machine uploads to Storage with the service role
   (never in Git, never in a cloud session) and the import binds the slots with `approved_at` = the sign-off date.

Generated media do **not** go into Git (110 MB). Git holds the source, the manifests (`media-slots.v1.json` with
SHA-256 per file), the coach tables and a low-resolution preview page per batch. The renders themselves live in
Storage, and the owner's archive keeps a copy outside Git.

#### D.2 Priority: what is seen most

A planning weight, computed from the content at `e8ee547`: each programme day counts 1 for each distinct
exercise in its workout, each listed free workout counts 3. 279 of the 346 exercises appear in some workout;
67 appear only in the library, search and the custom builder.

| Tier | Exercises | Cumulative weight | Content |
|---|---|---|---|
| T1 | the top 40 | 66 % | warm-up, cool-down and core basics used everywhere (march in place, diaphragmatic breathing, cat-cow, doorway chest stretch, arm circles, child's pose, hip circles, bird dog, glute bridge, squat, plank, …) |
| T2 | next 40 | 80 % | together with T1, merged with CONTENT_PLAN_V2's launch 80 slugs (union, about 90) |
| T3 | next 80 | 94 % | the rest of the beginner and intermediate programmes |
| T4 | next 119 | 100 % of workout use | advanced and equipment variations |
| T5 | 67 | library only | searched and custom-built only |

Stills are ordered by first impression and frequency: the 12 Home challenge-card figures and 7 body-focus area
pictures, then onboarding people and the welcome screen (DR10), then the programme heroes (19), the two banners,
then the 70 workout heroes and row images. Stills for one tier are made in the same batch as its loops.

Without analytics, the weight is a proxy for "seen most"; REA3's inventory or real usage may reorder T2–T5.

#### D.3 Batches

One **batch** is 20 exercises (40 loops, 40 posters, 40 thumbnails) plus the tier's stills, with one coach round.
Each batch is bounded by paths (§I) and ends with a preview page and a manifest.

| Step | Sessions | Notes |
|---|---|---|
| ART3: rig extension and look lock | 1–2 | front view, lying and side-lying, split stance leg IK, jumps, props (mat, dumbbell, kettlebell, band, chair, wall, step), trainers with soles, simpler stylised faces, softer hijab, tunic drape; benchmark Cycles CPU, Cycles GPU (if any machine has one) and EEVEE on the same three exercises; owner's style frame. |
| Per batch: authoring | 2–3 cloud sessions | about 8 exercises per session after ART3 (ART2's estimate); similar movements share classes, so stretches and holds go faster. |
| Per batch: final render | 12.5 CPU-hours | 20 × 2 × 90 frames × 12.5 s (ART2: 12.5 s per 720 px frame on 4 cores, about 90 unique frames per loop on average). |
| Per batch: coach rounds | 2 (pose, clip) | the owner's coach; about 3 minutes per exercise per round, plus one correction round on about a third. |

**18 batches** cover all 346 exercises (T1–T2 is batches 1–5).

#### D.4 Gates (MEDIA_SPEC §9)

- **Nothing is bound** (no slot, so no user sees it) before technical QA (§D.1 step 4), the coach's clip sign-off and,
  for exercises flagged `physio` in the shard (joint loads, back, neck, knee, pelvic floor), the physiotherapist's.
- **Two coach stages** instead of one: the pose sign-off on the angle table and three stills before the final
  render (a correction then costs minutes, not a 12-hour render), and the clip sign-off after it.
- **Every pose, both variants:** the coach checks that male and female perform the same angles and timing
  (ART2 measured ≤ 0.2°) and that the tunic and hijab hide no joint the cue depends on (MEDIA_SPEC §4).
- **The owner** approves the style frame once (ART3) and each batch's preview page.
- **Recorded:** the reviewer and date in the batch manifest (`coach_signoff`, `physio_signoff`); `approved_at` on
  the slot; the content provenance fields (`coach_reviewed_by/at`) stay about the text, not the media.
- No cloud session, coordinator or Claude may stand in for the coach (MEDIA_SPEC §9).

#### D.5 Licences and rights

- **Components:** the 15 CC0 MakeHuman files pinned by SHA-256 ([LICENSES](../../design/art-pilot-3d/LICENSES.md) §1);
  production mirrors them to AZM's private storage so an upstream change cannot alter or block a render. Any new
  component (prop mesh, texture, font) must be CC0 or made in code; Mixamo, store-bought, scanned and
  AI-generated assets stay excluded.
- **Tools:** Blender as `bpy` (GPL-3.0) is internal tooling; its output is AZM's. The pipeline scripts import `bpy`
  and stay internal; publishing them would need a GPL-compatible licence (LICENSES §2).
- **Per file:** `license_kind = azm_proprietary` and a `rights_reference` `AZM-MEDIA-RIGHTS-2026-NNNN` (S11-D06;
  enforced by `MEDIA_SLOT_INVALID`). The rights register stays outside Git (MEDIA_SPEC §8.3); for code-authored
  media it records "made by AZM sessions", the CC0 component list by hash, "no likeness of a real person", "no AI
  generation of motion or faces", the coach and physio sign-offs and the owner's approval.
- **Likeness:** the base mesh is a generic average body; faces are simplified further in ART3. No person is scanned
  or filmed.

#### D.6 Cost, time and feasibility

| Scope | Render (CPU, 4 cores) | Authoring sessions | Coach time | Calendar (3–4 parallel cloud sessions) |
|---|---|---|---|---|
| ART3 | ≈ 2 h | 1–2 | ≈ 1 h (style, 10 test poses) | 1 round |
| T1 (40) | 25 h | 5 | ≈ 6 h | about 1 week with coach turnaround |
| T1–T2 (≈ 90) | 56 h | 11 | ≈ 13 h | 2–3 weeks |
| All 346 | 216 h | 44 | ≈ 50 h | 3–4 months on CPU in cloud sessions |
| ≈ 130 stills | ≈ 5 h (1080 px, higher samples, about 2 min each) | inside the batches | inside the batches | – |

**Plainly:** authoring, pose proofs, encoding, checks and stills are feasible in cloud sessions. **Rendering the
whole library on cloud-session CPUs is not a practical plan**: 216 CPU-hours is about 18 sessions spending 12 hours
each only on rendering, a session's container can be reclaimed mid-render, and each render must be resumable by
frame. The launch tiers (T1–T2, 56 h) are feasible in cloud sessions if a batch's render is split by variant
across two sessions and the renderer skips frames already on disk, so a reclaimed container resumes. For T3–T5, recommended (Q-2):

1. **ART3 benchmarks EEVEE.** If EEVEE matches the look at a fraction of the cost (not measured yet), the CPU figure
   falls by an order of magnitude and cloud sessions suffice.
2. **Otherwise one GPU machine** renders from the committed source (the coordinator's PC if it has a supported GPU,
   or a rented GPU). GPU speed-up was **not measured** in ART2; it is ART3's job to measure it.
3. **Money:** cloud sessions cost subscription usage only. A rented GPU is an assumption to price before committing
   (commodity rental is commonly quoted around US$0.5–2 per GPU-hour; if the speed-up is 10×, all 346 would need
   about 22 GPU-hours). The coach's ≈ 50 hours and the physiotherapist's share are the larger real cost and are
   the owner's to budget (MEDIA_SPEC §12 item 4).

The critical path is the coach, not rendering: two rounds per batch, 18 batches.

### E. Numbered seven-day maps (D-060 Q5)

#### E.1 How the schema already numbers days

`program_days (week_number 1…, day_number 1–7)` already places every day in a seven-day slot, and a gap is a rest
day (CNT1-D03). The day's **ordinal** is `(week_number − 1) × 7 + day_number`. The grid draws the slots; the bed
icon is how a gap is drawn today (`plan_widgets.dart` `PlanSlot.rest`). The reference (p040, p043–p046) numbers
every slot: grids show 1–7 each week, and day lists show rest days as numbered rows («يوم ٤ · يوم راحة»).

So **numbering is a presentation rule** and **which days rest is a content rule**. Neither needs a schema change.

#### E.2 Presentation rule (client, DR6)

- **Span:** the numbered days a map draws: `7 × duration_weeks` for `week_grid`, the last day's ordinal for
  `day_list`.
- **Every slot in the span is numbered.** A slot with a `program_days` row is a workout day; a slot without one is a
  **numbered rest day**: a numbered cell with a small cup in the grid, a «يوم N · يوم راحة» row in the day list.
- **Day labels** ("Start day N", «اليوم N», the preview header) use the ordinal, not the index among workout days.
- **Passed:** a workout day is passed when completed; a rest day is passed when every earlier workout day is
  completed. **Days left** = span − passed slots, so a new 14-day list reads «١٤ يوماً متبقية» as p043 does. One
  rule for the card and the map (PAR2's DR6 "one days-left rule").
- **Progress** stays `metrics_program_progress` (completed workout days ÷ workout days); the ring and the
  trophy count workout days.
- The rule applies to every release, old or new, because it reads only existing columns.

#### E.3 Content rule (new releases, DR12)

The validator (`backend/scripts/programs.mjs check`) gains, for new releases only:

1. **`day_list`:** the last ordinal equals the number in the title ("14 days" ⇒ ordinal 14); rest days are gaps
   inside the span; the last day is a workout day.
2. **`week_grid` challenge families:** every slot of every week holds a day. A former rest slot becomes a **light
   day**: an existing listed stretch, mobility or warm-up workout of at most 600 s (beginner) or 900 s (others),
   chosen by the coach. The coach may instead keep a slot as a rest day; it then shows numbered with a cup (§E.2),
   which still satisfies Q5.
3. `sessions_per_week` = workout days ÷ weeks, rounded; `duration_weeks` = ⌈span ÷ 7⌉ (a 30-day list has a 2-day
   fifth week).
4. Light days are ordinary workout days: they unlock in order, count in the streak and the weekly goal, and are
   coach-signed like any day.

This **amends RFC-0009 Q-4** for day-list programmes: the title says "٣٠ يوماً" / "30 days" and the span is 30
numbered days, rest days included, as in the reference, instead of "30 training days" over 35. RFC-0009 Q-4 chose
"training days" because no partial week existed; ordinals make a 2-day fifth week ordinary. Grid programmes keep
their titles.

| Releases (listing slugs) | Today | New release |
|---|---|---|
| `full-body-challenge` ×3, `upper-body-28`, `lower-body-challenge` ×2, `posture-28`, `full-body-28`, `fat-loss-women-28` ×2 | 20 workout days, 7 or 8 bed slots | 28 numbered days: 20 training + up to 8 light or numbered rest (coach) |
| `calisthenics-28` | 16 workout days, 10 gaps | as above |
| `home-start`, `bodyweight-foundations`, `fat-loss-circuits`, `dumbbell-strength`, `endurance-builder`, `advanced-conditioning` (v1) | 2–12 days, 2–14 gaps | numbered by §E.2 now; new releases only if the coach wants light days (these are beginner-first, so numbered rest is acceptable) |
| `core-burn-14` ×2 | 12 days over 14 | already a 14-day span; no new release needed |
| `core-30` ×2, `dumbbell-30` ×2, `fat-loss-men-30` ×2 | 30 days over a 35-day span | 30-day span: about 25–26 workout days + 4–5 numbered rest (coach), retitled «٣٠ يوماً» |
| `pelvic-floor-14`, 12 `personal-plan-*` | no gaps | none |

#### E.4 `start_workout` and the sequential unlock

- **No change.** RFC-0010 §E.2's frontier is the first `program_days` row in order without a completed session.
  Rest days have no row, so they never block and can never be started; light days are rows, so they unlock in
  order like any day.
- The replay step stays first, `PROGRAM_DAY_LOCKED` keeps its meaning, and the probe index is unchanged.
- **M3 streak:** unchanged. A numbered rest day still breaks the streak (D-057: "rest days break it"); light days
  give the user a short session that keeps it. The card and map never call a rest day "done".

#### E.5 Effect on enrolled users

- An enrolment pins its `program_release_id`; published content is immutable, and a retired release keeps serving
  its enrolments (`start_workout` accepts `published` or `retired`). **Nothing moves under an enrolled user.**
- After DR6 ships, an enrolled user's map shows numbers in the old gaps (with a cup) and ordinal day labels. The
  same session may read "day 5" where it read "day 3"; history rows show workout titles and dates, so no stored
  value changes.
- To adopt the new release, the user uses **Restart plan** (§F), which moves to the published release from day 1.
  There is no in-place migration of a position between releases (it would need a day mapping, as RFC-0009 Q-9
  noted for levels).
- New enrolments, level switches and the personal plan pick the published release, so new users get the new maps.

### F. Restart plan (D-060 Q6)

#### F.1 Behaviour

The ⋮ menu of a programme map offers «إعادة الخطة» / "Restart plan" (p042). It ends the current enrolment of
this programme and starts a new one at day 1 in one transaction. **Nothing is deleted:** sessions, history, the
streak, the weekly goal and body data stay. RFC-0004's difficulty adjustment resets to 0 with the new enrolment
(RFC-0004 Q-6).

#### F.2 Why a server action

The client could call `leave_program` then `enroll_in_program`, but the two calls are not atomic: a lost or failed
second call leaves the user with no plan, a retry can race another device, and choosing the release (the pinned
one or the newer published one) is a server rule. One RPC makes it one transaction with one idempotency key.

#### F.3 The RPC

`public.restart_program(p_enrollment_id uuid, p_client_enrollment_id uuid) returns jsonb`, `security definer`,
`set search_path = ''`, granted to `authenticated`, revoked from `public, anon`. Steps, in order:

1. `AUTH_REQUIRED` without a user; `INVALID_ARGUMENT` (`field`) for a null argument.
2. **Replay first:** if the caller has an enrolment with `client_enrollment_id = p_client_enrollment_id`, return it
   when its `restarted_from_enrollment_id = p_enrollment_id`, else `IDEMPOTENCY_PAYLOAD_MISMATCH`
   (`existing_id`). A retried restart after a lost answer is answered even though the old enrolment is no longer
   active.
3. Consents in force, else `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`), as `enroll_in_program` step 3a.
4. Lock the caller's enrolment `p_enrollment_id` `for update`; absent or another user's → `ENROLLMENT_NOT_FOUND`.
   - `active`: allowed.
   - `completed`: allowed only when the caller has no other active enrolment, else `ENROLLMENT_ACTIVE_EXISTS`.
   - `abandoned`: `ENROLLMENT_NOT_ACTIVE`.
5. An `active` session in this enrolment → `SESSION_ACTIVE_EXISTS` (`session_id`, `client_session_id`); the client
   offers to end or discard the workout first.
6. **Target release:** the programme's currently `published` release (the pinned one if still published, a newer one
   after a re-release); none → `RELEASE_NOT_AVAILABLE`. Entitlement as `enroll_in_program` (`ENTITLEMENT_REQUIRED`;
   D-044's free access passes).
7. An `active` old enrolment becomes `abandoned` (`abandoned_at = now()`); a `completed` one stays completed.
8. Insert the new enrolment: `status active`, `started_on` = the caller's local date (as `enroll_in_program`),
   `restarted_from_enrollment_id = p_enrollment_id`.
9. Return `private.enrollment_json(new, true)` plus `restarted_from_enrollment_id`, `program_release_id` and
   `release_changed` (boolean).

No new error code; error-codes **1.9.0** lists `restart_program` as a raiser of the codes above.

#### F.4 Schema (migration MED-M2, named `…_restart_program`)

```sql
alter table public.program_enrollments
  add column restarted_from_enrollment_id uuid
    references public.program_enrollments (id) on delete set null,
  add constraint program_enrollments_restart_not_self_ck check (restarted_from_enrollment_id <> id);
create index program_enrollments_restarted_from_idx on public.program_enrollments (restarted_from_enrollment_id);
```

- `on delete set null` so `reset_progress` (cutoff deletes) and `delete_training_history` never fail on the link.
- The column is readable through the existing select-own policy; clients still have no write grant.
- `export_my_data` builds enrolments from the row, so the column appears in the export: data-export **1.5.0**,
  additive.

#### F.5 Relation to `reset_progress`

| | `restart_program` (new, per plan, ⋮) | `reset_progress` (RFC-0010 §F, Workout settings) |
|---|---|---|
| Scope | one programme | every plan and every session |
| Deletes | nothing | sessions and enrolments up to a recorded cutoff |
| Streak, weekly goal, history | kept | gone (they are derived from sessions) |
| Idempotency | `p_client_enrollment_id` replay | `p_client_request_id` with the first call's cutoff |
| Result | a new active enrolment at day 1 | no enrolment |

The two never share a label. «إعادة ضبط التقدّم» stays the global reset; «إعادة الخطة» is per plan.

#### F.6 RLS, privileges and tests

- `restart_program` is the **seventeenth** `security definer` RPC: P-005's count goes 16 → 17 in
  `100_privileges.sql`, with its reason.
- Every statement is predicated on `auth.uid()`; it touches only the caller's enrolments.
- pgTAP `backend/supabase/tests/database/2900_restart_program.sql`, rows from `T-347`:
  1. restarts an active enrolment: old `abandoned`, new `active`, same programme, `started_on` today, link set;
  2. sessions, set logs and feedback of the old enrolment survive; `metrics_current_streak` and
     `metrics_weekly_goal` unchanged;
  3. replay with the same `p_client_enrollment_id` returns the same row, `created: false`;
  4. same id with another `p_enrollment_id` → `IDEMPOTENCY_PAYLOAD_MISMATCH`;
  5. another user's enrolment → `ENROLLMENT_NOT_FOUND` (cross-user negative);
  6. an abandoned enrolment → `ENROLLMENT_NOT_ACTIVE`;
  7. a completed enrolment with no other active one → restarted; with another active one → `ENROLLMENT_ACTIVE_EXISTS`;
  8. an active session in it → `SESSION_ACTIVE_EXISTS`;
  9. a re-released programme → the new published release, `release_changed: true`;
  10. no published release → `RELEASE_NOT_AVAILABLE`;
  11. withdrawn consent → `ONBOARDING_INCOMPLETE`;
  12. `anon` cannot execute; P-005 = 17;
  13. `reset_progress` and `delete_training_history` still succeed with a restart link present;
  14. `start_workout` on the new enrolment's day 2 → `PROGRAM_DAY_LOCKED` (a fresh frontier).
- Client: the confirm sheet ("Your progress in this plan starts again from day 1. Your workout history and streak
  stay."), a request id kept until success, the offline state (a restart is never queued), refresh of the map and
  Home. ARB block `dr7*`.

#### F.7 Contract note

`rpc-program-enrollment.v1.md` **1.1.0 → 1.2.0**: the new RPC, its steps, its replay rule and its response;
data-access **1.12.0** (the readable column, together with §C.3 if both land in one session, else 1.12.0/1.13.0 in
merge order); error-codes 1.9.0; data-export 1.5.0. All additive; frontend review in DR7.

### G. abs-beginner depth and retitles (DR12)

All are **new releases or curation re-imports**; no published row is edited.

- **abs-beginner:** today 8 items, 840 s; the reference's beginner abs is 16 exercises, about 16 min (PAR2 p138,
  p065). A new workout release with about 16 main items, at most 1,000 s, coach-signed. Because RFC-0009 M8 puts the
  release number into fingerprints, any programme that uses the workout re-releases with it; the import report
  lists them.
- **Body-focus depth** (p065–p071: abs, arm, chest, leg, glute, shoulder-back, forearm against the reference's
  minutes) is the same mechanism and optional; DR12 proposes the list, the coach chooses.
- **Counts:** D-060 Q7 counts the main part only, which is a client rule (DR9). No title is changed to match a count.
- **Area row titles:** the 21 body-focus workout titles use the tab's name and level («الساقين · مبتدئ», «الظهر
  والكتفين · …») so the row repeats the tab as the reference does; workout titles are release content, so these are
  new workout releases (title-only, same items; the import re-releases them).
- **Recommended title:** `home-recommended`'s banner title stops repeating the section title; sections are curation
  (`content_sections`, mutable by re-import), so this is a `content-sections.v1.json` change, not a release.
- **Day-list titles** «٣٠ يوماً» per §E.3.

## Data, contracts and compatibility

| Item | Change | Compatibility |
|---|---|---|
| Migration MED-M1 `…_content_media_slots` | enum, table, indexes, trigger, RLS, Storage policy, import | additive |
| Migration MED-M2 `…_restart_program` | column, check, index, RPC, grants | additive; P-005 16 → 17 |
| `data-access.v1.md` | 1.11.0 → 1.12.0 (content slots; the restart column) | additive |
| `rpc-program-enrollment.v1.md` | 1.1.0 → 1.2.0 | additive |
| `error-codes.v1.md` | 1.8.0 → 1.9.0 (raisers only) | additive |
| `data-export.v1.md` | 1.4.0 → 1.5.0 (the column) | additive; `format_version` stays 1 |
| `backend/content/media-slots.v1.json` | new manifest (exercise and content slots) | – |
| `programs.mjs check` | §E.3 rules for new releases | old releases exempt |
| Content | new releases per §E.3 and §G | enrolments keep their release (§E.5) |

`exercise_media_slots`, `start_workout`, `reset_progress`, the metrics and the streak are unchanged.

## Security, privacy and abuse

- **No personal data** in media; no real person's likeness; no AI-generated motion or faces (D-003).
- **Read access** stays `authenticated` only and only for visible subjects; unbound and draft assets are unreadable.
  Media URLs are not public, which limits scraping; the cost is no anonymous CDN (Q-4).
- **Service role** is used only by the coordinator's upload script on a trusted machine; never in Git, a handoff or a
  cloud session (AGENTS.md).
- **Body-fat pictures** are clothed torsos; they are health-adjacent and stay behind RFC-0010 §G.5's notice where
  the picker is.
- **Restart plan** acts only on the caller's rows; a replay cannot attach a new enrolment to another user's old one
  (step 2 compares within the caller's rows); it deletes nothing, so it cannot be used to erase evidence or bypass
  RFC-0005.
- **Modesty and safety:** MEDIA_SPEC §4 clothing for both variants; the coach rejects any frame that teaches a
  common mistake.

## Alternatives

1. **An outside studio** (D-046's original path): the owner chose ART2's style (D-060). The pipeline keeps a studio
   possible later: MEDIA_SPEC naming and slots are producer-neutral.
2. **ART1's flat SVG:** smaller and cheaper, but further from the reference and not playable as SVG animation in
   Flutter (ART1-D05).
3. **Bundling all exercise media in the app:** about 115 MB, every update re-ships it; rejected. Bundling stays for
   first-run and offline assets (§C.4).
4. **Media on releases (RFC-0001 §E's original path):** every clip would re-release the exercise and its workouts;
   RFC-0009 §F rejected it; §C.3 follows the same reasoning for heroes.
5. **Explicit rest rows** (`program_days.kind = 'rest'`, nullable workout): makes rest days data, but every reader
   of `program_days` (about 20 functions) assumes a workout; the gap already means rest. Rejected.
6. **Client-only Restart plan** (leave + enrol): not atomic (§F.2). Rejected.
7. **Restart into the pinned release always:** keeps users on retired content forever; rejected in favour of the
   published release, with `release_changed` shown in the sheet.

## Rollout, migration and rollback/forward fix

### H. Order

1. **DR2** (light media slot) first, so every later file has a place.
2. **ART3** (rig, look, benchmarks), then the owner's style frame.
3. **MED1** (backend, local): MED-M1 and the media manifest import; data-access 1.12.0. **DR7** may share the
   local session or follow: MED-M2 and the RPC; contracts.
4. **ART4-01…** batches in tier order, each followed by a coordinator upload and slot import; **MEDIA1** (client)
   wires the resolver, cache and prefetch after MED1.
5. **DR6** (client numbering, day list) may land before any content: it reads existing columns.
6. **DR12** content shards, then the local import (dry run, apply, replay) after DR6 is on the owner's build, so no
   client shows a 2-day fifth week without numbering.

- **Forward-only** migrations; no applied migration is edited.
- **Rollback:** unbinding a slot (re-import without it) returns the placeholder at once; revoking execute on
  `restart_program` hides the action without data loss; the restart column stays. A bad content release is
  superseded by another release; enrolments on it keep it (§E.5) and may restart.

## Test and observability plan

- **pgTAP:** §F.6 (`T-347`…); MED-M1: slot check (wrong licence, missing rights reference, wrong path, video role
  on an image), exactly-one-subject check, select of a visible subject, no select of an unlisted subject's slot or
  of an unbound asset, `anon` nothing, Storage object readable only when bound, import created / updated / skipped
  / unbound and dry run, about 12 rows after the §F.6 block.
- **Content:** `programs.mjs check` with a failing fixture per §E.3 rule; the import report for the re-released
  workouts and programmes.
- **Media QA:** `checks.json` per batch (ffprobe per MEDIA_SPEC §11.1, ΔE00, seam, poster = frame 0, sizes); the
  preview page; a phone check per batch in the player (RTL and LTR, no mirroring, poster offline) in the next
  device round.
- **Client:** resolver order, cache key by path, prefetch order, reduce-motion poster, offline fallbacks; DR6's
  numbering, ordinal labels and days-left vectors (a 14-day list at day 0, after a rest day, at the end); DR7's
  sheet, replay after a lost answer, offline state; goldens rendered on Windows by the coordinator.
- **Observability:** the import reports (slots created/unbound per batch); no client analytics are added.

## Open questions and decision

### I. Bounded rows (proposed; not started)

Every cloud row pushes only its `codex/*` branch; ARB keys go in one row-prefixed block at the end of each file;
goldens are rendered on Windows by the coordinator.

| Row | Lane / where | Allowed paths | Inputs | Acceptance |
|---|---|---|---|---|
| **ART3** rig and look | design, cloud | `docs/design/art-pilot-3d/**` (or `tools/media3d/**` if the coordinator moves the pipeline), handoff/STATUS | this RFC; ART2 handoff "rig work" list; MEDIA_SPEC §3–§5 | front, lying, side-lying, split-stance and jump solvers; 7 props; trainers, simpler faces, hijab and tunic drape; 10 test exercises covering every pose class as stills and 2 loops; render time per frame for Cycles CPU, EEVEE and (if available) GPU; owner's style frame; README §6 angle tables for the coach |
| **MED1** content media slots | backend, local (database) | `backend/supabase/migrations/**` (new), `backend/supabase/tests/database/**`, `backend/content/media-slots.v1.json` (schema and an empty payload), `contracts/backend/data-access.v1.md`, DATA_MODEL | this RFC accepted | MED-M1 applied on development; pgTAP green incl. negatives; advisors clean; data-access 1.12.0 |
| **DR7** Restart plan | integration, local + cloud | MED-M2 migration, `2900_restart_program.sql`, `100_privileges.sql`, `contracts/backend/{rpc-program-enrollment,error-codes,data-export,data-access}.v1.md`, `frontend/lib/features/programs/**`, ARB block `dr7*`, tests | this RFC accepted | §F.6 pgTAP green on development; contracts bumped; ⋮ item with the sheet, offline state and replay; goldens listed for Windows |
| **ART4-NN** exercise batch (×18) | design/content, cloud | the pipeline's exercise classes, `docs/design/media-batches/NN/**` (preview, manifest, coach tables; no MP4 in Git), handoff/STATUS | ART3 merged; the tier list (§D.2); coach tables | 20 exercises × 2 variants: loops, posters, thumbnails meeting MEDIA_SPEC §11.1 in `checks.json`; the tier's stills; manifest with SHA-256; coach pose sign-off recorded before final render; renders handed to the coordinator outside Git |
| **ART4-up** upload and bind (per batch) | coordinator, local | Storage (outside Git), `backend/content/media-slots.v1.json` | a signed batch | slots imported (created count = signed files); a phone check in the player |
| **MEDIA1** client resolver and cache | frontend, cloud | `frontend/lib/core/media/**` (new), the DR2 slot, `frontend/lib/features/{workouts,catalog,programs,home,discover,onboarding}/**` (wiring), `pubspec.yaml` (one cache dependency if needed), tests | MED1 merged; DR2 merged | §C.5 resolver, cache, prefetch, offline and reduce-motion; bundled assets wired (§C.4); body map widget (§C.6) once its SVGs exist |
| **DR6** numbered maps | frontend, cloud | as PAR2's DR6 | this RFC accepted | §E.2 span, ordinal labels, numbered rest cell and row, one days-left rule; the vectors in the test plan |
| **DR12** content shape | content, cloud then local import | `backend/content/programs/*.v2.json` (new shards or release blocks), `backend/content/content-sections.v1.json`, `backend/scripts/programs.mjs` (§E.3 rules + fixtures), handoff/STATUS | this RFC accepted; coach choices for light days and rest placement | new releases per §E.3 and §G; `programs.mjs check` PASS; failing fixture per rule; import after DR6 is on the owner's build |

### J. Open questions (recommended answers; the coordinator accepts under the owner's delegation unless marked owner)

| # | Question | Who | Recommended answer |
|---|---|---|---|
| Q-1 | Is ART2's pipeline the production method for all media, stills included? | owner | **Yes.** One character, light and background for loops, heroes, cards, onboarding and body-fat pictures; a studio stays possible later because naming and slots are producer-neutral. |
| Q-2 | Where are T3–T5 rendered? | owner | **Decide after ART3's benchmark:** EEVEE in cloud sessions if it holds the look; else one GPU machine (the coordinator's, or rented after a price check). T1–T2 render in cloud sessions either way. |
| Q-3 | Background colour (ART2-D02)? | owner | **`#FAFAFA` (`AzmPalette.mediaWell`)**, the reference's well; MEDIA_SPEC §5's cream and navy were set before the reference look was chosen. Changing it later is a re-encode. |
| Q-4 | Keep media behind the JWT or move them to a public CDN bucket? | coordinator | **Keep authenticated** (existing policies, no scraping of AZM-owned media); revisit if egress cost or start latency on the 425 dp test phone is a problem. |
| Q-5 | Default model variant before the user chooses? | owner | **The onboarding gender answer when given, else `female`** (modest wear, MEDIA_SPEC §4); changeable in Workout settings; device-only. |
| Q-6 | Is a 1080 px master render required for code-authored media? | coordinator | **No.** The committed source and deterministic re-render are the master; MEDIA_SPEC §2's master row applies to studio deliveries. |
| Q-7 | Do grid challenge families get light days or numbered rest days? | coach + owner | **Light days** (stretch, mobility or warm-up, ≤ 600 s for beginners) in the 28-day challenge families, matching the reference's seven training-looking days; **numbered rest** in the v1 beginner programmes and wherever the coach prefers rest. Both satisfy Q5. |
| Q-8 | Do day-list titles become "30 days" with rest days inside (amending RFC-0009 Q-4)? | owner + coach | **Yes**, «٣٠ يوماً» over 30 numbered days, as the reference; about 25–26 workout days. |
| Q-9 | Can a light day be skipped? | owner | **No, not now.** It is an ordinary day under the sequential rule; a skip needs a server action and changes the streak's meaning. Revisit with REA4b evidence. |
| Q-10 | Does Restart plan move the user to a newer published release? | coordinator | **Yes**, and the sheet says so when `release_changed` would be true. |
| Q-11 | Is Restart plan shown before enrolment (PAR2's DR7 note)? | coordinator | **No.** ⋮ appears only when the plan has the active enrolment or the latest completed one; a plan never started has nothing to restart. |
| Q-12 | Restart with an active session in the plan? | coordinator | **Refuse with `SESSION_ACTIVE_EXISTS`**; the sheet offers to end or discard the workout first. Silent abandonment would lose a workout. |
| Q-13 | Is the per-exercise media work blocked on the coach's text review? | coach | **Yes for the clip sign-off**, as MEDIA_SPEC §9's order note says: a batch's exercise text is reviewed before its poses are signed. Pose authoring may start earlier. |

### Decision

Pending. MED-M1 and MED-M2 are schema and RLS changes and wait for this RFC to be `Accepted` (AGENTS.md). ART3,
DR6 and the media authoring rows touch no schema and may start on acceptance; no file is bound, and no content
release is imported, before the gates in §D.4 and §H pass.
