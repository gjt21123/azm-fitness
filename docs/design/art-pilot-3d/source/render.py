"""AZM 3D media (ART2 pilot, ART3 rig extension, ART4 look and cloth): renders one exercise for each
variant with Blender (bpy) from code.

Usage (Blender's Python, e.g. `pip install bpy==5.2.3` in a Python 3.13 venv):

    AZM_MH_CACHE=~/.cache/azm-art2/makehuman \\
    python render.py --exercise dead-bug --out /tmp/art4-render [--samples 32] [--device cpu|gpu]
        [--variants male,female] [--frames 0-59] [--stills] [--save-blend scene.blend]
    python render.py --exercise reverse-lunge --angles      # print the coach table, no render

ART4: `--device gpu` renders with Cycles on OptiX (or CUDA); the tunic is simulated cloth (`cloth.py`,
pose periods baked three times, the last rendered); the camera frames the key pose (frame 0) at
`--fill` of the frame height, as far as the motion envelope stays inside the 8 % safe margin.

Writes RGBA PNGs (transparent film, shadow-catcher floor) to
<out>/<slug>/<variant>/frame_0000.png … and timing.json. `encode.py` turns them into the
MP4 loop, the posters, the thumbnail and the keyframe PNGs.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import character  # noqa: E402
import cloth  # noqa: E402
import mh_assets  # noqa: E402
import poses  # noqa: E402
import poses_art3  # noqa: E402
import props  # noqa: E402
import scene  # noqa: E402

EXERCISES = {**poses.EXERCISES, **poses_art3.EXERCISES}

SIDE = (1, 0, 0)  # camera on the model's right, figure faces frame right (MEDIA_SPEC §3.1)
FRONT = (0, 1, 0)  # camera in front of the model
THREE_QUARTER = (1, 1, -0.12)  # front-right, slightly from above: the model's right side and front

# Camera per pattern (MEDIA_SPEC §3 and MEDIA_SHOT_LIST): view and lens height. ART3's `fill` (of the
# motion envelope) is kept for `--framing envelope`; ART4 frames the key pose (`framing`).
CAMERAS = {
    "bodyweight-squat": dict(view=SIDE, height=0.95, fill=0.80),
    "push-up": dict(view=SIDE, height=0.42, fill=0.84),
    "dead-bug": dict(view=SIDE, height=0.42, fill=0.84),
    "reverse-lunge": dict(view=SIDE, height=0.95, fill=0.80),
    "resistance-band-lateral-raise": dict(view=FRONT, height=1.30, fill=0.80),
    "kneeling-hip-flexor-stretch": dict(view=SIDE, height=0.65, fill=0.80),
    "dumbbell-biceps-curl": dict(view=(1, 1, 0), height=0.95, fill=0.80),
}
MATS = {"push-up": dict(length=2.0, width=0.7, centre=(0, -0.62))}  # ART2's fixed mat
KEY_FILL = 0.65  # ART4 (coordinator's recommendation, pending the owner): key pose height / frame height
SAFE = 0.08  # MEDIA_SPEC §2.1 safe margin on every side; the motion envelope stays inside it
MAT_TOP = 0.008


def scene_bounds(objs, frames):
    lo = Vector((1e9, 1e9, 1e9))
    hi = -lo
    for f in frames:
        bpy.context.scene.frame_set(f)
        deps = bpy.context.evaluated_depsgraph_get()
        for o in objs:
            ev = o.evaluated_get(deps)
            for c in ev.bound_box:
                w = ev.matrix_world @ Vector(c)
                lo = Vector(map(min, lo, w))
                hi = Vector(map(max, hi, w))
    return lo, hi


def mesh_min_z(objs, frame):
    """Lowest evaluated vertex of the character (the floor-contact pass for lying and kneeling poses)."""
    bpy.context.scene.frame_set(frame)
    deps = bpy.context.evaluated_depsgraph_get()
    low = 1e9
    for o in objs:
        ev = o.evaluated_get(deps)
        me = ev.to_mesh()
        mw = ev.matrix_world
        for v in me.vertices:
            low = min(low, (mw @ v.co).z)
        ev.to_mesh_clear()
    return low


def variant_objects(arm):
    return [o for o in arm.users_collection[0].objects if o.type == "MESH" and not o.name.startswith("prop_")]


def set_visible(collections, keep):
    for c in collections:
        c.hide_render = c is not keep
        c.hide_viewport = c is not keep


def measure_table(ex, rig, label, ground_z=0.0):
    """Prints the coach table; heights (`_m`) are above the floor (the mat top for grounded poses)."""
    rows = []
    if isinstance(ex, poses_art3.Art3Exercise):
        for name, t in ex.measure_times().items():
            pose, c = ex.pose(rig, t)
            m = ex.measure(rig, poses.solve(rig, pose), c)
            for k in m:
                if k.endswith("height_m") or "height_" in k and k.endswith("_m"):
                    m[k] += ground_z
            rows.append((name, t, m))
    else:
        times = {"start": 0.0, "mid": ex.holds[0] + ex.holds[1] * 0.5, "turn": sum(ex.holds[:2])}
        for name, t in times.items():
            rows.append((name, t, poses.measure(rig, ex, t)))
    print(f"\n{label}: {ex.slug}")
    keys = list(rows[0][2].keys())
    print("measure".ljust(34) + "".join(f"{n} ({t:.2f}s)".rjust(20) for n, t, _ in rows))
    for k in keys:
        print(k.ljust(34) + "".join(f"{m[k]:20.3f}" for _, _, m in rows))
    return rows


def sample_points(objs, frames, step=7):
    """Evaluated vertices (every `step`-th) of the objects at each frame, in world space."""
    pts = []
    for f in frames:
        bpy.context.scene.frame_set(f)
        deps = bpy.context.evaluated_depsgraph_get()
        for o in objs:
            ev = o.evaluated_get(deps)
            me = ev.to_mesh()
            mw = ev.matrix_world
            pts.extend(mw @ me.vertices[i].co for i in range(0, len(me.vertices), step))
            ev.to_mesh_clear()
    return pts


def _project(pts, eye, target, lens):
    f = (target - eye).normalized()
    r = f.cross(Vector((0, 0, 1))).normalized()
    u = r.cross(f)
    k = lens / 18.0  # 1 / tan(half the horizontal field of view), 36 mm sensor
    xs, ys = [], []
    for p in pts:
        q = p - eye
        z = q.dot(f)
        xs.append(q.dot(r) / z * k)
        ys.append(q.dot(u) / z * k)
    return min(xs), max(xs), min(ys), max(ys)


def frame_key_pose(key_pts, env_pts, view_dir, height, fill=KEY_FILL, safe=SAFE, lens=50.0):
    """ART4 key-pose framing. The camera looks along `view_dir` from lens `height` (MEDIA_SPEC §3) at
    the centre of the motion envelope; its distance makes the key pose (frame 0, the poster) fill
    `fill` of the frame height, unless the motion envelope would then leave the safe area, in which
    case the camera backs off until the envelope touches it. A lens shift (no tilt) centres the key
    pose as far as the envelope allows. Returns (camera, report)."""
    lo = Vector(map(min, *env_pts)) if len(env_pts) > 1 else env_pts[0]
    hi = Vector(map(max, *env_pts)) if len(env_pts) > 1 else env_pts[0]
    centre = (lo + hi) / 2
    view = Vector(view_dir).normalized()
    lim = 1.0 - 2 * safe  # NDC half-extent of the safe area

    def at(dist):
        eye = centre - view * dist
        eye.z = height
        return eye, _project(key_pts, eye, centre, lens), _project(env_pts, eye, centre, lens)

    def key_h(dist):
        _, k, _ = at(dist)
        return (k[3] - k[2]) / 2

    def env_half(dist):
        _, _, e = at(dist)
        return max((e[1] - e[0]) / 2, (e[3] - e[2]) / 2)

    lo_d, hi_d = 0.5, 60.0
    for _ in range(60):
        mid = (lo_d + hi_d) / 2
        lo_d, hi_d = (mid, hi_d) if key_h(mid) > fill else (lo_d, mid)
    dist = hi_d
    limited = env_half(dist) > lim
    if limited:
        lo_d, hi_d = dist, 80.0
        for _ in range(60):
            mid = (lo_d + hi_d) / 2
            lo_d, hi_d = (mid, hi_d) if env_half(mid) > lim else (lo_d, mid)
        dist = hi_d
    eye, k, e = at(dist)

    def centre_on(kmin, kmax, emin, emax):
        c = (kmin + kmax) / 2
        lo_c, hi_c = emax - lim, emin + lim  # shifts that keep the envelope inside
        return min(max(c, lo_c), hi_c) if lo_c <= hi_c else (emin + emax) / 2

    cx = centre_on(k[0], k[1], e[0], e[1])
    cy = centre_on(k[2], k[3], e[2], e[3])
    cam = scene.camera(eye, centre, lens)
    cam.data.shift_x = cx / 2
    cam.data.shift_y = cy / 2
    report = {
        "key_height_fill": round((k[3] - k[2]) / 2, 3),
        "key_width_fill": round((k[1] - k[0]) / 2, 3),
        "envelope_height_fill": round((e[3] - e[2]) / 2, 3),
        "envelope_width_fill": round((e[1] - e[0]) / 2, 3),
        "limited_by_envelope": limited,
        "distance_m": round((eye - centre).length, 3),
        "camera_height_m": round(height, 3),
        "shift": [round(cx / 2, 4), round(cy / 2, 4)],
    }
    return cam, report


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--exercise", required=True, choices=sorted(EXERCISES))
    ap.add_argument("--variants", default="male,female")
    ap.add_argument("--out", default="/tmp/art4-render")
    ap.add_argument("--samples", type=int, default=32)
    ap.add_argument("--device", choices=("cpu", "gpu"), default="cpu",
                    help="Cycles device: cpu, or gpu (OptiX, else CUDA/HIP/Metal/oneAPI; never a silent CPU fallback)")
    ap.add_argument("--frames", default=None, help="a-b (inclusive, 0-based) or a,b,c to render part of the loop")
    ap.add_argument("--stills", action="store_true", help="also render the three-quarter comparison stills")
    ap.add_argument("--stills-only", action="store_true", help="render only the three-quarter stills")
    ap.add_argument("--angles", action="store_true", help="print the measured joint angles and exit")
    ap.add_argument("--no-cloth", action="store_true", help="skin the tunic rigidly (ART3) instead of simulating it")
    ap.add_argument("--framing", choices=("key", "envelope"), default="key",
                    help="key: ART4 key-pose framing; envelope: ART3's whole-motion framing")
    ap.add_argument("--fill", type=float, default=KEY_FILL, help="key-pose height / frame height (key framing)")
    ap.add_argument("--resume", action="store_true",
                    help="reuse <out>/<slug>/cloth_<variant>.npz and camera.json, skip frames already written")
    ap.add_argument("--save-blend", default=None)
    ap.add_argument("--resolution", type=int, default=720)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])

    ex = EXERCISES[args.exercise]
    variants = args.variants.split(",")
    t0 = time.time()
    base = character.BaseData(mh_assets.fetch())
    sc = scene.reset()
    device = scene.configure_device(args.device)
    sc.cycles.samples = args.samples
    sc.render.resolution_x = sc.render.resolution_y = args.resolution
    scene.world()
    floor = scene.floor()
    cam_spec = CAMERAS[ex.slug]
    fixed_mat = scene.mat_object(**MATS[ex.slug]) if ex.slug in MATS else None
    is3 = isinstance(ex, poses_art3.Art3Exercise)

    if args.angles:
        for v in variants:
            arm = character.build(v, base)
            rig = poses.Rig(arm)
            ground_z = 0.0
            if is3 and ex.ground:
                poses.bake(arm, rig, ex, frame_start=1)
                ground_z = (MAT_TOP - 0.003) - mesh_min_z(variant_objects(arm), 1) - MAT_TOP
            measure_table(ex, rig, v, ground_z)
            set_visible([arm.users_collection[0]], None)
        return

    use_cloth = not args.no_cloth and any(character.VARIANTS[v]["top"] == "tunic" for v in variants)
    periods = cloth.PERIODS if use_cloth else 1
    n = ex.frames
    total = n * periods + (1 if use_cloth else 0)  # one more frame: the frame the loop wraps to
    f0 = (periods - 1) * n + 1  # scene frame of loop frame 0
    arms, rigs = {}, {}
    for v in variants:
        arm = character.build(v, base)
        rig = poses.Rig(arm)
        poses.bake(arm, rig, ex, frame_start=1, count=total)
        if is3 and ex.prop_specs():
            props.bake(arm, rig, ex, frame_start=1, count=total)
        arms[v], rigs[v] = arm, rig
    sc.frame_start, sc.frame_end = 1, total

    grounding = {}
    if is3 and ex.ground:
        # Floor-contact pass: lower (or raise) each variant so its lowest point rests on the mat.
        for v, arm in arms.items():
            low = mesh_min_z(variant_objects(arm), 1)
            arm.location.z += (MAT_TOP - 0.003) - low
            grounding[v] = round((MAT_TOP - 0.003) - low, 4)

    all_objs = [o for a in arms.values() for o in a.users_collection[0].objects if o.type == "MESH"]
    lo, hi = scene_bounds(all_objs, list(range(1, n + 1, 3)))
    mat_obj = fixed_mat
    if is3 and ex.mat:
        centre_y = (lo.y + hi.y) / 2
        length = max(1.75, (hi.y - lo.y) + 0.25)
        mat_obj = scene.mat_object(length=length, width=0.66, thickness=MAT_TOP, centre=(0, centre_y))
    build_s = time.time() - t0

    out = pathlib.Path(args.out) / ex.slug
    out.mkdir(parents=True, exist_ok=True)
    cloth_report = {}
    if use_cloth:
        extra = [floor] + ([mat_obj] if mat_obj else [])
        goal = getattr(ex, "cloth_goal", None)
        tunics = {v: cloth.setup_tunic(arm, 1, total, extra, goal=goal) for v, arm in arms.items()}
        tunics = {v: o for v, o in tunics.items() if o}
        caches = {v: out / f"cloth_{v}.npz" for v in tunics}
        reuse = args.resume and all(c.exists() for c in caches.values())
        bake_s = 0.0 if reuse else cloth.bake(sc, 1, total)
        for v, o in tunics.items():
            frozen, raw = cloth.freeze(o, sc, f0, n, cache=caches[v] if (reuse or args.resume) else None)
            cloth_report[v] = {"bake_s": round(bake_s, 1), "from_cache": reuse, "frames_simulated": total, "periods": periods,
                               "goal": goal if goal is not None else cloth.GOAL_FLOOR, "blend_frames": cloth.BLEND,
                               "seam_residual_simulated": raw,
                               "seam_residual_rendered": cloth.loop_residual(frozen, f0, f0 + n)}
            print(f"[art4] cloth {v}: {total} frames in {bake_s:.0f}s, seam residual simulated {raw}, rendered "
                  f"{cloth_report[v]['seam_residual_rendered']}", flush=True)
        all_objs = [o for a in arms.values() for o in a.users_collection[0].objects
                    if o.type == "MESH" and not o.hide_render]

    subject = (lo + hi) / 2
    low_cam = cam_spec["height"] < 0.7
    scene.lights(subject=(0, subject.y, 0.5 if low_cam else 0.9))
    if args.framing == "envelope":
        main_cam = scene.frame_camera(lo, hi, cam_spec["view"], fill=cam_spec["fill"], height=cam_spec["height"])
        framing = {"mode": "envelope", "fill": cam_spec["fill"]}
    else:
        cam_cache = out / "camera.json"
        if args.resume and cam_cache.exists():
            cj = json.loads(cam_cache.read_text())
            main_cam = scene.camera(Vector(cj["eye"]), Vector(cj["target"]))
            main_cam.data.shift_x, main_cam.data.shift_y = cj["framing"]["shift"]
            framing = cj["framing"]
        else:
            key_pts = sample_points(all_objs, [f0])
            env_pts = sample_points(all_objs, list(range(f0, f0 + n, 3)))
            main_cam, framing = frame_key_pose(key_pts, env_pts, cam_spec["view"], cam_spec["height"], fill=args.fill)
            framing["mode"] = "key"
            # rotation_euler, not matrix_world: the world matrix is only updated by the next depsgraph pass.
            target = main_cam.location + main_cam.rotation_euler.to_matrix() @ Vector((0, 0, -framing["distance_m"]))
            cam_cache.write_text(json.dumps({"eye": list(main_cam.location), "target": list(target),
                                             "framing": framing}, indent=2))
        print(f"[art4] framing {ex.slug}: {framing}", flush=True)
    main_cam.name = "camera_main"

    if args.stills_only:
        frames = []
    elif args.frames and "," in args.frames:
        frames = [int(x) for x in args.frames.split(",")]
    elif args.frames:
        a, b = (int(x) for x in args.frames.split("-"))
        frames = list(range(a, b + 1))
    else:
        frames = list(range(n))
    collections = [a.users_collection[0] for a in arms.values()]
    timing = {"blender": bpy.app.version_string, "samples": args.samples, "resolution": args.resolution,
              "device": device, "build_and_bake_s": round(build_s, 1), "grounding_m": grounding,
              "framing": framing, "cloth": cloth_report, "variants": {}}
    for v, arm in arms.items():
        if not frames:
            break
        set_visible(collections, arm.users_collection[0])
        sc.camera = main_cam
        vdir = out / v
        vdir.mkdir(exist_ok=True)
        todo = [i for i in frames if not (args.resume and (vdir / f"frame_{i:04d}.png").exists())]
        t1 = time.time()
        for i in todo:
            t2 = time.time()
            sc.frame_set(i + f0)
            sc.render.filepath = str(vdir / f"frame_{i:04d}.png")
            bpy.ops.render.render(write_still=True)
            with open(out / f"frame_times_{v}.jsonl", "a") as fh:  # per-frame cost, kept across resumes
                fh.write(json.dumps({"frame": i, "s": round(time.time() - t2, 2), "device": device}) + "\n")
        timing["variants"][v] = {"frames": len(todo), "seconds": round(time.time() - t1, 1),
                                 "per_frame_s": round((time.time() - t1) / max(len(todo), 1), 2)}
        print(f"[art4] {ex.slug} {v}: {len(todo)} frames in {time.time() - t1:.0f}s", flush=True)


    if args.stills or args.stills_only:
        mid = ex.keyframes and list(ex.keyframes.values())[min(2, len(ex.keyframes) - 1)]
        turn = mid if isinstance(mid, int) else round((ex.holds[0] + ex.holds[1] * 0.75) * poses.FPS)
        set_visible(collections, None)
        for c in collections:
            c.hide_render = c.hide_viewport = False
        lo3, hi3 = scene_bounds(all_objs, [f0, f0 + turn])
        # frame_camera adds the whole box depth to the distance; at 45° that is too far, so fill tighter.
        cam34 = scene.frame_camera(lo3, hi3, THREE_QUARTER, fill=1.05)
        cam34.name = "camera_three_quarter"
        for v, arm in arms.items():
            set_visible(collections, arm.users_collection[0])
            sc.camera = cam34
            sc.frame_set(f0 + turn)
            sc.render.filepath = str(out / f"still34_{v}.png")
            bpy.ops.render.render(write_still=True)
        sc.camera = main_cam

    if frames:
        tj = out / "timing.json"
        if tj.exists() and args.frames:
            old = json.loads(tj.read_text())
            old["variants"].update(timing["variants"])
            timing = old
        tj.write_text(json.dumps(timing, indent=2))
    if args.save_blend:
        for c in collections:
            c.hide_render = c.hide_viewport = False
        bpy.ops.file.pack_all()
        bpy.ops.wm.save_as_mainfile(filepath=str(pathlib.Path(args.save_blend).resolve()), compress=True)
    print(f"[art4] done in {time.time() - t0:.0f}s", flush=True)


if __name__ == "__main__":
    main()
