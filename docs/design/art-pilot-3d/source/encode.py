#!/usr/bin/env python3
"""AZM 3D media (ART2 pilot, ART3 rig extension, ART4 look and cloth): turns rendered RGBA frames into
the MEDIA_SPEC §2 deliverables and checks them.

Usage (system Python 3 with Pillow; ffmpeg and ffprobe on PATH), from the repository root:

    python3 docs/design/art-pilot-3d/source/encode.py --render /tmp/art4-render

For every <slug>/<variant>/frame_*.png written by render.py:
- composites each frame over the exact background colour (scene.BACKGROUND);
- encodes the unique frames `repeats` times (identical reps) into a seamless H.264 loop (High,
  yuv420p, BT.709, 30 fps CFR, GOP 60, faststart, no audio), raising the CRF until the file is ≤ 1 MB;
- writes the 512×512 WebP poster from frame 0 and its JPEG fallback, and the 256×256 WebP
  thumbnail cropped on the figure (ART3);
- writes small keyframe PNGs and the three-quarter stills to docs/design/art-pilot-3d/frames/;
- runs ffprobe and the background, poster and loop-seam checks, and merges the rows of the encoded
  loops into manifest.csv and checks.json (rows of loops not re-encoded are kept);
- ART4: measures how much of the frame height the figure fills in frame 0 (alpha > 50 %, so the soft
  contact shadow does not count) and copies the framing and cloth reports from timing.json.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import pathlib
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageStat

ROOT = pathlib.Path(__file__).resolve().parents[4]
DOC = ROOT / "docs/design/art-pilot-3d"
ASSETS = ROOT / "frontend/assets/exercise_media/pilot3d"
FRAMES_DIR = DOC / "frames"
BACKGROUND = "#F4F0E8"  # keep in sync with scene.BACKGROUND (ART2 used #FAFAFA; its rows keep it)
FPS = 30
MAX_BYTES = 1_048_576
REVISION = "v02"  # ART4: new look, cloth and framing; v01 (ART2/ART3) stays in Git history
VARIANT_NAMES = {"male": "male", "female": "female", "female_uncovered": "female-uncovered"}
PHYSIO = {"reverse-lunge", "resistance-band-lateral-raise", "kneeling-hip-flexor-stretch"}  # MEDIA_SHOT_LIST
# slug -> unique-frame repeats, keyframes (label -> frame index), and manifest notes.
EXERCISES = {
    "bodyweight-squat": dict(repeats=2, keys={"key1_top": 0, "key2_mid": 17, "key3_bottom": 30},
                             angle="side 90°, hip height", side_shown="right (near)"),
    "push-up": dict(repeats=2, keys={"key1_top": 0, "key2_mid": 17, "key3_bottom": 30},
                    angle="side 90°, low", side_shown="right (near)"),
    "dead-bug": dict(repeats=1, keys={"key1_start": 0, "key2_mid": 15, "key3_extended": 30, "key4_other_side": 90},
                     angle="side 90°, low", side_shown="both (alternating)"),
    "reverse-lunge": dict(repeats=2, keys={"key1_start": 0, "key2_step": 22, "key3_bottom": 39},
                          angle="side 90°, hip height", side_shown="right leg front (working); left steps back"),
    "resistance-band-lateral-raise": dict(repeats=2, keys={"key1_start": 0, "key2_mid": 17, "key3_top": 30},
                                          angle="front 0°, chest height", side_shown="both arms"),
    "kneeling-hip-flexor-stretch": dict(repeats=1, keys={"key1_exhale": 0, "key2_inhale": 60},
                                        angle="side 90°, kneeling hip height", side_shown="right hip (right knee down)"),
    "dumbbell-biceps-curl": dict(repeats=2, keys={"key1_start": 0, "key2_mid": 17, "key3_top": 30},
                                 angle="45° front-right, hip height", side_shown="both arms"),
}
FIELDS = ["file", "slug", "variant", "media_role", "revision", "sha256", "bytes", "width", "height", "fps",
          "duration_s", "frame_count", "reps_shown", "side_shown", "angle", "background_hex", "rights_reference",
          "coach_signoff", "physio_signoff", "notes"]


def hex_rgb(h: str) -> tuple[int, int, int]:
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def composite(png: pathlib.Path) -> Image.Image:
    im = Image.open(png).convert("RGBA")
    bg = Image.new("RGBA", im.size, (*hex_rgb(BACKGROUND), 255))
    bg.alpha_composite(im)
    return bg.convert("RGB")


def run(cmd: list[str]) -> str:
    return subprocess.run(cmd, check=True, capture_output=True, text=True).stdout


def encode(frames_dir: pathlib.Path, out: pathlib.Path, crf: int) -> None:
    run([
        "ffmpeg", "-y", "-v", "error", "-framerate", str(FPS), "-i", str(frames_dir / "c_%04d.png"),
        "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
        "-c:v", "libx264", "-profile:v", "high", "-level:v", "4.0", "-preset", "veryslow", "-crf", str(crf),
        "-g", "60", "-keyint_min", "60", "-sc_threshold", "0", "-r", str(FPS),
        "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-color_range", "tv",
        "-movflags", "+faststart", "-an", str(out),
    ])


def ffprobe(path: pathlib.Path) -> dict:
    data = json.loads(run([
        "ffprobe", "-v", "error", "-show_entries",
        "stream=codec_type,codec_name,profile,level,pix_fmt,width,height,r_frame_rate,nb_frames,color_space,"
        "color_primaries,color_transfer,color_range:format=duration,size", "-of", "json", str(path),
    ]))
    video = [s for s in data["streams"] if s["codec_type"] == "video"]
    audio = [s for s in data["streams"] if s["codec_type"] == "audio"]
    head = path.read_bytes()[:4096]
    moov, mdat = head.find(b"moov"), head.find(b"mdat")
    return {
        **video[0], "duration": float(data["format"]["duration"]), "size": int(data["format"]["size"]),
        "audio_streams": len(audio), "faststart": moov != -1 and (mdat == -1 or moov < mdat),
    }


def decoded_frames(path: pathlib.Path, tmp: pathlib.Path) -> list[pathlib.Path]:
    out = tmp / "dec"
    out.mkdir(exist_ok=True)
    run(["ffmpeg", "-y", "-v", "error", "-i", str(path), "-pix_fmt", "rgb24", str(out / "d_%04d.png")])
    return sorted(out.glob("d_*.png"))


# CIEDE2000 (Sharma, Wu and Dalal 2005), for the background check of MEDIA_SPEC §5.
def _lab(rgb):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(float(c)) for c in rgb)
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883

    def f(t):
        return t ** (1 / 3) if t > 216 / 24389 else (24389 / 27 * t + 16) / 116
    return 116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z))


def delta_e00(rgb1, rgb2) -> float:
    L1, a1, b1 = _lab(rgb1)
    L2, a2, b2 = _lab(rgb2)
    C1, C2 = math.hypot(a1, b1), math.hypot(a2, b2)
    Cm = (C1 + C2) / 2
    G = 0.5 * (1 - math.sqrt(Cm ** 7 / (Cm ** 7 + 25 ** 7)))
    a1p, a2p = a1 * (1 + G), a2 * (1 + G)
    C1p, C2p = math.hypot(a1p, b1), math.hypot(a2p, b2)
    h1p = math.degrees(math.atan2(b1, a1p)) % 360
    h2p = math.degrees(math.atan2(b2, a2p)) % 360
    dLp, dCp = L2 - L1, C2p - C1p
    dh = h2p - h1p
    if C1p * C2p == 0:
        dh = 0
    elif dh > 180:
        dh -= 360
    elif dh < -180:
        dh += 360
    dHp = 2 * math.sqrt(C1p * C2p) * math.sin(math.radians(dh / 2))
    Lpm, Cpm = (L1 + L2) / 2, (C1p + C2p) / 2
    if C1p * C2p == 0:
        hpm = h1p + h2p
    elif abs(h1p - h2p) <= 180:
        hpm = (h1p + h2p) / 2
    else:
        hpm = (h1p + h2p + 360) / 2 if h1p + h2p < 360 else (h1p + h2p - 360) / 2
    T = (1 - 0.17 * math.cos(math.radians(hpm - 30)) + 0.24 * math.cos(math.radians(2 * hpm))
         + 0.32 * math.cos(math.radians(3 * hpm + 6)) - 0.20 * math.cos(math.radians(4 * hpm - 63)))
    dtheta = 30 * math.exp(-(((hpm - 275) / 25) ** 2))
    Rc = 2 * math.sqrt(Cpm ** 7 / (Cpm ** 7 + 25 ** 7))
    Sl = 1 + 0.015 * (Lpm - 50) ** 2 / math.sqrt(20 + (Lpm - 50) ** 2)
    Sc, Sh = 1 + 0.045 * Cpm, 1 + 0.015 * Cpm * T
    Rt = -math.sin(math.radians(2 * dtheta)) * Rc
    return math.sqrt((dLp / Sl) ** 2 + (dCp / Sc) ** 2 + (dHp / Sh) ** 2 + Rt * (dCp / Sc) * (dHp / Sh))


def mean_abs_diff(a: Image.Image, b: Image.Image) -> float:
    return sum(ImageStat.Stat(ImageChops.difference(a, b)).mean) / 3


def small_png(im: Image.Image, path: pathlib.Path, size=360) -> None:
    im.resize((size, size), Image.LANCZOS).quantize(colors=192, method=Image.Quantize.MEDIANCUT,
                                                     dither=Image.Dither.NONE).save(path, optimize=True)


def sha256(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def thumbnail(im: Image.Image, alpha: Image.Image, path: pathlib.Path) -> None:
    """256×256 WebP cropped square on the figure (alpha bounding box plus a 20 % margin)."""
    box = alpha.point(lambda a: 255 if a > 24 else 0).getbbox() or (0, 0, *im.size)
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    half = max(box[2] - box[0], box[3] - box[1]) * 0.6
    half = min(max(half, im.size[0] * 0.2), im.size[0] / 2)
    cx = min(max(cx, half), im.size[0] - half)
    cy = min(max(cy, half), im.size[1] - half)
    crop = im.crop((round(cx - half), round(cy - half), round(cx + half), round(cy + half)))
    crop.resize((256, 256), Image.LANCZOS).save(path, "WEBP", quality=80, method=6)


def process(render: pathlib.Path, slug: str, variant: str, rows: list, checks: dict) -> None:
    src = render / slug / variant
    pngs = sorted(src.glob("frame_*.png"))
    if not pngs:
        return
    spec = EXERCISES[slug]
    reps = spec["repeats"]
    name = VARIANT_NAMES[variant]
    stem = f"{slug}__{name}"
    mp4 = ASSETS / f"{stem}__primary_video__{REVISION}.mp4"
    poster = ASSETS / f"{stem}__poster__{REVISION}.webp"
    poster_jpg = ASSETS / f"{stem}__poster__{REVISION}.jpg"
    thumb = ASSETS / f"{stem}__thumbnail__{REVISION}.webp"
    with tempfile.TemporaryDirectory() as tmp_s:
        tmp = pathlib.Path(tmp_s)
        comps = [composite(p) for p in pngs]
        for rep in range(reps):
            for i, im in enumerate(comps):
                im.save(tmp / f"c_{rep * len(comps) + i + 1:04d}.png")
        crf = 20
        while True:
            encode(tmp, mp4, crf)
            if mp4.stat().st_size <= MAX_BYTES or crf >= 34:
                break
            crf += 2
        probe = ffprobe(mp4)
        dec = decoded_frames(mp4, tmp)
        first, last = Image.open(dec[0]).convert("RGB"), Image.open(dec[-1]).convert("RGB")
        corner = Image.open(dec[0]).convert("RGB").crop((4, 4, 36, 36))
        corner_rgb = tuple(round(c) for c in ImageStat.Stat(corner).mean)
        poster_im = comps[0].resize((512, 512), Image.LANCZOS)
        poster_im.save(poster, "WEBP", quality=80, method=6)
        poster_im.save(poster_jpg, "JPEG", quality=82, optimize=True, progressive=True)
        thumbnail(comps[0], Image.open(pngs[0]).getchannel("A"), thumb)
        alpha0 = Image.open(pngs[0]).getchannel("A").point(lambda a: 255 if a > 128 else 0)
        fig_box = alpha0.getbbox() or (0, 0, 0, 0)
        poster_vs_frame0 = mean_abs_diff(Image.open(poster).convert("RGB"), first.resize((512, 512), Image.LANCZOS))
        seam = mean_abs_diff(last, first)
        step = sum(mean_abs_diff(Image.open(dec[k]).convert("RGB"), Image.open(dec[k + 1]).convert("RGB"))
                   for k in range(0, len(dec) - 1, 7)) / len(range(0, len(dec) - 1, 7))
    for label, idx in spec["keys"].items():
        small_png(comps[idx], FRAMES_DIR / f"{stem}__{label}.png")
    still = render / slug / f"still34_{variant}.png"
    if still.exists():
        small_png(composite(still), FRAMES_DIR / f"{stem}__three_quarter.png", size=480)
    timing = json.loads((render / slug / "timing.json").read_text()) if (render / slug / "timing.json").exists() else {}
    checks[f"{stem}"] = {
        "mp4": mp4.name, "crf": crf, "ffprobe": probe, "unique_frames": len(pngs), "repeats": reps,
        "background_hex": BACKGROUND, "poster_jpg_bytes": poster_jpg.stat().st_size,
        "thumbnail_bytes": thumb.stat().st_size, "grounding_m": None,
        "background_corner_rgb": corner_rgb, "background_delta_e00": round(delta_e00(corner_rgb, hex_rgb(BACKGROUND)), 2),
        "poster_bytes": poster.stat().st_size, "poster_vs_frame0_mad": round(poster_vs_frame0, 2),
        "loop_seam_mad": round(seam, 2), "mean_frame_step_mad": round(step, 2),
        "render": timing.get("variants", {}).get(variant), "samples": timing.get("samples"),
        "blender": timing.get("blender"), "device": timing.get("device"),
        "figure_height_fill_frame0": round((fig_box[3] - fig_box[1]) / comps[0].size[1], 3),
        "figure_width_fill_frame0": round((fig_box[2] - fig_box[0]) / comps[0].size[0], 3),
        "framing": timing.get("framing"), "cloth": (timing.get("cloth") or {}).get(variant),
    }
    checks[stem]["grounding_m"] = timing.get("grounding_m", {}).get(variant)
    reps_shown = reps if spec["repeats"] > 1 else ("1 per side" if slug == "dead-bug" else "hold, 1 breath")
    common = dict(slug=slug, variant=name, revision=REVISION, fps=FPS, reps_shown=reps_shown,
                  background_hex=BACKGROUND, rights_reference="NONE (pilot; not production media)",
                  coach_signoff="PENDING", physio_signoff="PENDING" if slug in PHYSIO else "n/a",
                  angle=spec["angle"], side_shown=spec["side_shown"])
    rows.append(dict(file=mp4.name, media_role="primary_video", sha256=sha256(mp4), bytes=mp4.stat().st_size,
                     width=probe["width"], height=probe["height"], duration_s=round(probe["duration"], 3),
                     frame_count=probe.get("nb_frames"), notes=f"H.264 {probe['profile']}, CRF {crf}", **common))
    rows.append(dict(file=poster.name, media_role="poster", sha256=sha256(poster), bytes=poster.stat().st_size,
                     width=512, height=512, duration_s="", frame_count="", notes="frame 0, WebP q80", **common))
    rows.append(dict(file=poster_jpg.name, media_role="poster", sha256=sha256(poster_jpg),
                     bytes=poster_jpg.stat().st_size, width=512, height=512, duration_s="", frame_count="",
                     notes="frame 0, JPEG fallback q82", **common))
    rows.append(dict(file=thumb.name, media_role="thumbnail", sha256=sha256(thumb), bytes=thumb.stat().st_size,
                     width=256, height=256, duration_s="", frame_count="", notes="frame 0 cropped on the figure, WebP q80",
                     **common))
    print(f"{mp4.name}: {probe['size']} B, {probe['duration']:.2f} s, CRF {crf}, ΔE00 "
          f"{checks[stem]['background_delta_e00']}, seam {seam:.2f} vs step {step:.2f}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--render", required=True)
    args = ap.parse_args()
    render = pathlib.Path(args.render)
    ASSETS.mkdir(parents=True, exist_ok=True)
    FRAMES_DIR.mkdir(parents=True, exist_ok=True)
    rows: list[dict] = []
    checks: dict = {}
    for slug in EXERCISES:
        for variant in VARIANT_NAMES:
            process(render, slug, variant, rows, checks)
    # Merge: keep the rows and checks of loops that were not re-encoded in this run.
    done = {(r["slug"], r["variant"]) for r in rows}
    old_rows = []
    if (DOC / "manifest.csv").exists():
        with open(DOC / "manifest.csv", newline="") as fh:
            old_rows = [r for r in csv.DictReader(fh) if (r["slug"], r["variant"]) not in done]
    old_checks = json.loads((DOC / "checks.json").read_text()) if (DOC / "checks.json").exists() else {}
    merged_checks = {k: v for k, v in old_checks.items() if k not in checks}
    merged_checks.update(checks)
    with open(DOC / "manifest.csv", "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=FIELDS, lineterminator="\n")
        w.writeheader()
        w.writerows(old_rows + rows)
    (DOC / "checks.json").write_text(json.dumps(merged_checks, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
