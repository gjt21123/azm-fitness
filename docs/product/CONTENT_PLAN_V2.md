# AZM content plan v2 — launch library and programmes

Status: `PROPOSED — AI-DRAFTED, NOT YET COACH- OR PHYSIO-REVIEWED`
Owner: Product owner
Drafted: 2026-10-16 by SC1 (backend/content), from the coach-lens audit of the same day
Depends on: [RFC-0001](../architecture/rfc/RFC-0001-content-schema-v2.md) (Proposed) for tags,
typed relations, new muscle codes, per-side/RPE and the video media model

> **Human review gate (owner action).** Every exercise, cue and programme below was drafted by an AI
> session. None of it may be imported outside development, shown to beta users, or filmed until a
> **certified strength coach** (NSCA-CSCS or equivalent) and a **physiotherapist** have reviewed and
> signed it off. The physiotherapist reviews at least everything tagged with a joint load, every
> `pregnancy_safe` value, every back exercise and the low-impact and Ramadan programmes. The
> reviewers' names and dates are recorded in the content provenance (RFC-0001 §F). Appointing
> them, and paying for the review, is the owner's decision and action; no session can substitute
> for it.

## 1. Why this plan exists

The audit scored the training content 3/10: 30 synthetic exercises, 11 workouts repeated up to
12 times, identical weeks, single-exercise warm-ups (a plank among them), work sets used as
cool-downs, no stretching, no equipment-free pull, no low-impact cardio, and stated durations
about twice the real ones. SC1 (content 1.1.0) fixed what the current schema allows. This plan
specifies the launch content that replaces it. It amends the D-010 scale ("about 30 exercises");
recording that amendment in `OPEN_DECISIONS.md` is the owner's step.

Non-goals: pregnancy/postnatal programmes (v2, physiotherapist-led), older-adult and balance
programmes, plan generation (ONB-11 stays rejected), any user health questionnaire (needs a
privacy RFC), audio scripts (P1).

## 2. Design rules every programme follows

These are acceptance criteria; the v2 content tools (RFC-0001 rollout step 1) check the
measurable ones.

