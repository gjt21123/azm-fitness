#!/usr/bin/env python3
"""AZM 3D media: writes docs/design/art-pilot-3d/preview.html, the comparison page.

ART4 (look and cloth, revision v02): the seven pilot moves, male and female, on the player's media well
and on a mock of the blue rest screen, beside the reference capture whose exercise media is closest in
kind (lying on a mat, standing side view, front view, list thumbnails), with ART3's v01 loop for
before-and-after (from Git history, not embedded). The reference captures are shown by relative link
to the private design captures, never copied or embedded; they load when the page is opened from
the repository. AZM's own media (MP4, WebP, PNG) are embedded as data URIs.

ART2's `female-uncovered` loops (not re-rendered; MEDIA_SPEC keeps that variant out of P0) stay below.

Usage, from the repository root, after encode.py:
    python3 docs/design/art-pilot-3d/source/build_preview.py
"""

from __future__ import annotations

import base64
import html
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[4]
DOC = ROOT / "docs/design/art-pilot-3d"
MP4_DIR = ROOT / "frontend/assets/exercise_media/pilot3d"
REF = "the private design captures"
REVISION = "v02"  # ART4
ART2_REVISION = "v01"

ART3 = [
    ("bodyweight-squat", "Bodyweight squat", "ART2 move re-rendered: standing, deep hip flexion",
     "key/p097-player-timed.jpg", "reference: standing figure, side view",
     "Side view at hip height. Feet flat, arms reach forward as the hips sit back to a knee angle of 110°. "
     "2.0 s per rep, two reps (4.0 s)."),
    ("push-up", "Push-up", "ART2 move re-rendered: plank on a mat, low side view", "key/p139-player-reps.jpg",
     "reference: floor move on a mat, side view",
     "Low side view. Balls of the feet and flat hands on the mat; elbows bend to 120° with a straight body line. "
     "2.0 s per rep, two reps (4.0 s)."),
    ("dead-bug", "Dead bug", "Lying core move on a mat; alternating", "key/p139-player-reps.jpg",
     "reference: lying crunch on a mat, side view",
     "Supine, low side view. Tabletop start (hips and knees 90°, arms to the ceiling); the right arm and left "
     "leg lower and return, then the left arm and right leg. 0.15 s hold, 0.85 s out, 0.2 s hold, 0.8 s back per "
     "side; one loop shows both sides (4.0 s)."),
    ("reverse-lunge", "Reverse lunge", "Per-side move; split stance with leg IK", "key/p097-player-timed.jpg",
     "reference: standing figure, side view",
     "Side view at hip height. Hands on hips; the left foot steps back onto its ball, the right (near, working) "
     "front knee bends to 92° over a near-vertical shin, the back knee hovers, then the foot returns. "
     "2.5 s per rep, two reps (5.0 s)."),
    ("resistance-band-lateral-raise", "Resistance-band lateral raise", "Standing arm move; front view; band prop",
     "key/p029-info-sheet-video.jpg", "reference: front view, arms out",
     "Front view at chest height. Standing on the band; the arms rise in the scapular plane to just below "
     "shoulder height with soft elbows and fists. 2.2 s per rep, two reps (4.4 s)."),
    ("kneeling-hip-flexor-stretch", "Kneeling hip-flexor stretch", "Stretch; kneeling contacts; breathing hold",
     "screens/p023-ch-day-preview-s1.jpg", "reference: list thumbnails, including a floor stretch",
     "Side view. Right knee down on the mat (the stretched side, near the camera), left foot forward with a "
     "vertical shin, pelvis tucked, hands on hips. A 4.0 s breath: the chest lifts on the inhale; the hips ease "
     "forward on the exhale."),
    ("dumbbell-biceps-curl", "Dumbbell biceps curl", "Move with a prop; 45° view; dumbbells",
     "screens/p138-abs-beginner-preview.jpg", "reference: list thumbnails (standing and floor figures)",
     "45° front-right view at hip height. Palms forward, elbows by the sides; both elbows bend to 140° and "
     "lower under control. 2.4 s per rep, two reps (4.8 s)."),
]
ART2 = ["bodyweight-squat", "push-up"]  # female-uncovered only
VARIANTS = [("male", "Male"), ("female", "Female, sports hijab (default)")]


def data_uri(path: pathlib.Path, mime: str) -> str:
    return f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode()


