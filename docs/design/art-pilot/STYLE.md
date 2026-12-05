# AZM exercise illustration style (ART1 pilot)

Status: **pilot for the owner's decision (D-046)**. Not approved for production. A coach must review
every pose before any production use (MEDIA_SPEC §9). This page is the style guide; the files are in
`frontend/assets/exercise_media/pilot/` and the side-by-side page is [`preview.html`](preview.html).

## 1. What this is, and what it is not

- **Hand-authored vector illustration.** Every shape is a vector path written by hand in a body
  segment's local frame. Every pose is a hand-written function of the loop phase: world angles, joint
  positions and two-bone IK for planted hands and feet
  ([`tool/build_pilot.py`](tool/build_pilot.py)). The script samples those poses and writes the
  files. It does not trace, import or generate images.
- **Not AI video.** MEDIA_SPEC D-003 forbids AI-generated video of the movement. These are
  keyframes interpolated by the SVG player (SMIL), like a flip-book of hand-set poses.
- **Nothing copied from the reference pack.** The 1.8.0 screens (`p029`, `p097`, `p139`) were used
  only for the slot size, the framing and the "clean, flat, friendly" feel. The AZM figure has its
  own proportions, head, clothing, palette and rig.
- **Not the production format.** MEDIA_SPEC §2 asks for MP4 loops and WebP posters. An SVG loop
  can be rendered to MP4 frame by frame later; see §9.

## 2. The character

One neutral athletic adult, drawn flat with no outlines. There are no facial features: a calm
profile with nose and chin, so no expression or ethnicity is forced. The same skeleton is used for both
variants, so the motion is identical between them (MEDIA_SPEC §4 "التطابق").

| Proportion (scale 1, px) | Value | Note |
|---|---|---|
| Standing height | 388 | ≈ 7.5 heads; 76 % of the 512 canvas |
| Head radius | 24 | |
| Neck | 16 | |
| Pelvis → lumbar / lumbar → shoulder | 50 / 70 | Two trunk segments, so a crunch can curl the upper back only |
| Upper arm / forearm / hand | 74 / 66 / 22 | Fingertips reach mid-thigh |
| Thigh / shin | 98 / 94 | |
| Ankle above sole / ankle → ball of foot | 12 / 44 | |

### Variants

| | `male` | `female` |
|---|---|---|
| Top | Loose T-shirt, short sleeves, cyan `#1FA2B0` | Loose **tunic covering the hips** with **long sleeves**, terracotta `#D8764D` |
| Legs | Loose shorts to just below the knee, navy `#1B3A45` | **Loose full-length trousers**, navy `#1B3A45` |
| Head | Short dark hair `#2A1E19` | **Sports hijab** `#2C4A57` (default) |
| Build | Torso depth ×1.15, hips ×1.10 | Torso depth ×1.06, hips ×1.18 |
| Shoes | Plain grey trainer `#6E7787`, sole `#2E333B`, no brand | Same |

**Head-covering variant:** the female figure without a head covering is a head-layer swap only (no
re-animation). It is shown in [`head-variants.svg`](head-variants.svg) and is **not** produced as
loops. MEDIA_SPEC §4 makes the hijab the P0 default; a no-hijab female variant needs an RFC-0001
change (owner open decision there).

**Conflict recorded:** the ART1 brief said "long leggings" and "optional head covering". MEDIA_SPEC §4
(accepted product doc, higher in the AGENTS.md source order) asks for loose full-length trousers, a
hip-covering tunic, no tight leggings alone, and the hijab by default. The pilot follows MEDIA_SPEC.

## 3. Palette

| Role | Near side | Far side | Source |
|---|---|---|---|
| Skin | `#C68A62` | `#A9714D` | AZM (warm medium tone; one tone for the pilot) |
| Male T-shirt | `#1FA2B0` | `#17818C` | 1.8.0 cyan `#65CFD7` deepened, so it reads on white and on the blue rest screen |
| Female tunic | `#D8764D` | `#B85F3A` | AZM DS1 terracotta `graphic` `#D8764D` |
| Trousers / shorts | `#1B3A45` | `#102830` | AZM navy `#0F3138` (MEDIA_SPEC §4) lifted a step |
| Hijab | `#2C4A57` | `#223A45` | Navy family |
| Hair | `#2A1E19` | — | |
| Shoes / sole | `#6E7787` / `#2E333B` | `#565E6B` | Grey from the 1.8.0 chip text `#5E6776` |
| Floor line, contact shadow | `#0A0A0C` at 10 % / 14 % | — | AZM `ink` |
| Mat (floor exercises) | `#E9DCC6`, edge `#D9C8AB` | — | Sand/cream mat (MEDIA_SPEC §4) |

- **Depth:** the far arm and the far leg use the darker shade; the near limbs are drawn in front.
- **Sleeve edge:** a sleeve in the same colour as the top gets a 2.5 px edge in the far shade, so the arm
  reads against the trunk. This is the only line in the style.
- **Backgrounds:** the SVGs are transparent. They are checked on the player's white media well
  (`mediaWell #FAFAFA`) and on the rest screen gradient (`#0074FF → #004BFF`); see `preview.html`.