1. **RAMP warm-up, 3-5 minutes, from the warm-up library.** Raise (march, step jack, easy jacks),
   Activate (bridge, bird dog, clamshell), Mobilise (cat-cow, world's greatest stretch, leg
   swings, arm circles), Prime (a light set of the session's first main movement). No static hold
   and no work set counts as a warm-up. Exception: the 7-minute daily programme uses a
   60-second raise-and-mobilise, stated in its description.
2. **Real cool-down, 3-5 minutes.** One minute of marching or diaphragmatic breathing, then three
   or four static stretches of 20-30 s (per side where one-sided) for the muscles the session
   used. No work set counts as a cool-down.
3. **Four-week cycle.** W1 learn (technique, RPE 6-7); W2 + volume (one more set or round);
   W3 + density or difficulty (shorter rest or the next exercise on the ladder); W4 deload
   (30-40 % less volume, RPE ≤ 6) with a **test day** at the end (max push-ups, longest plank,
   timed sit-to-stand). Programmes longer than four weeks repeat the cycle one ladder step higher.
4. **Double progression on every strength item.** A rep range (for example 8-12) and an RPE
   ceiling. When every set reaches the top of the range at RPE ≤ 8, the next session uses the
   `progression` relation; two failed sessions use the `regression`.
5. **Push:pull 1:1 in sets per week**, also without equipment (prone Y-T-W, reverse snow angel,
   towel row, superman). Horizontal and vertical pushes count as push.
6. **Three duration options per day: short ~10, standard ~20, long ~30 minutes**, by changing only
   the number of circuit rounds; warm-up and cool-down stay whole in every option. *Schema note:*
   today a programme day names exactly one workout and `start_workout` cannot change rounds, so
   this needs either a rounds override on `start_workout` or a day-variant relation. It is not in
   RFC-0001; it must be added to RFC-0001 or raised as RFC-0002 before phase 3 below.
7. **A no-jump/quiet variant for every programme.** Every `impact = high` exercise in a session has
   a `joint_friendly_swap` or `regression` with `impact ≠ high` and `noise = quiet`. The client
   applies them at start through the existing `start_workout` `p_substitutions` parameter, so no
   second programme release is needed.
8. **Honest durations and copy.** `estimated_duration_seconds` is derived from the recipe (already
   enforced since 1.1.0). Abs content says plainly that spot reduction does not exist.
9. **Per-side is explicit.** Every one-sided exercise has `per_side = true` and every one-sided item
   states "per leg/per side"; the player announces "switch sides".

## 3. Launch exercise library — 80 exercises, 67 equipment-free

"Equipment-free" means no purchased equipment is required; household fixtures (wall, stair,
sofa, a chair as a sitting target only, a towel, water bottles) are allowed and named in the
instructions. Columns: level B/I/A; impact N(one)/L(ow)/H(igh); noise Q(uiet)/M(oderate)/L(oud);
side = `per_side`; joints = notable `exercise_joint_loads`; relations use RFC-0001 kinds
(`reg` regression, `prog` progression, `swap` joint-friendly or no-equipment swap).

### 3.1 Kept from content 1.1.0 (30; tags to backfill)

| Slug | Level | Impact/noise | Side | Joints | Relations to add |
|---|---|---|---|---|---|
| bodyweight-squat | B | N/Q | – | knee | reg chair-squat; prog split-squat, jump-squat; swap wall-sit |
| push-up | I | N/Q | – | wrist, shoulder | reg knee-push-up; prog diamond-push-up, pike-push-up |
| glute-bridge | B | N/Q | – | – | prog single-leg-glute-bridge, hip-thrust |
| plank | B | N/Q | – | shoulder, wrist | reg knee-plank; prog plank-shoulder-taps |
| forward-lunge | I | N/Q | yes | knee | reg reverse-lunge; swap split-squat |
| reverse-lunge | B | N/Q | yes | knee | reg split-squat; prog bulgarian-split-squat |
| wall-sit | B | N/Q | – | knee | prog bodyweight-squat |
| incline-push-up | B | N/Q | – | wrist | reg wall-push-up; prog knee-push-up |
| knee-push-up | B | N/Q | – | wrist | reg incline-push-up; prog push-up |
| mountain-climber | I | H/M | – | wrist, shoulder | swap plank-shoulder-taps, standing-knee-to-elbow |
| jumping-jack | B | H/L | – | knee, ankle | swap step-jack |
| high-knees | B | H/L | – | knee, ankle | swap march-in-place |
| bird-dog | B | N/Q | yes | – | prog plank-shoulder-taps |
| dead-bug | B | N/Q | yes | – | prog reverse-crunch; secondary muscles hip_flexors, obliques |
| side-plank | I | N/Q | yes | shoulder | reg knee-side-plank |
| superman-hold | B | N/Q | – | lower_back | swap prone-y-t-w |
| calf-raise | B | N/Q | – | – | swap wall-calf-stretch (cool-down only) |
| step-up | B | N/Q | yes | knee | reg reverse-lunge |
| hip-thrust | I | N/Q | – | – | reg glute-bridge |
| dumbbell-romanian-deadlift | I | N/Q | – | lower_back | reg single-leg-rdl (unloaded), hip-hinge-drill |
| dumbbell-goblet-squat | I | N/Q | – | knee | reg bodyweight-squat |
| dumbbell-shoulder-press | I | N/Q | – | shoulder | swap pike-push-up |
| dumbbell-bent-over-row | I | N/Q | – | lower_back | swap towel-door-row, resistance-band-row |
| dumbbell-biceps-curl | B | N/Q | – | – | swap towel-door-row |
| dumbbell-triceps-kickback | I | N/Q | – | – | swap diamond-push-up |
| resistance-band-row | B | N/Q | – | – | swap towel-door-row |
| resistance-band-lateral-raise | B | N/Q | – | shoulder | swap arm-circles (warm-up only) |
| kettlebell-swing | A | N/M | – | lower_back | reg dumbbell-romanian-deadlift |
| pull-up | A | N/Q | – | shoulder | reg towel-door-row, resistance-band-row |
| jump-rope-basic-bounce | I | H/L | – | ankle, knee | swap step-jack, boxer-shuffle |

### 3.2 New equipment-free (48)

| Group | Slug | العربية | English | Level | Impact/noise | Side | Joints | Key relations |
|---|---|---|---|---|---|---|---|---|
| Warm-up | arm-circles | دوائر الذراعين | Arm circles | B | N/Q | – | – | – |
| Warm-up | neck-tilts | إمالة الرقبة | Neck tilts | B | N/Q | yes | neck | – |
| Warm-up | leg-swings | أرجحة الساق | Leg swings (front and side) | B | N/Q | yes | – | – |
| Warm-up | cat-cow | القطة والبقرة | Cat-cow | B | N/Q | – | – | – |
| Warm-up | worlds-greatest-stretch | أفضل إطالة في العالم | World's greatest stretch | I | N/Q | yes | – | reg kneeling-hip-flexor-stretch |
| Warm-up | inchworm | مشية الدودة | Inchworm | I | N/Q | – | wrist | reg cat-cow |
| Warm-up | torso-twist | لفّ الجذع واقفاً | Standing torso twist | B | N/Q | – | – | – |
| Warm-up | march-in-place | المشي في المكان | March in place | B | L/Q | – | – | prog high-knees |
| Cool-down | childs-pose | وضعية الطفل | Child's pose | B | N/Q | – | knee | – |
| Cool-down | sphinx-stretch | إطالة أبو الهول | Sphinx stretch | B | N/Q | – | lower_back | – |
| Cool-down | supine-hamstring-stretch | إطالة الفخذ الخلفي مستلقياً | Supine hamstring stretch | B | N/Q | yes | – | – |
| Cool-down | standing-quad-stretch | إطالة الفخذ الأمامي واقفاً | Standing quad stretch | B | N/Q | yes | – | – |
| Cool-down | kneeling-hip-flexor-stretch | إطالة ثانية الورك على الركبة | Kneeling hip-flexor stretch | B | N/Q | yes | knee | – |
| Cool-down | figure-four-glute-stretch | إطالة الأرداف بوضعية الرقم 4 | Figure-four glute stretch | B | N/Q | yes | – | – |
| Cool-down | doorway-chest-stretch | إطالة الصدر عند إطار الباب | Doorway chest stretch | B | N/Q | – | shoulder | – |
| Cool-down | wall-calf-stretch | إطالة السمانة على الحائط | Wall calf stretch | B | N/Q | yes | – | – |
| Cool-down | diaphragmatic-breathing | تنفّس بطني (حجابي) | Diaphragmatic breathing | B | N/Q | – | – | – |
| Squat | chair-squat | سكوات إلى الكرسي | Squat to chair | B | N/Q | – | knee | prog bodyweight-squat |
| Squat | sumo-squat | سكوات سومو | Sumo squat | B | N/Q | – | knee, hip | – |
| Squat | split-squat | سكوات مقسوم | Split squat | B | N/Q | yes | knee | prog bulgarian-split-squat |
| Hinge | hip-hinge-drill | تمرين ثني الورك على الحائط | Wall hip-hinge drill | B | N/Q | – | – | prog single-leg-rdl |
| Hinge | single-leg-rdl | الرفعة الرومانية على ساق واحدة | Single-leg Romanian deadlift | I | N/Q | yes | – | reg hip-hinge-drill |
| Hinge | single-leg-glute-bridge | جسر الأرداف على ساق واحدة | Single-leg glute bridge | I | N/Q | yes | – | reg glute-bridge |
| Lunge | lateral-lunge | طعنة جانبية | Lateral lunge | I | N/Q | yes | knee, hip | reg sumo-squat |
| Lunge | bulgarian-split-squat | السكوات البلغاري على الكنبة | Bulgarian split squat (sofa) | I | N/Q | yes | knee | reg split-squat |
| Push | wall-push-up | الضغط على الحائط | Wall push-up | B | N/Q | – | – | prog incline-push-up |
| Push | diamond-push-up | ضغط ضيّق (الماسة) | Diamond push-up | A | N/Q | – | wrist, shoulder | reg push-up |
| Push | pike-push-up | ضغط الكتف المنحني | Pike push-up | I | N/Q | – | shoulder, wrist | reg incline-push-up |
| Pull | prone-y-t-w | رفع Y-T-W على البطن | Prone Y-T-W raise | B | N/Q | – | shoulder | prog reverse-snow-angel |
| Pull | reverse-snow-angel | ملاك الثلج المعكوس | Reverse snow angel | B | N/Q | – | shoulder | prog towel-door-row |
| Pull | towel-door-row | تجديف بالمنشفة على إطار الباب | Towel doorframe row | I | N/Q | – | shoulder | reg reverse-snow-angel |
| Core | knee-plank | بلانك على الركبتين | Knee plank | B | N/Q | – | – | prog plank |
| Core | knee-side-plank | بلانك جانبي على الركبتين | Knee side plank | B | N/Q | yes | shoulder | prog side-plank |
| Core | reverse-crunch | الطحن العكسي | Reverse crunch | I | N/Q | – | lower_back | reg dead-bug |
| Core | bicycle-crunch | طحن الدراجة | Bicycle crunch | I | N/Q | – | neck | reg dead-bug |
| Core | plank-shoulder-taps | بلانك مع لمس الكتف | Plank shoulder taps | I | N/Q | – | wrist, shoulder | reg plank |
| Glutes/hip | clamshell | المحارة | Clamshell | B | N/Q | yes | – | prog side-lying-leg-raise |
| Glutes/hip | side-lying-leg-raise | رفع الساق جانبياً مستلقياً | Side-lying leg raise | B | N/Q | yes | – | prog fire-hydrant |
| Glutes/hip | donkey-kick | ركلة الحمار | Donkey kick | B | N/Q | yes | wrist | – |
| Glutes/hip | fire-hydrant | فتح الورك على أربع | Fire hydrant | B | N/Q | yes | wrist | – |
| Low-impact cardio | step-jack | فتح القدمين بالتناوب | Step jack | B | L/Q | – | – | prog jumping-jack |
| Low-impact cardio | boxer-shuffle | خطوات الملاكم مع اللكمات | Boxer shuffle with punches | B | L/Q | – | – | – |
| Low-impact cardio | low-impact-skater | خطوة المتزلج دون قفز | Low-impact skater | B | L/Q | – | knee | – |
| Low-impact cardio | standing-knee-to-elbow | الركبة إلى المرفق واقفاً | Standing knee-to-elbow | B | L/Q | – | – | prog mountain-climber |
| High-impact cardio | half-burpee | نصف بيربي | Half burpee (no jump, no push-up) | I | L/M | – | wrist, knee | prog burpee |
| High-impact cardio | burpee | بيربي | Burpee | A | H/L | – | wrist, knee | reg half-burpee |
| High-impact cardio | jump-squat | سكوات بالقفز | Jump squat | I | H/L | – | knee, ankle | reg bodyweight-squat |
| Household | farmer-carry | حمل القوارير مشياً | Farmer carry (water bottles or bags) | B | N/Q | – | – | – |

### 3.3 New with equipment (2)

| Slug | العربية | English | Level | Equipment | Notes |
|---|---|---|---|---|---|
| band-pull-apart | فتح المطاط للخلف | Band pull-apart | B | resistance_band | cheapest horizontal pull; 1:1 balance for push-up days |
| banded-lateral-walk | المشي الجانبي بالمطاط | Banded lateral walk | B | resistance_band (mini band) | glute medius; per side |

Totals: 30 kept + 48 + 2 = **80**; equipment-free 19 + 48 = **67** (target ≥ 65).

### 3.4 Per-exercise content each entry needs

- `ar` and `en` name, summary, 3-5 steps, 2-4 cues, one breathing cue, 2-3 common mistakes and up to
  five Gulf-gym search aliases ("بيرد دوق", "لانجز", "ديد بق") (RFC-0001 §F).
- A one-line pain rule shown by the player for every exercise ("ألم حاد في المفصل؟ توقف واختر
  البديل") rather than repeated in every entry.
- Tags and relations above; `pregnancy_safe` stays `null` until the physiotherapist decides.
- Media per audit §4.2 and RFC-0001 §E: a 4-8 s seamless loop, a poster and a thumbnail, male and
  female model, consistent camera, no automatic mirroring in RTL.
- Gendered Arabic imperatives (audit §2.4 #1) wait for the D-022 decision; until then new copy
  prefers neutral verbal-noun phrasing where it reads naturally ("الوقوف والقدمان بعرض الكتفين").

## 4. Launch programme catalog

Shared structure: every session is warm-up (RAMP, 3-5 min) → main block(s) → cool-down (3-5 min),
with the duration options of rule 6 and the no-jump variant of rule 7. Levels are separate
programme releases of one programme identity where a programme has levels.

*Schedule note.* A programme release has whole weeks and exactly `sessions_per_week` days in
each. A "30-day" challenge therefore ships as **30 training days = 5 weeks × 6 days** (one full rest
day a week, active-recovery days counted as sessions). Whether the title says "30 يوماً" or
"30 يوم تدريب" is a copy decision for the owner; calendar-exact 30 days would need a schema change.

### 4.1 تحدي 30 يوماً: الجسم كامل — 30-day full-body challenge (3 levels)

- **For:** everyone, no equipment. **Schedule:** 5 weeks × 6 days; every 4th session is active
  recovery (mobility flow + walk-in-place, 12 min). **Tests:** sessions 1, 15 and 30 (max push-ups
  on the level's push variant, longest plank, sit-to-stand in 30 s).
- **Main block:** circuit of squat pattern, push, hinge, pull, core, one cardio item.
  - Beginner: chair-squat, wall/incline push-up, glute-bridge, prone-y-t-w, knee-plank,
    march-in-place or step-jack; 40 s work / 20 s rest.
  - Intermediate: bodyweight-squat, knee/full push-up, single-leg-glute-bridge,
    reverse-snow-angel, plank, standing-knee-to-elbow; 40/20.
  - Advanced: split-squat, push-up/diamond, single-leg-rdl, towel-door-row, plank-shoulder-taps,
    half-burpee → burpee; 45/15.
- **Cycle:** sessions 1-6 learn; 7-12 + one round; 13-18 shorter rest; 19-24 next ladder step;
  25-29 deload (−1 round) building to the test on 30.
- **Durations:** 2 / 3 / 4 rounds ≈ 12 / 18 / 24 min with warm-up and cool-down.
- **No-jump:** step-jack, march, half-burpee replace their high-impact parents.

### 4.2 تحدي 30 يوماً: البطن والجذع — 30-day core

- **For:** the top Arabic search ("تمارين البطن"). Description says plainly that core training
  does not burn belly fat on its own and pairs with the full-body challenge for fat loss.
- **Schedule:** 5 weeks × 6 days, 7-15 min. **Balance per week:** anti-extension (plank family,
  dead bug), anti-lateral-flexion (side plank family, farmer-carry), anti-rotation (bird dog,
  shoulder taps), flexion/rotation (reverse crunch, bicycle crunch) in equal sets; hip-flexor and
  sphinx stretches every cool-down.
- **Progression:** hold time +5 s per week to a cap of 45 s, then the next ladder step; reps
  8-12 → progression. **Tests:** sessions 1/15/30 longest plank and side plank per side.
- **Durations:** 1 / 2 / 3 rounds ≈ 7 / 11 / 15 min. **No-jump:** inherently (no high-impact item).
- **Physio check:** reverse crunch and bicycle crunch for lower-back and neck load.

### 4.3 28 يوماً: الأرداف والساقين بلا قفز — 28-day glutes and legs, no jumping

- **For:** women especially; quiet, apartment-friendly. **Schedule:** 4 weeks × 4 days (28 days).
- **Sessions:** A hinge + abductors (glute-bridge → single-leg, hip-thrust on the sofa,
  clamshell, side-lying-leg-raise, banded-lateral-walk optional); B squat/lunge (sumo-squat,
  split-squat → bulgarian, reverse-lunge, wall-sit); C glute-medius circuit (fire-hydrant,
  donkey-kick, lateral-lunge, step-up on a stair); D mobility + light circuit.
- **Pull balance:** each session adds 2 sets of prone-y-t-w or reverse-snow-angel, so the
  programme is not lower-body only.
- **Cycle:** rule 3; W4 test = max glute bridges in 60 s and wall-sit time. **Durations:** rounds
  2 / 3 / 4. **Impact:** every item `impact ≠ high` by construction.

### 4.4 تحدي الضغط: من 0 إلى 20 — push-up 0→20

- **For:** men especially; placement from the ONB-06 push-up question or a session-1 test.
- **Schedule:** 6 weeks × 3 days. **Ladder:** wall-push-up → incline-push-up (counter) →
  knee-push-up → push-up; move up a step when 3 × 12 is reached at RPE ≤ 8.
- **Every session:** 3-5 sets of the current step (rep target from the last test), one set of the
  step above to failure-minus-two, then equal pull sets (prone-y-t-w, reverse-snow-angel,
  towel-door-row) and plank. **Tests:** W1D1, W3D3, W6D3 (max reps of a full push-up, or of the
  highest step reached).
- **Cycle:** two three-week blocks; week 3 of each is lighter (rule 3 adapted). **Durations:** sets
  only change (short 3 / standard 4 / long 5).

### 4.5 حرق منخفض الصدمة للمبتدئ — low-impact beginner burn

- **For:** higher body weight, knee pain, apartments. **Schedule:** 4 weeks × 3 days.
- **Content:** only `impact ∈ {none, low}` and `noise = quiet`: march, step-jack, boxer-shuffle,
  low-impact-skater, standing-knee-to-elbow, chair-squat, wall-push-up, glute-bridge,
  prone-y-t-w, farmer-carry. Intervals 30 s on / 30 s off in W1 → 40/20 in W3.
- **Joint rule:** no item with a `knee` load at a level above beginner; physio reviews the whole
  programme. **Test:** W1/W4 sit-to-stand in 30 s and minutes of continuous marching at RPE 6.
- **Durations:** rounds 2 / 3 / 4.

### 4.6 7 دقائق يومياً — 7-minute daily

- **For:** habit building; replaces `home-start`. **Schedule:** 4 weeks × 7 days, repeatable.
- **Session:** 60 s raise-and-mobilise (the stated exception to rule 1), 5 min of 30 s work /
  10 s transition rotating squat, push, hinge, pull, core, cardio, then 60 s breathing and one
  stretch. Seven different daily sessions; week 2 swaps to the next ladder step, week 3 to 40/10,
  week 4 back to week-1 intensity.
- **Durations:** single option by design (that is the product). **No-jump:** rule 7 swaps.

### 4.7 ظهر ومرونة للمكتب — desk back and mobility

- **For:** office workers. **Schedule:** 4 weeks × 5 days (weekdays), 10 min.
- **Content:** neck-tilts, cat-cow, torso-twist, doorway-chest-stretch, sphinx-stretch,
  kneeling-hip-flexor-stretch, figure-four-glute-stretch, prone-y-t-w, reverse-snow-angel,
  hip-hinge-drill, diaphragmatic-breathing. Pull/retraction work counts double against
  the pressing posture; no push work at all.
- **Progression:** longer holds and Y-T-W sets; W4 lighter. **Physio:** reviews the whole
  programme; copy never promises to cure back pain and says to see a clinician for pain that
  persists or radiates.

### 4.8 قوة بالدمبل والمطاط — dumbbell and band strength (8 weeks)

- **For:** intermediates with a pair of dumbbells and a band. **Schedule:** 8 weeks × 3 days
  (full body A/B/C), two four-week cycles.
- **Volume:** at least 10 hard sets per major muscle per week by week 3; push:pull 1:1 (rows and
  band pull-aparts against presses and push-ups). Every item 8-12 reps at RPE 7-8 with the load
  rule "pick a weight you could lift 12 times and stop at 10; when every set reaches 12 at RPE ≤ 8,
  go heavier."
- **Cycle:** rule 3 twice; week 4 deload and rep-max test (goblet squat, row) by RPE, week 8 the
  same test to show progress. **Durations:** sets 2 / 3 / 4 per item. No bench or chair is
  required anywhere.

### 4.9 (P1) برنامج رمضان — Ramadan programme

- **For:** the Saudi market's own season. **Schedule:** 4 weeks × 4 days, 15-20 min, intended
  after iftar (time guidance in copy only; notifications stay deferred under D-012/D-021).
- **Intensity:** RPE ≤ 7, no high-impact items by default, longer rests; every session opens with
  a hydration note and ends with breathing and stretches. **Content:** full-body circuits from
  the low-impact and strength families; the last ten days lighter still.
- **Physio/medical copy:** advise people with diabetes or blood-pressure conditions to check with
  their doctor before training while fasting.

## 5. Delivery phases and acceptance

| Phase | Lane | What | Done when |
|---|---|---|---|
| 0 | owner | Appoint the coach and the physiotherapist; accept or amend RFC-0001; decide the duration-options mechanism (rule 6) and the "30 days" copy; record the D-010 amendment | named reviewers; RFC-0001 `Accepted` |
| 1 | backend | Implement RFC-0001 (migrations, RLS, guards, import, pgTAP, contracts) | dev reset green; advisors clean; contracts bumped |
| 2 | backend/content | Author the 50 new exercises in v2 format and backfill tags/relations for the 30 | v2 check green; 80 entries; ≥ 65 equipment-free; every entry has tags, ≥ 1 relation, parity in both locales |
| 3 | backend/content | Author programmes 4.1-4.8 (4.9 in P1) | every session passes the measurable rules of §2 in the v2 check |
| 4 | coach + physio | Review everything; corrections loop with the content session | signed provenance on every release |
| 5 | media (SF4/SF4i) | Film or animate per audit §4.2 from the signed list only | assets uploaded with rights references |
| 6 | frontend/integration | Filters, typed substitution sheet, switch-sides, RPE, video player, model-variant setting | device-verified in Arabic RTL and English LTR |

Measurable checks for phases 2-3 (to implement in the v2 content tools): warm-up ≥ 180 s and
cool-down ≥ 180 s derived duration except where a programme declares the exception; no warm-up
item that is a static hold (plank family, wall sit, superman hold) and no cool-down item outside the
warm-up/cool-down groups;
weekly push sets equal pull sets ± 20 %; every `impact = high` item has a non-high swap; week 4
volume ≤ 70 % of week 3; every one-sided item `per_side = true`.