def video(slug: str, variant: str, rev: str = REVISION) -> str:
    path = MP4_DIR / f"{slug}__{variant}__primary_video__{rev}.mp4"
    poster = MP4_DIR / f"{slug}__{variant}__poster__{rev}.webp"
    if not path.exists():
        return '<div class="missing">not rendered</div>'
    return (f'<video autoplay loop muted playsinline poster="{data_uri(poster, "image/webp")}" '
            f'aria-label="{slug} {variant} 3D loop" src="{data_uri(path, "video/mp4")}"></video>')


def tile(media: str, caption: str, kind: str) -> str:
    return f'<figure class="tile {kind}">{media}<figcaption>{html.escape(caption)}</figcaption></figure>'


def rest(media: str) -> str:
    return f'<div class="rest-screen"><div class="rest-card">{media}</div><div class="rest-bar"></div></div>'


def meta(checks, key) -> str:
    c = checks.get(key)
    if not c:
        return ""
    p = c["ffprobe"]
    r = c.get("render") or {}
    fr = c.get("framing") or {}
    cl = c.get("cloth") or {}
    extra = (f' · figure fills {c.get("figure_height_fill_frame0", 0) * 100:.0f} % of the height in frame 0'
             + (" (width-limited)" if fr.get("limited_by_envelope") else "")
             + (f' · cloth seam before blend {cl["seam_residual_simulated"]["mean_m"] * 1000:.0f} mm mean'
                if cl.get("seam_residual_simulated") else ""))
    return (f'<p class="meta">MP4 {p["size"] / 1024:.0f} KB · {p["width"]}×{p["height"]} · {p["duration"]:.2f} s · '
            f'{p["codec_name"]} {p["profile"]} · CRF {c["crf"]} · poster {c["poster_bytes"] / 1024:.1f} KB · '
            f'thumbnail {c.get("thumbnail_bytes", 0) / 1024:.1f} KB · background ΔE00 {c["background_delta_e00"]} · '
            f'seam {c["loop_seam_mad"]} vs step {c["mean_frame_step_mad"]} · render {r.get("per_frame_s", "?")} s/frame'
            f'{extra}</p>')


def keys(slug: str, vid: str) -> str:
    figs = "".join(
        f'<figure class="key"><img alt="{html.escape(k.stem)}" src="{data_uri(k, "image/png")}">'
        f'<figcaption>{html.escape(k.stem.split("__")[-1])}</figcaption></figure>'
        for k in sorted((DOC / "frames").glob(f"{slug}__{vid}__key*.png")))
    still = DOC / "frames" / f"{slug}__{vid}__three_quarter.png"
    if still.exists():
        figs += (f'<figure class="key wide"><img alt="three-quarter still" src="{data_uri(still, "image/png")}">'
                 '<figcaption>three-quarter still (for comparison)</figcaption></figure>')
    thumb = MP4_DIR / f"{slug}__{vid}__thumbnail__{REVISION}.webp"
    if thumb.exists():
        figs += (f'<figure class="key"><img alt="thumbnail" src="{data_uri(thumb, "image/webp")}">'
                 '<figcaption>thumbnail 256</figcaption></figure>')
    return f'<div class="keys">{figs}</div>'


def section3(slug, title, kind, ref, ref_note, cue, checks) -> str:
    out = [f'<section><h2>{html.escape(title)} <code>{slug}</code></h2>'
           f'<p class="kind">{html.escape(kind)}</p><p class="cue">{html.escape(cue)}</p><div class="grid">']
    for vid, label in VARIANTS:
        out.append(tile(video(slug, vid), f"ART4 · {label} · player", "well"))
    out.append(tile(rest(video(slug, "female")), "ART4 · female · rest screen mock", "blue"))
    out.append(tile(f'<img class="ref" alt="{html.escape(ref_note)}" src="{REF}/{ref}" loading="lazy">',
                    f"{ref_note} ({ref}, linked)", "ref"))
    out.append("</div>")
    for vid, label in VARIANTS:
        out.append(f"<h3>{html.escape(label)}</h3>" + keys(slug, vid) + meta(checks, f"{slug}__{vid}"))
    return "".join(out) + "</section>"


def section2(checks) -> str:
    cells = []
    for slug in ART2:
        cells.append(tile(video(slug, "female-uncovered", ART2_REVISION), f"ART2 · {slug} · female-uncovered", "art2"))
    return ('<section><h2>ART2 female-uncovered (as merged, not re-rendered)</h2><p class="cue">MEDIA_SPEC §4 makes the '
            'sports hijab the default; the uncovered variant stays in code only. These two ART2 loops (#FAFAFA, ART2 '
            'character) are kept for the owner\'s comparison.</p>'
            f'<div class="grid">{"".join(cells)}</div></section>')