- **No text, arrows, logos or brands** in any frame (MEDIA_SPEC §2.1, §3.1).

## 4. Camera, floor and canvas

- **Canvas:** 1:1, `viewBox="0 0 512 512"`, 8 % safe margin (41 px) on every side. The figure fills
  70–80 % of the height when standing (MEDIA_SPEC §2.1).
- **Orientation (MEDIA_SPEC §3.1):** in side views the camera sees the model's **right side**, so the
  figure faces **frame right**; the near limbs are the right limbs. Nothing is mirrored for RTL.
- **Floor:** standing exercises put the floor line at y = 448; floor exercises put the mat top at y = 400,
  so the figure sits nearer the middle of the frame. A soft contact shadow follows what touches the floor.
  In the jumping jack it shrinks and fades while the figure is in the air.
- **Scale per camera:** standing side view 1.0; floor exercises 0.9 (the whole body length must fit);
  front view of the jumping jack 0.84 (arms overhead must stay inside the safe margin).

| Exercise | Slug | Camera (MEDIA_SPEC §3 / SHOT_LIST) | Floor | Loop |
|---|---|---|---|---|
| Bodyweight squat | `bodyweight-squat` | Side 90°, hip height | Line | 2.0 s, 1 rep |
| Push-up | `push-up` | Low side 90° | Mat | 2.0 s, 1 rep |
| Forearm plank | `plank` | Low side 90° | Mat | 4.0 s, 1 breath (hold) |
| Forward lunge | `forward-lunge` | Side 90°, right leg forward | Line | 2.4 s, 1 rep |
| Jumping jack | `jumping-jack` | Front 0°, chest height | Line | 1.2 s, 1 rep |
| Crunch | `crunch` (provisional, see §8) | Low side 90°, head left | Mat | 2.0 s, 1 rep |

**Tempo:** the brief asked for about 2 s per rep. MEDIA_SPEC §2.1 asks for the real tempo with no
speed-up, so the jumping jack runs at 1.2 s, the lunge at 2.4 s (the step takes time), and the plank
is a 4 s breathing hold. Every loop starts and ends on the start position (frame 0 = poster).

## 5. Motion and easing

- Each loop is 24 evenly spaced samples of the pose function, interpolated linearly by SMIL
  `animateTransform` (translate + rotate per body segment). The pose functions are eased with a cosine
  curve, so the motion slows at the top and the bottom of each rep.
- Planted contacts stay planted: feet in the squat, toes and hands in the push-up, elbows and toes in
  the plank, the back toe in the lunge, the hips and feet in the crunch.
- The plank's breathing is a 5 % chest-depth swell, as MEDIA_SPEC §2.1 asks for holds.
- The poster is frame 0 of the loop (MEDIA_SPEC §2.2).
- A static renderer that ignores SMIL (including `flutter_svg`) shows frame 0, which is the poster.

## 6. Joint angles for the coach

Angles are in degrees, for the near (right) side, measured from the files by
`python3 docs/design/art-pilot/tool/build_pilot.py --angles`. 0 means a straight joint. "Intended" is
the cue the pose was built to. The coach marks each row ✓ or ✗ with a correction.

### Bodyweight squat (`bodyweight-squat`)

| Joint | Top | Mid | Bottom | Intended at the bottom | Coach |
|---|---|---|---|---|---|
| Knee flexion | 1 | 54 | 110 | ~110; thigh about 15° above parallel | |
| Hip flexion | 0 | 57 | 113 | ~110 | |
| Ankle dorsiflexion | −1 | 17 | 35 | ~35; heels stay down | |
| Trunk from vertical | 0 | 19 | 38 | Parallel to the shin (shin 35°) | |
| Spine curl (lumbar vs thoracic) | 1 | 2 | 4 | ≤ 5: neutral spine | |
| Head vs trunk | 2 | 7 | 12 | Gaze slightly forward and down, no neck crank | |
| Shoulder flexion (arms reach forward) | 6 | 63 | 132 | Arms forward as a counterweight | |

The knees track over the toes in the side view. The frontal knee-tracking check (no knee valgus) needs
the P1 front angle (MEDIA_SHOT_LIST).

### Push-up (`push-up`)

| Joint | Top | Mid | Bottom | Intended | Coach |
|---|---|---|---|---|---|
| Body line (ankle–hip vs hip–shoulder) | 0 | 0 | 0 | 0: one straight line, no hip sag or pike | |
| Elbow flexion | 13 | 85 | 120 | Soft lock at the top; ~120 at full depth, chest about a fist above the floor | |
| Shoulder flexion (arm vs trunk) | 66 | 32 | 12 | Hands under the shoulders at the top | |
| Head vs trunk | 4 | 4 | 4 | Neutral, head does not lead | |
| Ankle | 6 | 6 | 6 | On the balls of the feet | |

The elbows at about 45° from the trunk (MEDIA_SHOT_LIST cue) are an abduction angle, which cannot be
seen in a side view. In the side view the elbows travel back toward the feet.

### Forearm plank (`plank`)

