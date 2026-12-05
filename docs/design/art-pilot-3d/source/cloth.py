"""ART4: cloth simulation for the female tunic skirt (and any future loose garment).

The tunic skirt (`tunic_<variant>`, built in `character.py`) is a short tube from the waist to
mid-thigh. In ART2/ART3 it was skinned rigidly, so it bunched into a lump over the belly when the
hips flexed past 90° and flared like a stiff bell in the lunge. ART4 simulates it:

- the waistband (above the hip joints) is **pinned** to the skinned body (`pin` vertex group), so
  the tunic stays on and keeps its fitted top;
- everything below hangs as cotton-jersey cloth under gravity, collides with the trousers, the
  shoes, the mat and the floor, and drapes over the thighs and belly; a soft goal (30 % pin) draws
  it back toward its skinned shape, so the hem falls again when the hips extend;
- the modifier order is Armature → Subdivision (1) → Cloth → Solidify → Subdivision (1), so the
  cloth runs on a once-subdivided mesh (about 1,150 vertices) and the hem gets its thickness after
  the simulation.

**Seamless loops (MEDIA_SPEC §2.1):** a simulation is not periodic by itself. `render.py` bakes the
pose animation for `PERIODS` identical periods and renders only the last one, so the cloth has
settled into the periodic motion; `loop_residual` measures the remaining jump between the first
rendered frame and the frame after the last (the frame the loop wraps to).

**Not bit-reproducible:** the solver is multithreaded, so two bakes of the same source differ slightly
(ART4 measured a mean absolute difference of 7/255 between two renders of the same stretch frame).
Always render every frame of a loop, and both variants (they share the camera), from one bake: never
splice frames from two runs. The pose, props, camera and light are deterministic.
"""

from __future__ import annotations

import bpy
from mathutils import Vector

PERIODS = 3  # pose periods baked; the last one is rendered (two periods of settling)
# The trousers and shoes are the colliders (plus the mat and floor). The skin (hands on the hips) and the
# tunic top are left out: the hem caught on the fingers and stayed hiked up after the first rep.
COLLIDER_PREFIXES = ("legs_", "shoes_")


def _move_last_to(obj, index: int) -> None:
    obj.modifiers.move(len(obj.modifiers) - 1, index)


def add_collision(obj, thickness=0.004, friction=1.0) -> None:
    """Collision right after the Armature modifier, so the collider is the deformed, unsubdivided mesh."""
    if any(m.type == "COLLISION" for m in obj.modifiers):
        return
    obj.modifiers.new("Collision", "COLLISION")
    arm_idx = next((i for i, m in enumerate(obj.modifiers) if m.type == "ARMATURE"), None)
    if arm_idx is not None:
        _move_last_to(obj, arm_idx + 1)
        # A garment's Solidify runs before its Armature; its inward-facing inner shell would sit inside
        # the collision distance and pull the cloth into the leg. Thicken after the collider instead.
        solid = [i for i, m in enumerate(obj.modifiers) if m.type == "SOLIDIFY" and i < arm_idx]
        for i in reversed(solid):
            obj.modifiers.move(i, arm_idx + 1)
    obj.collision.thickness_outer = thickness
    obj.collision.thickness_inner = 0.002
    obj.collision.cloth_friction = friction
    obj.collision.damping = 0.6


def set_goal_floor(tunic, goal: float) -> None:
    """Rescales the tunic's `pin` group from GOAL_FLOOR to another soft goal below the waistband."""
    g = tunic.vertex_groups["pin"]
    for v in tunic.data.vertices:
        for ge in v.groups:
            if ge.group == g.index:
                k = (ge.weight - GOAL_FLOOR) / (1.0 - GOAL_FLOOR)
                g.add([v.index], goal + (1.0 - goal) * max(k, 0.0), "REPLACE")