def main():
    checks = json.loads((DOC / "checks.json").read_text()) if (DOC / "checks.json").exists() else {}
    body = "".join(section3(*e, checks) for e in ART3) + section2(checks)
    page = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>AZM 3D Media Look</title>
<style>
:root {{ --page:#F8F8F8; --card:#FFFFFF; --text:#000000; --muted:#6E6E6E; --line:#E1E1E1;
  --well:#F4F0E8; --rest-a:#275CF6; --rest-b:#1F4EF5; }}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{ --page:#0A0A0C; --card:#1C1C1E;
  --text:#FFFFFF; --muted:#B3B3B3; --line:#3E3E3E; }} }}
:root[data-theme="dark"] {{ --page:#0A0A0C; --card:#1C1C1E; --text:#FFFFFF; --muted:#B3B3B3; --line:#3E3E3E; }}
* {{ box-sizing:border-box; }}
body {{ margin:0; background:var(--page); color:var(--text);
  font:15px/1.45 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }}
main {{ max-width:1180px; margin:0 auto; padding:24px 16px 64px; }}
h1 {{ font-size:24px; margin:0 0 4px; }}
h2 {{ font-size:18px; margin:0 0 4px; }}
h3 {{ font-size:15px; margin:14px 0 2px; }}
code {{ font-size:13px; color:var(--muted); }}
.lead, .cue, .meta, .kind {{ color:var(--muted); margin:0 0 10px; max-width:84ch; }}
.kind {{ font-weight:600; }}
.meta {{ font-size:12px; }}
section {{ background:var(--card); border:1px solid var(--line); border-radius:16px; padding:16px; margin:16px 0; }}
.grid {{ display:grid; grid-template-columns:repeat(4, minmax(0, 1fr)); gap:12px; }}
.grid.six {{ grid-template-columns:repeat(6, minmax(0, 1fr)); }}
.tile {{ margin:0; border-radius:14px; overflow:hidden; border:1px solid var(--line); background:var(--well); }}
.tile video, .tile > img {{ display:block; width:100%; height:auto; aspect-ratio:1; }}
.tile.art2 {{ background:#FAFAFA; }}
.tile.ref {{ background:#FFFFFF; }}
.tile img.ref {{ object-fit:cover; object-position:top; }}
.tile.blue {{ background:linear-gradient(var(--rest-a), var(--rest-b)); }}
.rest-screen {{ aspect-ratio:1; display:flex; flex-direction:column; }}
.rest-card {{ background:var(--well); border-radius:0 0 18px 18px; overflow:hidden; width:78%; margin:0 auto; }}
.rest-card video {{ display:block; width:100%; }}
.rest-bar {{ flex:1; }}
.tile figcaption {{ font-size:12px; padding:6px 10px; background:var(--card); color:var(--muted); }}
.missing {{ aspect-ratio:1; display:grid; place-items:center; color:var(--muted); }}
.keys {{ display:flex; gap:8px; flex-wrap:wrap; margin:8px 0 4px; }}
.key {{ margin:0; width:120px; }}
.key.wide {{ width:180px; }}
.key img {{ width:100%; height:auto; aspect-ratio:1; background:var(--well); border:1px solid var(--line); border-radius:10px; }}
.key figcaption {{ font-size:11px; color:var(--muted); text-align:center; }}
@media (max-width: 760px) {{ .grid, .grid.six {{ grid-template-columns:repeat(2, minmax(0, 1fr)); }} }}
</style>
</head>
<body><main>
<h1>AZM 3D exercise media: look and cloth (ART4)</h1>
<p class="lead">D-060 chose 3D media. ART4 finishes the look before any batch: the female tunic is simulated cloth (it
drapes onto the belly when lying and over the thigh in the lunge instead of bunching or flaring), the shading is flatter
and crisper, the hems are clean, the fists close on the props, the mat is darker, and the camera frames the key pose
(frame 0) at 65 % of the frame height wherever the motion envelope allows. All seven pilot moves are re-rendered
(revision v02), male and female, on the cream background (MEDIA_SPEC §5). Each loop sits next
to the reference capture closest in kind, linked from <code>the private design captures</code>, to judge
light, framing and proportions only. Poses come from AZM's joint-angle tables, never from the reference. Nothing here
is approved: a coach must sign every pose (MEDIA_SPEC §9). Method, angle tables, costs and licences: README.md and
LICENSES.md in this folder.</p>
{body}
</main></body>
</html>
"""
    (DOC / "preview.html").write_text(page)
    print(f"preview.html: {len(page) / 1024:.0f} KB")


if __name__ == "__main__":
    main()