| Joint | Exhale | Inhale | Intended | Coach |
|---|---|---|---|---|
| Body line (ankle–hip vs hip–shoulder) | 0 | 0 | 0: straight, hips neither high nor low | |
| Elbow flexion | 88 | 88 | ~90, forearm flat | |
| Shoulder over elbow (upper arm vs trunk) | 85 | 85 | ~85–90: shoulder stacked over the elbow | |
| Head vs trunk | 3 | 3 | Neutral | |
| Chest depth | 1.00 | 1.05 | Visible breathing, no breath-hold | |

### Forward lunge (`forward-lunge`, right leg forward)

| Joint | Stand | Step | Bottom | Intended at the bottom | Coach |
|---|---|---|---|---|---|
| Front knee flexion | 6 | 66 | 84 | ~90 | |
| Front hip flexion | 3 | 49 | 85 | ~90, thigh about parallel to the floor | |
| Front ankle dorsiflexion | 4 | 32 | 2 | Shin near vertical, knee over the ankle, not past the toes | |
| Back knee flexion | 6 | 65 | 112 | ~90–110; knee hovers about 5 cm above the floor | |
| Trunk from vertical | 0 | 1 | 3 | Upright, no forward fall | |

The stride is about 0.85 m at the model's scale. The back foot stays planted and rolls onto the ball.

### Jumping jack (`jumping-jack`, front view)

| Joint | Closed (landing) | Air | Open (landing) | Intended | Coach |
|---|---|---|---|---|---|
| Knee flexion | 18 | 4 | 18 | Soft knees on every landing, never locked | |
| Hip abduction | 10 | 12 | 29 | Feet land a little wider than the shoulders | |
| Shoulder abduction | 12 | 90 | 168 | Arms meet overhead with soft elbows | |
| Elbow flexion | 4 | 7 | 18 | | |
| Knee direction | — | — | — | Knees bend outward over the toes, never inward | |
| Feet off the floor | 0 | ~16 px (~7 cm) | 0 | Small hop, landing on the balls of the feet | |

### Crunch (`crunch`, supine, head left)

| Joint | Down | Up | Intended | Coach |
|---|---|---|---|---|
| Spine curl (lumbar vs thoracic) | 0 | 32 | Shoulder blades clear the floor (~30°); the lower back stays down | |
| Knee flexion | 96 | 96 | ~90, feet flat | |
| Hip flexion | 40 | 59 | Pelvis does not move, so the hip angle changes only with the trunk | |
| Head vs trunk | 4 | 14 | Chin about a fist from the chest; no neck pull | |
| Arms | along the floor | reach toward the knees | Arms reach; hands never pull the head | |

## 7. Consistency rules

1. One skeleton, one set of segment lengths, one palette, one light direction (flat, no lighting).
2. Same camera per movement pattern (MEDIA_SPEC §3); side views face frame right; never mirror.
3. The far limbs are darker, the near limbs are drawn last. The trunk is always between them.
4. Planted contacts never slide; the rig check (`check_rig`) fails the build if a limb stretches.
5. The figure stays inside the 41 px safe margin through the whole loop.
6. Loops start and end on the start position; the poster equals frame 0.
7. No text, arrows, numbers, logos or brands in any file. No raster images, no fonts, no external references.
8. Every file is ≤ 60 KB (largest today: about 15 KB); the pilot folder is about 350 KB.
9. Every new pose gets an angle table and a coach sign-off before it is used in the app.

## 8. Files

| Pattern | Count | Meaning |
|---|---|---|
| `pilot_<stem>_<variant>_key<N>_<label>.svg` | 2–3 per exercise and variant | Static keyframes (e.g. top, mid, bottom) |
| `pilot_<stem>_<variant>_loop.svg` | 1 per exercise and variant | Animated SMIL loop |
| `pilot_<stem>_<variant>_poster.svg` | 1 per exercise and variant | Frame 0, the start position |

Stems: `bodyweight_squat`, `push_up`, `plank`, `forward_lunge`, `jumping_jack`, `crunch`, following the
`placeholder_*` naming. **`crunch` has no slug** in the launch catalog (`backend/content/exercise-catalog.v1.json`)
or in CONTENT_PLAN_V2's 80. The nearest ones are `reverse-crunch` and `bicycle-crunch` (P1). The name is
provisional until the content owner adds `crunch` or chooses one of those.

Regenerate everything with `python3 docs/design/art-pilot/tool/build_pilot.py` from the repository root
(Python 3 standard library only). Do not edit the SVGs by hand; change the poses or shapes in the script.

## 9. Use in the app (for SF4i, not done here)

- `flutter_svg` parses every pilot file (`frontend/test/features/workout/exercise_media_pilot_test.dart`)
  but **ignores SMIL** (`unhandled element <animateTransform/>`). It draws frame 0, so posters and
  keyframes work as they are, but the loops do not animate in the app.
- The options for SF4i: (a) render each loop to MP4/WebP in a headless browser, which meets MEDIA_SPEC §2
  as it stands; (b) export the sampled joint transforms as data and tween them in Flutter
  (`CustomPainter`), which gives the smallest files; (c) port the rig to Rive or Lottie.
