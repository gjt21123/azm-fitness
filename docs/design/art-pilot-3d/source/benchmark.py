"""ART4: one-command render benchmark for RFC-0011 Q-2 (where to render the library).

Renders 30 frames of one move (default: `reverse-lunge`, female: the cloth-simulated tunic, the
hijab and a full standing figure) at the delivery settings (720×720, 32 samples, denoised) and
prints the seconds per frame. Run it with Blender's Python (the `bpy` venv in README §2), from the
repository root, on Windows, macOS or Linux:

    python docs/design/art-pilot-3d/source/benchmark.py --device gpu
    python docs/design/art-pilot-3d/source/benchmark.py --device cpu   # the same frames on the CPU

`--device gpu` uses OptiX on an NVIDIA RTX card (CUDA if OptiX is unavailable) and stops with an
error rather than falling back to the CPU. The frames go to a temporary folder that is deleted
afterwards (`--keep` keeps it). Scene build, pose bake and cloth simulation are reported
separately; "s/frame" is the render time only, as in README §0.

Nothing is written to the repository. The coordinator runs this on the owner's PC only with the
owner's approval (RFC-0011 Q-2).
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import platform
import shutil
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--device", choices=("cpu", "gpu"), default="gpu")
    ap.add_argument("--exercise", default="reverse-lunge")
    ap.add_argument("--variant", default="female")
    ap.add_argument("--frames", type=int, default=30)
    ap.add_argument("--samples", type=int, default=32)
    ap.add_argument("--resolution", type=int, default=720)
    ap.add_argument("--keep", action="store_true", help="keep the rendered PNGs and print their folder")
    args = ap.parse_args()

    out = pathlib.Path(tempfile.mkdtemp(prefix="azm-bench-"))
    cmd = [sys.executable, str(HERE / "render.py"), "--exercise", args.exercise, "--variants", args.variant,
           "--device", args.device, "--samples", str(args.samples), "--resolution", str(args.resolution),
           "--frames", f"0-{args.frames - 1}", "--out", str(out)]
    print("running:", " ".join(cmd), flush=True)
    t0 = time.time()
    proc = subprocess.run(cmd, env=os.environ.copy(), capture_output=True, text=True)
    wall = time.time() - t0
    if proc.returncode != 0:
        print(proc.stdout[-3000:])
        print(proc.stderr[-3000:], file=sys.stderr)
        print(f"render.py failed (exit {proc.returncode}); nothing measured.", file=sys.stderr)
        return proc.returncode
    timing = json.loads((out / args.exercise / "timing.json").read_text())
    v = timing["variants"][args.variant]
    cloth = timing.get("cloth", {}).get(args.variant, {})
    result = {
        "exercise": args.exercise, "variant": args.variant, "device": timing.get("device"),
        "frames": v["frames"], "render_s": v["seconds"], "s_per_frame": v["per_frame_s"],
        "build_and_pose_bake_s": timing.get("build_and_bake_s"), "cloth_bake_s": cloth.get("bake_s"),
        "wall_s": round(wall, 1), "samples": timing.get("samples"), "resolution": timing.get("resolution"),
        "blender": timing.get("blender"), "python": platform.python_version(), "os": platform.platform(),
    }
    print(json.dumps(result, indent=2))
    print(f"\nSECONDS PER FRAME ({result['device']}): {v['per_frame_s']:.2f}")
    if args.keep:
        print(f"frames kept in {out}")
    else:
        shutil.rmtree(out, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