def setup_tunic(arm, frame_start: int, frame_end: int, colliders_extra=(), goal: float | None = None):
    """Turns the variant's tunic skirt into simulated cloth. Returns the tunic object or None.
    `goal` overrides the soft goal below the waistband for one exercise (lying moves use less)."""
    coll = arm.users_collection[0]
    tunic = next((o for o in coll.objects if o.name.startswith("tunic_")), None)
    if tunic is None:
        return None
    if goal is not None and abs(goal - GOAL_FLOOR) > 1e-6:
        set_goal_floor(tunic, goal)
    # Rebuild the stack: Armature, Subsurf, Cloth, Solidify, Subsurf.
    solid = next((m for m in tunic.modifiers if m.type == "SOLIDIFY"), None)
    thickness = solid.thickness if solid else 0.004
    for m in list(tunic.modifiers):
        if m.type != "ARMATURE":
            tunic.modifiers.remove(m)
    pre = tunic.modifiers.new("ClothDensity", "SUBSURF")
    pre.levels = pre.render_levels = 1
    pre.quality = 1
    cloth = tunic.modifiers.new("Cloth", "CLOTH")
    s = cloth.settings
    s.quality = 8
    s.mass = 0.18  # kg per vertex group of the solver: light jersey
    s.air_damping = 1.5
    s.tension_stiffness = 12.0
    s.compression_stiffness = 12.0
    s.shear_stiffness = 6.0
    s.bending_stiffness = 0.35
    s.tension_damping = 6.0
    s.compression_damping = 6.0
    s.shear_damping = 6.0
    s.bending_damping = 0.6
    s.vertex_group_mass = "pin"
    s.pin_stiffness = 1.0
    s.use_internal_springs = False
    s.use_pressure = False
    s.time_scale = 1.0
    cs = cloth.collision_settings
    cs.collision_quality = 4
    cs.distance_min = 0.006
    cs.use_self_collision = True
    cs.self_distance_min = 0.003
    cs.vertex_group_object_collisions = ""
    cache = cloth.point_cache
    cache.frame_start = frame_start
    cache.frame_end = frame_end
    sol = tunic.modifiers.new("Thickness", "SOLIDIFY")
    sol.thickness = thickness
    sol.offset = -1
    sol.use_rim = True
    post = tunic.modifiers.new("Smooth", "SUBSURF")
    post.levels = post.render_levels = 1
    for o in coll.objects:
        if o.type == "MESH" and o.name.startswith(COLLIDER_PREFIXES):
            add_collision(o)
    for o in colliders_extra:
        add_collision(o, thickness=0.003, friction=2.0)
    return tunic


def bake(scene, frame_start: int, frame_end: int) -> float:
    """Simulates every cloth in the scene from frame_start to frame_end (stepping frame by frame,
    which fills the point caches) and returns the seconds taken."""
    import time

    t0 = time.time()
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
    return time.time() - t0


BLEND = 12  # frames at the end of the loop eased into the previous period (0.4 s)


