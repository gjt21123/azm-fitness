# AZM 3D media (ART2 pilot, ART3 rig extension, ART4 look and cloth): third-party components, licences and hashes

Every visible thing in the ART2 and ART3 renders comes from code in [`source/`](source/) plus the CC0
MakeHuman assets listed below. No Mixamo, store-bought, AI-generated or scanned asset is used.
No reference-app image, figure, outfit, pose or watermark was traced, sampled for shape or copied. The
only value ART2 took from a reference screenshot is its background grey (`#FAFAFA`), which is also
AZM's `AzmPalette.mediaWell`; ART3 uses MEDIA_SPEC §5's cream `#F4F0E8` instead.

**ART4 adds no third-party asset.** The tunic cloth (Blender's built-in cloth solver, run on AZM's own garment
mesh), the Toon shading, hem smoothing, the fist pose, the darker mat colour, the framing and `benchmark.py` are all
code in `source/`; `art4_scene.blend` (the reverse lunge with the frozen cloth, packed) replaces `art3_scene.blend`.
NumPy (BSD-3-Clause, already a dependency of `bpy`) stores the frozen-cloth cache outside the repository.

**ART3 adds no third-party asset.** The same 15 CC0 files (same hashes) are used. Everything new is
authored in code in `source/`: the trainers (sole and toe box reshaped from the CC0 foot), the
smoothed face, the props (`props.py`: dumbbell and resistance band built from cylinders), the sand
mat, the poses (`poses_art3.py`) and `art3_scene.blend` (the reverse lunge scene, packed). The
reference captures in the private design captures are only linked from `preview.html` for a
side-by-side look; none is copied, embedded or used as input.

## 1. MakeHuman assets (CC0 1.0 Universal)

- **Project:** MakeHuman, <http://www.makehumancommunity.org>, repository
  `makehumancommunity/makehuman`, branch `master`, fetched 2026-10-29 from
  `https://raw.githubusercontent.com/makehumancommunity/makehuman/master/<path>`.
- **Licence:** the repository's `LICENSE.md` §C: *"The assets are defined as any data contributing to
  the graphical output of MakeHuman. This includes: The base mesh and proxies; Targets and modifiers;
  Textures; Clothes (any MHCLO-based asset); Poses and expressions. These assets have been released
  under CC0 1.0 Universal."* §D adds that the project *"makes no claim whatsoever over output such
  as … Renderings … Saved model files"*. The full CC0 legal code is in `LICENSE.ASSETS.md` (hash below).
- **Per-file statements:** each file carries the header *"This asset was explicitly released as CC0 in
  september 2020"* (base mesh, targets) or `"license": "CC0"` (skeleton, weights).
- **Copyright holders who waived their rights:** Data Collection AB, Joel Palmius, Jonas Hauquier
  (and Manuel Bastioni, whose copyright in the targets was transferred to them in 2016).
- **Attribution:** not required by CC0. Recorded here for provenance only.
- **In Git:** none of these files. `source/mh_assets.py` downloads them into a cache outside the
  repository (default `~/.cache/azm-art2/makehuman`, or `$AZM_MH_CACHE`) and refuses any file whose
  SHA-256 differs from the pinned value. The `.blend` in `source/` contains meshes derived from them.

| File (cache name) | Repository path | SHA-256 |
|---|---|---|
| `LICENSE.md` | `LICENSE.md` | `edd99571ca62698f78c943fd4fffb159a413c315fa0d4819d3cec5cadaf8b4f1` |
| `LICENSE.ASSETS.md` | `LICENSE.ASSETS.md` | `f6089cba01cb570a24712b41ab8a586ccd3cc5ef53dc266ca50b95c288956d2c` |
| `base.obj` (hm08 base mesh, 19,158 vertices) | `makehuman/data/3dobjs/base.obj` | `8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c` |
| `default.mhskel` (163-bone skeleton) | `makehuman/data/rigs/default.mhskel` | `99f179bce0aa850b45d4191a1d0d234c5851f881c057439470ded3bddf729a24` |
| `default_weights.mhw` (skin weights) | `makehuman/data/rigs/default_weights.mhw` | `0f3641d651ae3d00ad6b4ccee43142edb109d3bd909d27d9e4139ef1beed8625` |
| `african-female-young.target` | `makehuman/data/targets/macrodetails/…` | `92d61eeb3c164b421fd5a7c3537ee45e7e1a51de4d49bf312e19c3df2be1d8fc` |
| `asian-female-young.target` | same folder | `095fe79694fa19e1fe98d93009ec116199bd524e081c640351a10eccf2cca1eb` |
| `caucasian-female-young.target` | same folder | `118379f6e8ba9266247fdb8788a20e1df40a239f97ced0b9905bcbcc74f6e820` |
| `african-male-young.target` | same folder | `894abc1fbb3d28543a51fef16f89d5d4bdf9aa2e1534413339811a3d47818b7d` |
| `asian-male-young.target` | same folder | `ed2e8c191cb6b87b4a2d97c80486acb2604fa549316c7aa2a738a5d5a14334dc` |
| `caucasian-male-young.target` | same folder | `70e228ba7164737dae664454394536fc5935fa48d333c1a97d77e2dc6eacc5f5` |
| `universal-female-young-maxmuscle-averageweight.target` | same folder | `2e56b09b44a8497b927585447fdaac5ea7293521d1f3a3df1059495873c53f4e` |
| `universal-female-young-averagemuscle-minweight.target` | same folder | `e53a4afc87ac2703460a59e8290b1111478aeee5c02ece6735328c1f8c62eb63` |
| `universal-male-young-maxmuscle-averageweight.target` | same folder | `c171ff9cc95e96273beb3e3b1969a01988c2d4982ebc6fe04bf81cf72ee3b295` |
| `universal-male-young-averagemuscle-minweight.target` | same folder | `fac0d53b7051f4d1f06230d0b419e916eb5bae5ce67c031a9998fdde05229755` |

**What AZM adds on top of them (all in code):** the body mix (the three ethnic targets at ⅓ each,
so no single ethnicity is forced, plus muscle and slimness amounts), every garment (offset and
smoothed copies of body regions; the tunic hem reshapes the CC0 skirt helper; the hijab is an
ellipsoid-fitted shell of the head and neck), hair, materials, lights, camera, the joint-angle
poses and the animation.

**Rights note for the owner (D-003):** CC0 waives copyright, so AZM can own the derived character,
renders and source. CC0 does not transfer a trademark or a person's likeness; the MakeHuman base
mesh is a generic average body, not a scan of a person. A production rights register (MEDIA_SPEC
§8.3, "third-party components") would list these CC0 files by hash, as here.

## 2. Software used (not shipped)

| Tool | Version | Licence | Role |
|---|---|---|---|
| Blender as a Python module (`bpy` from PyPI) | 5.2.3 LTS, build `e13b728c6880`, CPython 3.13.17, Linux x86-64 | GPL-3.0 | Scene build, rig, animation and Cycles render (CPU) |
| FFmpeg / ffprobe (Ubuntu package) | 6.1.1-3ubuntu5, libx264 | LGPL/GPL | H.264 encode and checks |
| Pillow | 12.3.0 | MIT-CMU (HPND) | Compositing, WebP poster, keyframe PNGs |

Blender's licence covers the program, not what it produces: the Blender Foundation states that
artwork created with Blender is the user's sole property. The scripts in `source/` import `bpy`
and are internal tooling; if AZM ever distributes them publicly, publish them under a
GPL-compatible licence.
