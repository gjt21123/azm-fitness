"""ART3: exercise props built once in code and reused across the library (MEDIA_SPEC §4).

- `dumbbell`: a plain hex-free round dumbbell, charcoal heads and a knurl-free handle, no marks;
- `band`: one strand of a plain resistance band (a smooth tube), stretched each frame from a
  point under the shoe to the fist;
- the exercise mat lives in `scene.mat_object`.

Props are children of the variant's armature object, so the floor-contact pass moves them with
the body. Their world transform per frame comes from the solved pose (`Exercise.props`) and is
keyed like the bones, so the saved .blend plays the same motion.
"""

from __future__ import annotations

import math

import bpy
from mathutils import Matrix

import poses
from character import material

DUMBBELL_HEAD = "#3B4048"
DUMBBELL_HANDLE = "#9AA0A8"
BAND = "#E39B3A"  # one plain accent colour, no brand marks


def _cylinder(name, radius, depth, segments=24, z0=None):
    """A smooth cylinder mesh along local Z: centred, or from z0 to z0 + depth."""
    verts, faces = [], []
    lo = -depth / 2 if z0 is None else z0
    for ring, z in enumerate((lo, lo + depth)):
        for k in range(segments):
            a = 2 * math.pi * k / segments
            verts.append((radius * math.cos(a), radius * math.sin(a), z))
    for k in range(segments):
        a, b = k, (k + 1) % segments
        faces.append((a, b, segments + b, segments + a))
    faces.append(tuple(range(segments - 1, -1, -1)))
    faces.append(tuple(range(segments, 2 * segments)))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for p in me.polygons:
        p.use_smooth = len(p.vertices) == 4
    return me


def _join(name, parts):
    """Joins (mesh, Matrix, material) parts into one object."""
    import bmesh

    bm = bmesh.new()
    mats = []
    for me, M, mat in parts:
        if mat not in mats:
            mats.append(mat)
        tmp = bmesh.new()
        tmp.from_mesh(me)
        bmesh.ops.transform(tmp, matrix=M, verts=tmp.verts)
        idx = mats.index(mat)
        for f in tmp.faces:
            f.material_index = idx
        me2 = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me2)
        bm.from_mesh(me2)
        bpy.data.meshes.remove(me2)
        bpy.data.meshes.remove(me)
        tmp.free()
    out = bpy.data.meshes.new(name)
    bm.to_mesh(out)
    bm.free()
    for m in mats:
        out.materials.append(m)
    return out


def dumbbell_mesh(name):
    """About 4 kg: handle 13 cm × Ø 3.2 cm, two heads Ø 9 cm × 5.5 cm, along local X."""
    head = material("dumbbell_head", DUMBBELL_HEAD, roughness=0.45)
    handle = material("dumbbell_handle", DUMBBELL_HANDLE, roughness=0.35)
    to_x = Matrix.Rotation(math.radians(90), 4, "Y")
    parts = [(_cylinder("h", 0.016, 0.14), to_x, handle)]
    for sign in (1, -1):
        parts.append((_cylinder("w", 0.045, 0.055), Matrix.Translation((sign * 0.0975, 0, 0)) @ to_x, head))
        parts.append((_cylinder("c", 0.040, 0.008), Matrix.Translation((sign * 0.129, 0, 0)) @ to_x, head))
    me = _join(name, parts)
    return me


def band_mesh(name):
    me = _cylinder(name, 0.0065, 1.0, segments=12, z0=0.0)
    me.materials.append(material("band", BAND, roughness=0.6, sheen=0.2))
    return me


def make(kind: str, name: str, arm):
    me = dumbbell_mesh(name) if kind == "dumbbell" else band_mesh(name)
    obj = bpy.data.objects.new(name, me)
    arm.users_collection[0].objects.link(obj)
    obj.parent = arm
    obj.rotation_mode = "QUATERNION"
    if kind == "dumbbell":
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = 0.004
        mod.segments = 3
        mod.limit_method = "ANGLE"
    return obj


def bake(arm, rig, ex, frame_start=1, count=None):
    """Creates the exercise's props for this variant and keys their transforms on every frame
    (`count` frames, repeating the rep, for the cloth pre-roll)."""
    objs = {name: make(kind, f"prop_{name}_{arm.name}", arm) for name, kind in ex.prop_specs().items()}
    prev = {}
    for i in range(count or ex.frames):
        t = (i % ex.frames) / poses.FPS
        pose, c = ex.pose(rig, t)
        P = poses.solve(rig, pose)
        for name, M in ex.props(rig, P, c).items():
            o = objs[name]
            loc, rot, scale = M.decompose()
            if name in prev and prev[name].dot(rot) < 0:
                rot.negate()
            prev[name] = rot
            o.location, o.rotation_quaternion, o.scale = loc, rot, scale
            for path in ("location", "rotation_quaternion", "scale"):
                o.keyframe_insert(path, frame=frame_start + i)
    return objs