def freeze(tunic, scene, f0: int, n: int, blend: int = BLEND, cache=None):
    """Bakes the simulated cloth of the rendered period into a new object driven by absolute shape
    keys, one per frame, and hides the simulated original.

    The last `blend` frames ease from this period's cloth into the previous period's cloth at the
    same pose; the previous period flows into this period's frame 0, so the loop wraps without a jump
    even where the cloth is not perfectly periodic (a soft drape on the floor). The body is identical
    in both periods, so only the cloth changes. The frozen object needs no point cache to render.

    `cache` (a .npz path): if it exists, its frames are used and nothing is simulated; otherwise the
    frozen frames are written there. A render resumed after an interruption then reuses the same cloth
    (the bake is not bit-reproducible, see above)."""
    import bmesh
    import pathlib

    import numpy as np

    cached = cache is not None and pathlib.Path(cache).exists()

    hidden = [m for m in tunic.modifiers if m.type in ("SOLIDIFY", "SUBSURF") and m.name != "ClothDensity"]
    for m in hidden:
        m.show_viewport = m.show_render = False

    def coords(frame):
        scene.frame_set(frame)
        deps = bpy.context.evaluated_depsgraph_get()
        ev = tunic.evaluated_get(deps)
        me = ev.to_mesh()
        out = [ev.matrix_world @ v.co for v in me.vertices]
        ev.to_mesh_clear()
        return out

    scene.frame_set(1 if cached else f0)  # topology only; frame 1 is the cloth's unsimulated start
    deps = bpy.context.evaluated_depsgraph_get()
    ev = tunic.evaluated_get(deps)
    bm = bmesh.new()
    bm.from_mesh(ev.to_mesh())
    ev.to_mesh_clear()
    me = bpy.data.meshes.new(tunic.name + "_frozen")
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    for mat in tunic.data.materials:
        me.materials.append(mat)
    obj = bpy.data.objects.new(tunic.name + "_frozen", me)
    tunic.users_collection[0].objects.link(obj)
    if cached:
        data = np.load(cache)
        frames = [[Vector(c) for c in f] for f in data["frames"]]
        raw_seam = [float(x) for x in data["raw_seam"]]
    else:
        frames = [coords(f0 + i) for i in range(n)]
        prev = {i: coords(f0 + i - n) for i in range(n - blend, n)}
        raw_seam = [(a - b).length for a, b in zip(frames[0], coords(f0 + n))]
        for i in range(n - blend, n):
            x = (i - (n - blend) + 1) / blend
            w = x * x * x * (x * (x * 6 - 15) + 10)
            frames[i] = [a.lerp(b, w) for a, b in zip(frames[i], prev[i])]
        if cache is not None:
            np.savez_compressed(cache, frames=np.array([[tuple(c) for c in f] for f in frames], dtype=np.float32),
                                raw_seam=np.array(raw_seam, dtype=np.float32))
    obj.shape_key_add(name="basis", from_mix=False)
    key = me.shape_keys
    key.use_relative = False
    for i, co in enumerate(frames):
        kb = obj.shape_key_add(name=f"f{i:04d}", from_mix=False)
        kb.interpolation = "KEY_LINEAR"
        for v, c in zip(kb.data, co):
            v.co = c
    # eval_time 10·k shows block k (block 0 is the basis); frame f0 + i shows loop frame i.
    for i in range(n + 1):
        key.eval_time = 10.0 * (1 + (i % n))
        key.keyframe_insert("eval_time", frame=f0 + i)
    if key.animation_data and key.animation_data.action:
        for fc in _fcurves(key.animation_data.action):
            for kp in fc.keyframe_points:
                kp.interpolation = "CONSTANT"
    sol = obj.modifiers.new("Thickness", "SOLIDIFY")
    sol.thickness = next((m.thickness for m in hidden if m.type == "SOLIDIFY"), 0.004)
    sol.offset = -1
    sol.use_rim = True
    sub = obj.modifiers.new("Smooth", "SUBSURF")
    sub.levels = sub.render_levels = 1
    tunic.hide_render = tunic.hide_viewport = True
    for m in list(tunic.modifiers):
        if m.type == "CLOTH":
            tunic.modifiers.remove(m)
    max_raw = max(raw_seam)
    return obj, {"max_m": round(max_raw, 4), "mean_m": round(sum(raw_seam) / len(raw_seam), 4)}


def _fcurves(action):
    """F-curves of an action (Blender 4.4+ layered actions, or the legacy list)."""
    if hasattr(action, "fcurves") and len(action.fcurves):
        return list(action.fcurves)
    out = []
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            for bag in getattr(strip, "channelbags", []):
                out.extend(bag.fcurves)
    return out


def evaluated_coords(obj, frame: int):
    bpy.context.scene.frame_set(frame)
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    mw = ev.matrix_world
    out = [mw @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return out


def loop_residual(obj, first: int, wrap: int) -> dict:
    """Largest and mean vertex distance (m) between the first rendered frame and the frame the loop
    wraps to: the cloth's jump at the seam."""
    a, b = evaluated_coords(obj, first), evaluated_coords(obj, wrap)
    dists = [(p - q).length for p, q in zip(a, b)]
    return {"max_m": round(max(dists), 4), "mean_m": round(sum(dists) / len(dists), 4)}


GOAL_FLOOR = 0.3  # soft goal below the waistband (0.10 and 0.15 left the hem hiked up on the thigh)


def pin_weights(pos_z, hip_z: float, floor: float | None = None) -> list[float]:
    """Pin (goal) weight per skirt vertex: 1 at and above the waistband, fading below the hip joint to
    a soft goal (`GOAL_FLOOR`) that draws the hem back to its skinned shape after a deep hip flexion,
    so the cloth cannot stay hiked up and each period repeats (a seamless loop)."""
    lo = GOAL_FLOOR if floor is None else floor
    out = []
    for z in pos_z:
        w = min(max((z - (hip_z - 0.035)) / 0.07, 0.0), 1.0) ** 1.5
        out.append(lo + (1.0 - lo) * w)
    return out


__all__ = ["PERIODS", "setup_tunic", "bake", "loop_residual", "pin_weights", "add_collision", "Vector"]
