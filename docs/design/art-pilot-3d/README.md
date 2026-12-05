# AZM 3D exercise media: ART2 pilot, ART3 rig extension, ART4 look and cloth

Status: **D-060 chose this style (3D, ART2's method).** ART3 extended the rig to the library's hard kinds of
movement; **ART4 finishes the look before any batch** (simulated tunic cloth, flatter shading, clean hems, a closed
grip, a darker mat, key-pose framing) and re-renders all seven pilot moves as revision `v02`. Nothing here is
production media: a coach must sign every pose (MEDIA_SPEC §9), and nothing is wired into the app or `pubspec.yaml`.

Open [`preview.html`](preview.html) to watch every loop next to the closest reference capture. Licences
and asset hashes: [`LICENSES.md`](LICENSES.md). ART1's style guide and coach tables:
[`../art-pilot/STYLE.md`](../art-pilot/STYLE.md).

## A. ART4 look and cloth (this session)

All seven pilot moves re-rendered as revision **`v02`**, male and female (14 loops). Cycles CPU, 32 samples with
OpenImageDenoise, 720×720, 4 CPU cores (cloud container, Intel Xeon 2.3 GHz), Blender 5.2.3. The container
restarted twice during the session and came back on a faster host: the lunge and curl rendered at about 9.5 s/frame
(ART3's lunge was 10.4 s on the same settings), the other five at about 6 s/frame. Compare costs within a host only.

| Exercise | Frames / variant | Render s/frame (m / f) | MP4 (m / f) | Poster WebP / JPEG / thumb (m, KB) | Figure height, frame 0 (m / f) | Framing limited by | Cloth goal | Cloth bake | Cloth seam before blend (mean / max) | Loop seam vs step (m / f) |
|---|---|---|---|---|---|---|---|---|---|---|
| `bodyweight-squat` | 60 | 5.74 / 6.02 | 120 / 114 KB | 3.2 / 7.2 / 1.8 | 65 / 60 % | — (65 %) | 0.5 | 19.7 s | 0.7 / 18 mm | 0.38 vs 1.00 / 0.28 vs 0.78 |
| `push-up` | 60 | 6.61 / 6.16 | 134 / 109 KB | 4.6 / 10.3 / 2.2 | 37 / 32 % | width | 0.3 | 11.1 s | 0.0 / 0 mm | 0.39 vs 0.85 / 0.34 vs 0.61 |
| `dead-bug` | 120 | 5.85 / 5.87 | 107 / 111 KB | 3.6 / 8.8 / 1.6 | 34 / 30 % | width | 0.08 | 59.6 s | 2.2 / 48 mm | 0.27 vs 0.73 / 0.28 vs 0.64 |
| `reverse-lunge` | 75 | 9.45 / 9.51 | 139 / 139 KB | 3.1 / 7.1 / 1.8 | 65 / 60 % | — (65 %) | 0.3 | 22.7 s | 0.3 / 3 mm | 0.27 vs 1.01 / 0.23 vs 0.86 |
| `resistance-band-lateral-raise` | 66 | 6.96 / 6.77 | 132 / 120 KB | 4.5 / 9.9 / 2.6 | 65 / 60 % | — (65 %) | 0.3 | 7.8 s | 0.0 / 0 mm | 0.36 vs 0.62 / 0.30 vs 0.48 |
| `kneeling-hip-flexor-stretch` | 120 | 6.07 / 5.99 | 82 / 90 KB | 5.3 / 11.8 / 2.5 | 68 / 64 % | — (65 %) | 0.3 | 27.8 s | 1.4 / 33 mm | 0.36 vs 0.09 / 0.38 vs 0.12 |
| `dumbbell-biceps-curl` | 72 | 9.83 / 9.13 | 108 / 104 KB | 3.9 / 8.2 / 2.3 | 65 / 60 % | — (65 %) | 0.3 | 8.4 s | 0.0 / 0 mm | 0.23 vs 0.49 / 0.19 vs 0.37 |
| **Total** | **1,146 frames** | **7.0 mean** | **1,649,460 B, 115 KB mean** | | | | | | | |

- **Render time:** 2.23 h of rendering for 1,146 frames. Scene build and pose bake 3.5–5.6 s; the cloth bake (female
  only) 8–60 s per exercise, under 2 % of the render time.
- **Library estimate (RFC-0011), CPU:** 160 loops × about 91 frames × 6–9.5 s ≈ **24–39 h** on one 4-core container.
  The GPU number is **not measured** (no GPU here): `source/benchmark.py --device gpu` measures it on the owner's
  RTX 2060 (§2), with the owner's approval.
- **Figure height** is the alpha bounding box of frame 0 (the soft shadow excluded). Both variants share one camera, so
  the shorter female figure fills about 5 points less than the male.
- **Cloth seam:** the simulated cloth's jump between the first rendered frame and the frame the loop wraps to, before
  `cloth.py` eases the last 12 frames into the previous period; after it the rendered seam is 0 by construction, and
  every encoded seam is below the frame step except the stretch (0.36 vs 0.09, the GOP keyframe at frame 0, as in
  ART3: the rendered frames wrap 119→0 at 0.024 (male) and 0.074 (female), equal to the 0→1 steps 0.024 and 0.067).
- Every MP4: H.264 High, level 4.0, yuv420p, BT.709 limited, 30/1, GOP 60, no audio, faststart; background ΔE00
  0.98; poster vs frame 0 MAD 2.1–2.2 (the same uniform limited-range offset as ART3).

### A.1 What changed

| Item | ART3 | ART4 |
|---|---|---|
| Tunic | skinned rigid shell: a lump over the belly when the hips flex past 90°, a stiff bell in the lunge | **simulated cloth** (`cloth.py`): waistband pinned to the body, a soft goal toward the skinned shape below (30 %; 8 % lying, 50 % squat), trousers, shoes, mat and floor as colliders; three periods baked, the last rendered, the last 12 frames eased into the previous period so the loop wraps exactly |
| Tunic top / skirt join | step between the snug top and the wider skirt | the top flares 1.8 cm from the waist to the hips; the skirt waistband tucks under it |
| Shading | Principled BSDF, soft gradient, slightly plastic | 90 % Toon diffuse (size 0.55, smooth 0.12) mixed into the Principled; key 380 W at 2.4 m, fill 55 W, rim 320 W |
| Hems | zig-zag along the mesh faces (sleeves, neckline, trousers, hijab opening) | Taubin-smoothed along each open edge, sliding on the surface only; trainer sole line levelled |
| Grip | uniform 62–64° curl, loose on the handle | `fist`: MCP 72°, PIP 96°, DIP 58°, thumb across; handle 0.86 along the hand, 21 mm off the palm |
| Mat | `#CDB590`, rendered almost white (255, 255, 215) | base `#8A6A43`, renders as warm sand (about 236, 189, 138) |
| Framing | whole motion envelope inside the 8 % margin (dead bug 20 % of the height) | **key pose (frame 0) at 65 % of the height**, envelope inside the 8 % margin, lens shift to centre |
| Device | CPU only | `--device cpu|gpu` (OptiX → CUDA → HIP/Metal/oneAPI; no silent CPU fallback); `benchmark.py` |
| Revision | `v01` | `v02`; v01 files of these 14 loops removed (Git history keeps them) |

### A.2 Framing: why floor moves stay below 60 %

The coordinator's recommendation (pending the owner) is that the body fills 60–70 % of the frame height in every
move. ART4 frames the key pose at 65 %, which standing and kneeling moves reach (60–68 % measured). **Lying and plank
moves cannot reach it in a 1:1 frame without cropping the body:** the push-up's start pose is about 0.65 m high and
1.7 m long, and the dead bug's extended reach is about 2.2 m long, so a frame tall enough for 65 % is far narrower
than the figure. Their camera backs off until the motion just fits the 8 % safe margin: **37 % (push-up) and 34 %
(dead bug)** of the height, up from ART3's 20 % for the dead bug, and close to the reference's own lying crunch,
which fills about 34 % of its player's height (p139). Options for the owner if 60 % is required for floor moves: a
4:5 or 16:9 crop for floor moves only (MEDIA_SPEC §2.1 says 1:1), a camera raised about 12° as the reference's crunch
appears to be (MEDIA_SPEC §3 says low), or letting extended limbs cross the safe margin.

MEDIA_SPEC §3 also says "the same distance for every pose"; key-pose framing changes the distance per exercise
(2.8–3.9 m here). This conflict is recorded in §11 (ART4-D03).

## 0. ART3 cost for RFC-0011 (measured in ART3; kept for comparison)

Cycles CPU, 32 samples with OpenImageDenoise, 720×720, 4 CPU cores (cloud container), Blender 5.2.3.

| Exercise | Unique frames / variant | Render s/frame (male / female) | Wall time, both variants | MP4 male / female | Poster WebP / JPEG / thumbnail (male) |
|---|---|---|---|---|---|
| `dead-bug` | 120 (loop 4.0 s) | 9.95 / 10.0 | 40 min | 78 / 74 KB | 3.0 / 7.1 / 1.4 KB |
| `reverse-lunge` | 75 (loop 5.0 s) | 10.42 / 10.08 | 26 min | 129 / 113 KB | 3.0 / 7.0 / 1.6 KB |
| `resistance-band-lateral-raise` | 66 (loop 4.4 s) | 11.71 / 11.53 | 26 min | 137 / 119 KB | 4.4 / 9.6 / 2.2 KB |
| `kneeling-hip-flexor-stretch` | 120 (loop 4.0 s) | 10.15 / 9.77 | 40 min | 70 / 62 KB | 4.6 / 10.4 / 2.2 KB |
| `dumbbell-biceps-curl` | 72 (loop 4.8 s) | 10.19 / 10.16 | 25 min | 110 / 100 KB | 3.7 / 8.0 / 2.0 KB |
| **Total** | **906 frames** | **10.3 average** | **2.63 h** | **991 KB for 10 loops (99 KB mean)** | about 13 KB per loop for all three |

- **Per frame:** 9.8–11.7 s (mean 10.3 s; ART2 measured 12.2–13.0 s on the same settings). The lateral raise is the slowest (both arms and two band strands wide in frame); scene build and bake take 3–4 s per exercise.
- **Per exercise (2 variants):** 25–40 min; an alternating move or a 4 s hold needs 120 unique frames per variant, a two-rep move 66–75.
- **Library estimate (RFC-0011):** 80 exercises × 2 variants × about 91 unique frames (this sample's mean) × 10.3 s ≈ **41.5 h** on one 4-core container, about **10.5 h each on 4 parallel sessions**. Not measured: the 1080×1080 master (MEDIA_SPEC §2) is 2.25 × the pixels, so roughly 23 s/frame and about 95 h for the library if every master is rendered; a GPU (not available here) would cut both by an order of magnitude.
- **Files:** MP4s 62–137 KB (target 500–800 KB, hard limit 1 MB: far below, because the background is flat and the loops are short); WebP poster 2.7–4.6 KB, JPEG poster 6.5–10.4 KB, thumbnail 1.3–2.2 KB. About **112 KB per exercise and variant**, so about **18 MB for the 160 loops** with their posters and thumbnails.
- **In Git:** the ART3 sample adds 1.1 MB under `pilot3d/`; `docs/design/art-pilot-3d/` is 8.8 MB in total with `preview.html` (3.6 MB, self-contained) and both `.blend` files.

## 1. What this is

The 1.8.0 reference's exercise media are 3D renders (smooth bodies, soft studio light, a near-white
background). ART2 showed that **code-authored 3D** reaches that family; D-060 chose it. The pipeline:

1. a CC0 MakeHuman base body and its CC0 skeleton and skin weights (fetched by hash, not stored in Git);
2. AZM's body mix, garments, hijab, hair, trainers and materials, built in code (`source/character.py`);
3. poses written as **joint-angle tables**, solved every frame in code (`source/poses.py` for ART2's
   squat and push-up, `source/poses_art3.py` for the rig extension);
4. props built in code (`source/props.py`) and keyed from the solved hands and feet;
5. ART4: the female tunic skirt simulated as cloth and frozen into a seamless loop (`source/cloth.py`);
6. a Cycles render in Blender 5.2.3 (headless `bpy`), on the CPU or (ART4) the GPU, transparent film over a
   shadow-catcher floor (`source/render.py`, `source/scene.py`); `source/benchmark.py` times it;
7. compositing over the exact background, H.264 encoding and checks (`source/encode.py`), and the
   preview (`source/build_preview.py`).

This is keyframe animation authored as numbers, not AI video (D-003 forbids AI-generated video of the
movement). No mesh, texture or pose comes from the design reference or any other library.

## 2. Re-render any exercise

```bash
python3.13 -m venv ~/.venvs/bpy && ~/.venvs/bpy/bin/pip install bpy==5.2.3
```

```bash
AZM_MH_CACHE=~/.cache/azm-art2/makehuman ~/.venvs/bpy/bin/python docs/design/art-pilot-3d/source/render.py --exercise reverse-lunge --out /tmp/art4-render --samples 32 --stills
```

```bash
python3 docs/design/art-pilot-3d/source/encode.py --render /tmp/art4-render && python3 docs/design/art-pilot-3d/source/build_preview.py
```

**GPU (ART4):** add `--device gpu` to `render.py` (Cycles OptiX on an NVIDIA RTX card, CUDA if OptiX is missing;
it stops instead of falling back to the CPU). One-command benchmark, 30 frames of the female reverse lunge at the
delivery settings, prints seconds per frame (Windows: `%USERPROFILE%\.venvs\bpy\Scripts\python`):

```bash
~/.venvs/bpy/bin/python docs/design/art-pilot-3d/source/benchmark.py --device gpu
```

`--device cpu` times the same frames on the CPU for the speed-up. Nothing is written to the repository.

- Render both variants of an exercise in one run (the default `--variants male,female`): the camera
  frames the motion envelope of every variant in the run.
- `render.py --exercise <slug> --angles` prints the measured joint-angle table without rendering
  (grounded poses are baked and grounded first, so heights are above the mat).
- `encode.py` merges its rows into `manifest.csv` and `checks.json`; loops it did not re-encode keep their rows.
- `source/art4_scene.blend` holds both ART4 variants rigged and dressed with the reverse-lunge animation, the
  frozen tunic cloth (absolute shape keys, plays without a cache), lights and camera (packed, compressed); it
  replaces ART3's `art3_scene.blend` (in Git history). `source/art2_scene.blend` is ART2's squat scene, unchanged.
- Flags (ART4): `--no-cloth` skins the tunic rigidly as in ART3; `--framing envelope` restores ART3's whole-motion
  framing; `--fill 0.65` sets the key-pose height.
- A new exercise is one `Art3Exercise` subclass in `poses_art3.py` (a `KEYS` table, timing, a `pose()` that
  plants the contacts, optional `props()`), a camera entry in `render.py` and an entry in `encode.py`.

## 3. The ART3 rig extension

| Capability | Code (`poses_art3.py` unless noted) | Proved by |
|---|---|---|
| Two-bone **leg IK** from the placed hip to an ankle target, knee pole, hinge kept | `leg_ik` | reverse lunge (both legs), kneeling stretch (front leg), standing stances |
| **Planted and pitched feet**: heel rises about the planted ball, toes stay flat | `pitch_foot`, `ankle_for_ball`, `flat_toes` | reverse lunge back foot |
| Narrow, hip-width stance from the splayed rest pose | `stand_legs` | lateral raise, biceps curl |
| **Lying poses**: a pose built in the standing frame turned rigidly onto the floor | `lie_down` | dead bug |
| **Floor-contact pass**: the lowest evaluated vertex of the dressed body rests on the mat | `render.py` `mesh_min_z` | dead bug, kneeling stretch |
| **Kneeling contacts**: knee, shin and top of the foot on the mat; front sole on the same floor | `KneelingHipFlexorStretch` | kneeling stretch |
| **Arm IK to the body** (hands on hips, elbows out and back) | `hands_on_hips`, `waist_half_width` | reverse lunge, kneeling stretch |
| **Hand orientation** for any forearm, twist shared with the forearm | `orient_hand` | every new exercise |
| **Fist grip** frame for props | `grip_frame`, `bone_world` | band, dumbbells |
| **Scapular elevation** that follows the arm | `elevate_clavicles` | lateral raise, breathing |
| **Breathing hold** (MEDIA_SPEC §2.1) | `breath` | kneeling stretch |
| **Alternating sides** in one loop | `DeadBug.half` | dead bug |
| **Front 0° and 45° views** | `render.py` `CAMERAS` | lateral raise (front), biceps curl (45°) |
| **Props**: dumbbell and resistance band, keyed per frame, children of the rig | `props.py` | biceps curl, lateral raise |
| **Mat** sized and placed under the figure | `render.py`, `scene.mat_object` | dead bug, kneeling stretch |
| **ART4: tunic cloth** (pinned waistband, soft goal, trousers/shoes/mat/floor colliders, 3 periods, frozen loop) | `cloth.py` | every female loop |
| **ART4: closed fist** (MCP 72°, PIP 96°, DIP 58°, thumb across) | `fist`, `GRIP_ALONG`, `GRIP_DEPTH` | band, dumbbells |
| **ART4: key-pose framing** (frame 0 at 65 % of the height, envelope inside the 8 % margin, lens shift) | `render.py` `frame_key_pose` | every loop |

Not yet covered (next rig work, see §9): jumps and flight phases, side-lying poses (side plank, clamshell),
quadruped hands-and-knees, chair/step/sofa/wall props, a band that bends around the body, and cloth for the tunic.

## 4. The character

| | `male` | `female` (default) |
|---|---|---|
| Body | MakeHuman male, young; the three ethnic targets at ⅓ each; muscle 0.35, slim 0.25 | female, young; ⅓ each; muscle 0.25, slim 0.2 |
| Top | T-shirt, short sleeves, `#3A97F7` (`AzmPalette.graphic`, RP1b) | Long sleeves and a **hip-covering tunic** in the same blue |
| Legs | Loose shorts to just below the knee, charcoal `#2E3440` | **Loose full-length trousers**, charcoal |
| Head | Short dark hair `#2A1E19` | **Sports hijab** `#2C4A57`, face open |
| Feet | **ART3:** plain trainers, charcoal-grey upper `#59606C`, off-white sole `#ECEAE6`, no marks | same |
| Face | **ART3:** eyes, lips and nostrils softened (5 Laplacian passes) for a simpler, stylised face | same |
| Skin | One warm medium tone `#C68A62` | same |

ART3 changes to the character (they apply to every exercise rendered from now on):

- **Trainers:** the body stands 14 mm higher on a flat sole; the five toes are skinned as one toe box and
  reshaped into a rounded half-ellipse ahead of the ball, so the toes no longer show; the sole is a second
  material and a little wider than the upper. ART2's shoes read as socks.
- **Face:** the face oval inside the hairline/hijab is smoothed; the head outline and nose bridge stay.
ART4 changes (all loops rendered from now on):

- **Look:** every material mixes a Toon diffuse (90 %, size 0.55, smooth 0.12) into the Principled BSDF, so the lit
  side is nearly flat and the terminator is crisp; key 380 W at 2.4 m (was 330 W, 3.2 m), fill 55 W (was 90 W), rim
  320 W (was 200 W). The colours are unchanged.
- **Hems:** every open garment edge (sleeves, neckline, shorts and trouser hems, tunic, hijab face opening, shoe
  collar) is Taubin-smoothed along the edge loop, sliding on the surface only (`straighten_hems`); the trainers'
  sole line is levelled.
- **Tunic:** the skirt is simulated cloth (`cloth.py`, §3); its waistband tucks under the tunic top, and the top flares
  1.8 cm from the waist to the hips so the two read as one garment.
- **Grip:** prop moves close the fists (`fist`); the handle sits deeper in the fingers.

- The `female_uncovered` variant stays in code (MEDIA_SPEC §4: the studio keeps a hair asset) but is
  not rendered: D-060 accepted MEDIA_SPEC over the brief (ART2-D01), so the female default is the hijab.

## 5. Scene

- **Background:** cream **`#F4F0E8`** (MEDIA_SPEC §5 option 1), settled by the coordinator (ART2-D02). The film
  is transparent and every frame is composited over the exact colour, so a switch to the navy option
  `#123B44` is a re-encode, not a re-render.
- **Camera:** 50 mm (36 mm sensor), no camera move, framed on the motion envelope of both variants within the
  8 % safe margin. Side 90° with the camera on the model's right (MEDIA_SPEC §3.1); front 0°; 45° front-right.
  Heights: side low 0.42 m (dead bug, push-up), kneeling 0.65 m, hip 0.95 m (lunge, squat, curl), chest 1.30 m
  (lateral raise).
- **Light:** unchanged from ART2: a large soft key 45° front-right and high (the only, short, soft floor
  shadow), a shadowless fill, a shadowless rim, a dim grey world. The lights are placed relative to the model,
  so the front and 45° views keep the same modelling.
- **Floor:** a shadow catcher (contact shadow only). Mats: plain sand, 8 mm, sized to the figure; ART4 darkens it
  to base colour **`#8A6A43`**, which renders as a warm sand (about RGB 236, 189, 138 under the key; ART3 `#CDB590` rendered almost white, 255, 255, 215).
- **ART4 framing:** the camera keeps the view and lens height above but sets its distance so the key pose (frame 0,
  also the poster) fills **65 %** of the frame height, then backs off only if any frame of the motion would leave
  the 8 % safe margin; a lens shift (no tilt) centres the key pose as far as the envelope allows. Standing and
  kneeling moves reach 65 %; lying and plank moves are limited by their length (see §9).
- **ART4 light:** a brighter, smaller key, a weaker fill and a stronger rim (§4).

## 6. Motion and the five exercises

30 fps; every transition eased with smootherstep; quadratic channels through start, mid and end values;
frame 0 is the start position and the poster; the loop's next frame after the last equals frame 0.

| Exercise | Kind proved | View | Timing | Loop |
|---|---|---|---|---|
| `dead-bug` | lying core, alternating, mat | side 90°, low | per side 0.15 hold, 0.85 out, 0.2 hold, 0.8 back | 4.0 s, both sides (120 unique frames) |
| `reverse-lunge` | per side, split stance, leg IK | side 90°, hip | 0.25 stand, 1.0 down (foot travels back in the first 72 %), 0.15 hold, 1.1 up | 2 × 2.5 s = 5.0 s (75 unique) |
| `resistance-band-lateral-raise` | standing arm move, front view, band | front 0°, chest | 0.15, 0.85 up, 0.2, 1.0 down | 2 × 2.2 s = 4.4 s (66 unique) |
| `kneeling-hip-flexor-stretch` | stretch, kneeling, breathing hold | side 90°, kneeling | one 4.0 s breath | 4.0 s (120 unique) |
| `dumbbell-biceps-curl` | prop in the hand, 45° view | 45° front-right, hip | 0.15, 0.85 up, 0.2, 1.2 down | 2 × 2.4 s = 4.8 s (72 unique) |

Per-side moves show the right side (MEDIA_SPEC §2.1); `side_shown` in `manifest.csv` says which.
Secondary motion: arm lag 0.04 s (lateral raise), ART2's settle and head lag unchanged.

## 7. Joint angles for the coach (ART3; unchanged in ART4)

ART4 changed no joint-angle table: only the fingers of the prop moves (`fist`) and the camera. The rows below
are ART3's measurements and still apply.

Measured from the solved rig by `render.py --angles` (male; female within 3° unless shown). "Table" is the
`KEYS` value the pose is built to; one number changes a pose. The coach marks each row ✓ or ✗ with a
correction. **No pose is approved.** Rows marked "physio" also need the physiotherapist (MEDIA_SHOT_LIST).

### Dead bug (`dead-bug`)

| Joint | Start (tabletop) | Mid | Extended | Table | Coach |
|---|---|---|---|---|---|
| Hip flexion, lowering leg | 93 | 55 | 18 (female 16) | 90 / 52 / 14 | |
| Knee flexion, lowering leg | 89 | 46 | 6 | 90 / 46 / 6 | |
| Shoulder flexion, lowering arm (180 = along the floor) | 93 | 133 | 173 (female 170) | 90 / 130 / 170 | |
| Elbow flexion | 4 | 4 | 4 | 4 | |
| Heel above the mat, lowering leg | 0.50 m | 0.46 m | 0.25 m (female 0.27) | — | |
| Wrist above the mat, lowering arm | 0.63 m | 0.50 m | 0.19 m | — | |
| Trunk to the floor (lower back flat) | 3° | 3° | 3° | rest spine | |
| Head (chin tuck vs trunk) | 6 | 6 | 6 | 6 | |

**For the coach:** the extended heel hovers 25 cm above the mat; many cues ask for a lower leg (just above
the floor). That is `KEYS["hip"]` end value 14 → about 6 for ≈ 12 cm.

### Reverse lunge (`reverse-lunge`) — physio

| Joint | Start | Back foot lands | Bottom | Table | Coach |
|---|---|---|---|---|---|
| Front knee flexion (right, working) | 1 | 80 | 92 | 0 / 48 / 92 | |
| Front shin from vertical (forward) | 0 | 7 | 8 | 0 / 5 / 8 | |
| Front hip flexion | 0 | 81 | 93 | — | |
| Trunk from vertical (forward lean, neutral spine) | 0 | 8 | 9 | 0 / 5 / 9 | |
| Back knee flexion (left) | 1 | 63 | 79 (female 80) | back thigh 8° behind vertical | |
| Back shin from vertical | 0 | 76 | 87 | — | |
| Back heel raised (ankle→ball below horizontal) | 0 | 58 | 62 | 0 / 40 / 62 | |
| Back knee joint above the floor | 0.52 m | 0.23 m | 0.15 m (female 0.13) | "hovers" | |
| Feet apart (front ankle to back ankle, along the floor) | 0 | 0.85 m | 0.85 m (female 0.75) | from the bottom pose | |

Hands rest on the hips; the stance is hip-width (ankles 0.22 m apart side to side). The back leg is never
out of reach once planted (reach margin ≥ 0.11 m).

### Resistance-band lateral raise (`resistance-band-lateral-raise`) — physio

| Joint | Start | Mid | Top | Table | Coach |
|---|---|---|---|---|---|
| Shoulder abduction (scapular plane, 20° forward) | 8 | 39 | 84 | 8 / 46 / 84 | |
| Elbow flexion | 12 | 15 | 16 | 12 / 15 / 16 | |
| Wrist below the shoulder joint | 0.51 m | 0.38 m | 0.05 m (female 0.04) | "not above the shoulder" | |
| Clavicle elevation (upward rotation, not a shrug) | 0 | 3 | 7 | 0 / 3 / 7 | |

Fists hold the band; the band runs from under the outer edge of each shoe to the fist.

### Kneeling hip-flexor stretch (`kneeling-hip-flexor-stretch`) — physio

| Joint | Exhale | Half | Inhale | Table | Coach |
|---|---|---|---|---|---|
| Back hip extension (right thigh forward of vertical) | 16 | 14.5 | 13 | 16 − 3 × breath | |
| Back knee angle (thigh to shin on the mat) | 74 | 76 | 77 | shin flat on the mat | |
| Front knee flexion (left) | 99 | 97 | 95 | front shin vertical at the exhale | |
| Front shin from vertical | 1 | −1 | −2 | 0 | |
| Front hip flexion | 96 | 95 | 93 | — | |
| Trunk from vertical (negative = behind, pelvis tucked) | −2 | −3 | −4 | −2 − 1.2 × breath | |

Breathing: the chest extends 1.5° and the clavicles rise 2.5° on the inhale; the hips ease forward 3° on the exhale.

### Dumbbell biceps curl (`dumbbell-biceps-curl`)

| Joint | Start | Mid | Top | Table | Coach |
|---|---|---|---|---|---|
| Elbow flexion | 10 | 80 | 140 | 10 / 80 / 140 | |
| Shoulder flexion (elbows stay by the sides) | 0 | 3 | 8 | 0 / 3 / 8 | |
| Shoulder abduction | 9 | 9 | 9 | 9 | |
| Palms | forward, 15° in | up | toward the shoulder | supinated throughout | |

Dumbbell about 4 kg (handle 14 cm × Ø 3.2 cm, heads Ø 9 cm), centred in the fist.

## 8. Outputs

| Path | What |
|---|---|
| `frontend/assets/exercise_media/pilot3d/<slug>__<variant>__primary_video__v02.mp4` | 720×720 H.264 loop, MEDIA_SPEC §2.1 (ART4 revision; ART2's `female-uncovered` stays `v01`) |
| `…__poster__v02.webp` and `…__poster__v02.jpg` | 512×512 poster = frame 0, WebP and the JPEG fallback (ART3) |
| `…__thumbnail__v02.webp` | 256×256, frame 0 cropped square on the figure (ART3) |
| `frames/<slug>__<variant>__key*.png` | 360 px keyframes |
| `frames/<slug>__<variant>__three_quarter.png` | 480 px three-quarter still |
| `manifest.csv` | MEDIA_SPEC §8.2 fields per file (`rights_reference` NONE: pilot; coach and physio PENDING) |
| `checks.json` | ffprobe, background ΔE00, poster-vs-frame-0, loop seam, render time, grounding, device, figure fill, framing and cloth reports per loop |
| `source/` | the scripts, `art2_scene.blend` and `art4_scene.blend` (ART4) |

### ART3 results (v01, superseded by §A; kept for comparison)

Every ART3 MP4: H.264 High, level 4.0, yuv420p, BT.709 limited range, 720×720, 30/1 fps, GOP 60, no audio
stream, `moov` before `mdat`, CRF 20 (no raise needed).

| Loop | Duration / frames | Background ΔE00 | Poster vs frame 0 (MAD) | Seam vs step (MAD) | Grounding |
|---|---|---|---|---|---|
| `dead-bug` male / female | 4.0 s / 120 | 0.98 | 2.1 | 0.20 vs 0.55 / 0.19 vs 0.46 | +0.244 / +0.240 m |
| `reverse-lunge` | 5.0 s / 150 | 0.98 | 2.1 | 0.27 vs 1.00 / 0.23 vs 0.85 | — |
| `resistance-band-lateral-raise` | 4.4 s / 132 | 0.98 | 2.2 | 0.38 vs 0.63 / 0.30 vs 0.48 | — |
| `kneeling-hip-flexor-stretch` | 4.0 s / 120 | 0.98 | 2.2 | 0.31 vs 0.07 / 0.28 vs 0.05 | +0.066 / +0.071 m |
| `dumbbell-biceps-curl` | 4.8 s / 144 | 0.98 | 2.1 | 0.24 vs 0.46 / 0.19 vs 0.36 | — |

- **Background:** the decoded corner is RGB 242, 237, 230 against `#F4F0E8` (244, 240, 232): limited-range BT.709
  rounding, ΔE00 0.98 ≤ 3. The WebP poster keeps the exact colour, so poster and frame 0 differ by this uniform
  offset (MAD 2.1); the figure itself matches. A production encoder can pre-compensate the cream so both read 0.
- **Stretch seam:** the breathing hold moves very little per frame (step 0.05–0.07), so the encoded seam (0.3) is
  above the step. The rendered frames show no jump (last→first 0.022 = first→second 0.022); the 0.3 is the GOP
  keyframe at frame 0, invisible in playback.

## 9. Compared with the reference (honest, ART4)

Each loop was viewed next to the closest reference capture (`preview.html`, and a contact sheet of the key frames):
p097 (standing side view) for the squat, lunge and curl; p139 (lying crunch on a mat) for the push-up and dead bug;
p029 (front view, arms out) for the band raise; the list thumbnails in p023 and p138 for the stretch. Only light,
framing and proportions were judged; nothing was traced or copied.

| Loop | How close to the reference now | What still differs |
|---|---|---|
| `bodyweight-squat` | **Close.** Standing figure at the reference's scale (65 % of the height, p097 ≈ 65 %); clean silhouette; the tunic falls back to full length before frame 0 and drapes over the hips at the bottom | shading still has a 3D gradient where p097 is two flat tones |
| `push-up` | **Fair.** Reads clearly, mat darker and warmer; the tunic lies along the body in the plank | figure 37 % / 32 % of the height (width-limited, §A.2); at thumbnail size it is small, like the reference's own floor moves |
| `dead-bug` | **Fair to close.** Height fill 34 % (ART3 20 %), matching p139's crunch (≈ 34 %); the tunic now falls onto the belly and hips with soft folds instead of a lump | a small fold line at the belly; the drape between hips and mat is a little bulky in the female variant |
| `reverse-lunge` | **Close.** The tunic drapes over the front thigh and hangs behind, no bell; standing frame centred at 65 % | none beyond shading |
| `resistance-band-lateral-raise` | **Close** to p029's front view: same scale, both arms and the band read; fists closed on the band | the band is a straight strand |
| `kneeling-hip-flexor-stretch` | **Close.** 68 % / 64 % of the height; the tunic hangs naturally while kneeling; darker mat reads clearly | the front of the tunic hangs as a straight curtain over the front thigh |
| `dumbbell-biceps-curl` | **Close.** Fingers wrap the handle at 720 px and in a 1080 close-up; elbows by the sides | the female's top dumbbell comes close to the chin at 45° (pose, not look) |

**Overall:** ART4 closes the three gaps ART3 named. The **cloth** now behaves as fabric in all seven moves, and
the **framing** puts standing and kneeling moves at the reference's scale; floor moves reach the reference's own
scale (about a third of the height). The **shading** is flatter and crisper (a near-flat lit side, a hard
terminator, a stronger rim), clearly closer than ART3, but still reads as a 3D render beside the reference's
near-vector two-tone figures. Going further means an outline pass and two-tone ramps per material (an EEVEE
Shader-to-RGB or a Cycles light-path trick), which is a style decision for the owner's style frame (MEDIA_SPEC §5),
not a fix. Hems, grip and mat are no longer visible problems at 720 px; in a close-up the trainers' sole edge is
still slightly serrated.

ART3's comparison (before this session): the same family, every kind of movement reads, trainers and face improved;
less finished in shading, floor-move framing and cloth; ragged hems, loose grip and a pale mat.

## 10. Rig work still needed before or during the batch

1. **GPU benchmark** on the owner's RTX 2060 (`benchmark.py --device gpu`, with the owner's approval) before planning
   the batch (RFC-0011 Q-2).
2. **Owner decisions:** the floor-move framing rule (§A.2) and the style frame (how flat the shading should go).
3. **Side-lying and quadruped** (side plank, clamshell, bird dog, cat-cow): `lie_down` with a roll instead of a
   pitch, plus hand and knee contacts (the `leg_ik`, `hands_on_hips` and grounding pieces are reusable). Check the
   tunic cloth there: a new pose may need its own `cloth_goal`.
4. **Jumps** (jumping jack, skater, burpee): a flight phase, landing compression and a shadow that fades with height;
   the cloth will need a higher goal or more substeps for fast moves.
5. **More props**: chair, step, sofa, wall, towel, kettlebell (built once in `props.py`); a band that wraps around
   the body (a curve with hooks instead of a straight strand).
6. **Smaller look items:** a softer hijab drape (still a skinned shell), the trainers' sole edge, the belly fold line
   in the dead bug.

## 11. Decisions and conflicts recorded

- **ART2-D01 (female clothing), settled:** the coordinator accepted MEDIA_SPEC §4 over the brief: loose
  full-length trousers, a hip-covering tunic and the sports hijab by default. ART3 renders only `male` and
  `female`; `female_uncovered` stays in code only (MEDIA_SPEC §4 keeps a hair asset in the scene).
- **ART2-D02 (background), settled:** MEDIA_SPEC §5. ART3 uses option 1, cream `#F4F0E8` (the spec's
  preferred value); navy `#123B44` stays a re-encode away.
- **ART2-D03 (male T-shirt), D-04 (loop length), D-05 (ART1's angles):** kept as ART2 chose.
- **ART3-D01 (sample choice):** dead bug (lying core, alternating, mat), reverse lunge (per side, the brief's
  ★ pilot exercise), resistance-band lateral raise (standing arm move; chosen over the shoulder press so the front
  view is proved), kneeling hip-flexor stretch (stretch, kneeling contacts, breathing hold), dumbbell biceps curl
  (dumbbell, 45° view). Together they cover front view, lying poses, leg IK and props.
- **ART3-D02 (per-side convention):** the right side is shown (MEDIA_SPEC §2.1). For the reverse lunge the right
  leg is the front, working leg and the left foot steps back; for the stretch the right hip is stretched (right
  knee down). The coach confirms which leg the instructions call "right".
- **ART3-D03 (loop lengths):** two identical reps where the move repeats (lunge 5.0 s, raise 4.4 s, curl 4.8 s);
  one pass of both sides for the alternating dead bug (4.0 s); one 4.0 s breath for the stretch hold. All within 4–8 s.
- **ART3-D04 (character change applies to all):** the trainers and the face change every exercise rendered from now
  on; ART2's committed squat and push-up files are left as merged (on `#FAFAFA`) until re-rendered.
- **ART3-D05 (outputs):** adds the JPEG poster fallback and the 256 px thumbnail (MEDIA_SPEC §2.2); the 1080 master
  is still not produced.
- **ART4-D01 (cloth method):** Blender cloth simulation, not corrective shape keys: a pinned waistband and a soft goal
  (30 % default; `cloth_goal` per exercise: 8 % lying, 50 % squat), colliders trousers, shoes, mat and floor. The
  skin and the tunic top are not colliders: the hem caught on the fingers of hands-on-hips and stayed hiked up.
  Lower goals (10–15 %) also left the hem hiked up in standing moves.
- **ART4-D02 (seamless cloth loops):** three pose periods simulated, the last rendered, its last 12 frames eased into
  the previous period's cloth (which flows into frame 0), then frozen as absolute shape keys. The rendered loop has
  no cloth jump and no point-cache dependency. The bake is **not bit-reproducible** (multithreaded solver: two
  bakes of the same frame differ by MAD 7/255), so every loop and both variants come from one bake; `--resume`
  caches the frozen cloth (`cloth_<variant>.npz`) and the camera (`camera.json`) so an interrupted render continues
  consistently.
- **ART4-D03 (framing), conflict recorded:** key-pose framing at 65 % of the height (the coordinator's
  recommendation, pending the owner) with the motion inside MEDIA_SPEC §2.1's 8 % safe margin. It conflicts with
  MEDIA_SPEC §3 "the same distance for every pose" (2.8–3.9 m here) and cannot meet MEDIA_SPEC §2.1's 70–80 % or the
  60–70 % recommendation for lying and plank moves in 1:1 (§A.2). `--framing envelope` restores ART3's rule.
- **ART4-D04 (look):** Toon-diffuse mix 0.9, key/fill/rim 380/55/320 W, mat base `#8A6A43`. Chosen from three
  variants rendered side by side on the squat (ART3, 0.7 mix, 0.9 mix); the colours are unchanged.
- **ART4-D05 (revision):** every re-rendered file is `v02` and the 14 superseded `v01` loops (with posters and
  thumbnails) are removed; ART2's `female-uncovered` squat and push-up stay `v01` (not re-rendered; not P0).
  `art4_scene.blend` (3.3 MB, the lunge with frozen cloth) replaces `art3_scene.blend`.
- **ART4-D06 (GPU):** `--device gpu` never falls back silently to the CPU; the benchmark is 30 frames of the female
  reverse lunge at the delivery settings. No GPU number is claimed.
- **Angles:** new tables are AZM's own (STYLE §6 conventions, MEDIA_SHOT_LIST cues), not measured from any reference.

## 12. ART2 (first pilot) reference data

ART4 re-rendered ART2's squat and push-up (`male`, `female`, `v02`, §A); their poses are unchanged, so the coach tables
below still apply. ART2's `female-uncovered` loops stay as merged. ART2's coach tables and results:

Measured from the solved rig by `render.py --angles` (side-plane projections, near/right side).
"ART1" is the STYLE §6 value the pose was built to. The coach marks each row ✓ or ✗ with a correction.

### Bodyweight squat (ART2) (`bodyweight-squat`)

| Joint | Start | Mid | Bottom | ART1 bottom | Coach |
|---|---|---|---|---|---|
| Knee flexion | 1 | 54 | 110 | 110 | |
| Hip flexion | 3 | 57 | 115 | 113 | |
| Ankle dorsiflexion (shin from vertical), heels down | −1 | 17 | 35 | 35 | |
| Trunk (hip→shoulder) from vertical | 1 | 20 | 40 | 38 + curl 4 | |
| Shoulder flexion (arms reach forward) | 6 | 47 | 130 | 132 | |
| Elbow flexion | 8 | 9 | 12 | — | |
| Head extension vs trunk | 2 | 6 | 12 | 12 | |

Female values match within 0.2° (her shorter segments change heights only: shoulder 1.26 → 0.82 m vs
1.38 → 0.89 m).

### Push-up (ART2) (`push-up`)

| Joint | Start | Mid | Bottom | ART1 | Coach |
|---|---|---|---|---|---|
| Body line (ankle–hip vs hip–shoulder) | 0.0 | 0.0 | 0.0 | 0 | |
| Knee flexion | 0 | 0 | 0 | — | |
| Elbow flexion | 13 | 85 | 120 | 13 / 85 / 120 | |
| Shoulder flexion (arm vs trunk), male / female | 62 / 64 | 25 / 31 | 3 / 8 | 66 / 32 / 12 | |
| Body above the floor | 22° | 15° | 9° | — | |
| Shoulder joint height, male / female | 0.55 / 0.48 m | 0.42 / 0.36 m | 0.28 / 0.25 m | "chest about a fist above the floor" | |
| Head extension vs trunk | 4 | 4 | 4 | 4 | |

Hands sit 1.3 × shoulder width, under the shoulders at the start; elbows point back and about 30°
out (visible only in the three-quarter still). Wrist joint 4 cm above the mat; balls of the feet planted,
foot 62° to the floor, toes flat. **For the coach:** with elbow 120° the chest stays well above a
fist's height; a deeper rep is one number (`KEYS["elbow"]`).

### ART2 results (from `checks.json`)

Every MP4: H.264 High, level 4.0, yuv420p, BT.709 limited range, 720×720, 30/1 fps, GOP 60, no
audio stream, `moov` before `mdat` (faststart). Cycles CPU, 32 samples with OpenImageDenoise, 4 cores.

| Loop | MP4 | CRF | Duration / frames | Poster | Background ΔE00 | Seam vs step (MAD) | Render |
|---|---|---|---|---|---|---|---|
| `bodyweight-squat__male` | 131 KB | 20 | 4.00 s / 120 | 3.2 KB | 0.0 | 0.39 vs 1.22 | 12.72 s/frame |
| `bodyweight-squat__female` | 118 KB | 20 | 4.00 s / 120 | 2.8 KB | 0.0 | 0.29 vs 0.94 | 12.21 s/frame |
| `bodyweight-squat__female-uncovered` | 122 KB | 20 | 4.00 s / 120 | 3.0 KB | 0.0 | 0.30 vs 1.03 | 12.19 s/frame |
| `push-up__male` | 99 KB | 20 | 4.00 s / 120 | 3.7 KB | 0.0 | 0.27 vs 0.60 | 12.95 s/frame |
| `push-up__female` | 80 KB | 20 | 4.00 s / 120 | 3.3 KB | 0.0 | 0.22 vs 0.40 | 12.50 s/frame |
| `push-up__female-uncovered` | 86 KB | 20 | 4.00 s / 120 | 3.5 KB | 0.0 | 0.24 vs 0.43 | 12.95 s/frame |

"Seam" is the mean absolute difference (0–255) between the decoded last and first frames; "step" is
the average difference between neighbouring frames. A seam below the step means no visible jump.
The posters are small because the background is flat; they match frame 0 within 0.4 MAD.

Names follow MEDIA_SPEC §8.1. `female-uncovered` is not a `media_model_variant` value (RFC-0001 §E
has `male` and `female`); it exists only so the owner can compare. The pilot does not produce the
256 px thumbnails, the JPEG poster fallback or the 1080 px master; each is one more output in
`encode.py` (the master needs a 1080 render).
