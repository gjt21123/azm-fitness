"""ART2 3D pilot: builds one rigged, dressed character in Blender from the CC0 MakeHuman assets.

Everything visible is derived in code from the MakeHuman base mesh (hm08):
- the body shape is the base mesh plus the CC0 macro targets (sex, muscle, weight);
- the garments are offset, smoothed copies of body regions, so they share the body's skin
  weights and deform with it; body faces fully hidden under a garment are removed so the
  skin never pokes through;
- the hijab is an offset shell of the head and neck with the face oval left open;
- the armature is the CC0 MakeHuman default skeleton with its CC0 weights.

No mesh, texture or clothing asset is imported from anywhere else.
"""

from __future__ import annotations

import collections
import math

import bpy
import numpy as np
from mathutils import Vector

import mh_assets
from cloth import pin_weights as cloth_pin_weights

SCALE = 0.1  # MakeHuman units are decimetres.

# sRGB hex colours (STYLE.md §3 for ART1; AZM RP1b palette for the clothing blue).
SKIN = "#C68A62"
EYE = "#2B211D"
HAIR = "#2A1E19"
TOP_BLUE = "#3A97F7"  # AzmPalette.graphic (RP1b)
NEUTRAL = "#2E3440"  # charcoal neutral for shorts and trousers
HIJAB = "#2C4A57"  # navy family (STYLE.md §3 hijab)
SHOE = "#6E7787"
SHOE_UPPER = "#59606C"  # ART3 trainers: plain charcoal-grey upper
SHOE_SOLE = "#ECEAE6"  # and an off-white sole, no brand marks (MEDIA_SPEC §4)
SOLE = 0.014  # ART3: the body stands this high so the trainers' sole sits on the floor
FACE_SMOOTH = 5  # ART3: Laplacian passes over the face for a simpler, stylised face

VARIANTS = {
    "male": dict(sex="male", muscle=0.35, slim=0.25, top="tshirt", legs="shorts", head="hair"),
    "female": dict(sex="female", muscle=0.25, slim=0.2, top="tunic", legs="trousers", head="hijab"),
    "female_uncovered": dict(sex="female", muscle=0.25, slim=0.2, top="tunic", legs="trousers", head="bun"),
}

ARM_BONES = ("upperarm01", "upperarm02", "lowerarm01", "lowerarm02")
LEG_BONES = ("upperleg01", "upperleg02", "lowerleg01", "lowerleg02")


def srgb_to_linear(hex_colour: str) -> tuple[float, float, float, float]:
    rgb = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    return (*lin, 1.0)


# --- Mesh data (numpy, no Blender) -------------------------------------------------------


class BaseData:
    """The MakeHuman base mesh, targets, skeleton and weights, loaded once."""

    def __init__(self, cache):
        self.cache = cache
        self.verts_obj, self.faces, self.groups = mh_assets.load_obj(cache / "base.obj")
        self.n = len(self.verts_obj)
        self.skel = mh_assets.load_skeleton(cache / "default.mhskel")
        raw = mh_assets.load_weights(cache / "default_weights.mhw")
        self.weights = {b: dict(pairs) for b, pairs in raw.items()}
        self.vertex_weights = collections.defaultdict(dict)
        for bone, pairs in raw.items():
            for i, w in pairs:
                self.vertex_weights[i][bone] = w
        self.group_faces = collections.defaultdict(list)
        for fi, g in enumerate(self.groups):
            self.group_faces[g].append(fi)

    def target(self, name: str) -> np.ndarray:
        return mh_assets.load_target(self.cache / f"{name}.target", self.n)

    def shaped(self, sex: str, muscle: float, slim: float) -> np.ndarray:
        v = self.verts_obj.copy()
        for eth in ("african", "asian", "caucasian"):
            v += self.target(f"{eth}-{sex}-young") / 3.0
        v += muscle * self.target(f"universal-{sex}-young-maxmuscle-averageweight")
        v += slim * self.target(f"universal-{sex}-young-averagemuscle-minweight")
        # OBJ is Y-up, facing +Z. Blender is Z-up; the figure faces -Y and its left side is +X.
        out = np.stack([v[:, 0], -v[:, 2], v[:, 1]], axis=1) * SCALE
        body_idx = sorted({i for f in self.group_faces["body"] for i in self.faces[f]})
        floor = out[body_idx, 2].min()
        out[:, 2] -= floor - SOLE
        out[:, 1] -= out[body_idx, 1].mean()
        return out

    def dominant(self, i: int) -> str:
        vw = self.vertex_weights[i]
        return max(vw, key=vw.get) if vw else ""

    def weight_sum(self, i: int, prefixes) -> float:
        return sum(w for b, w in self.vertex_weights[i].items() if b.startswith(tuple(prefixes)))


def joint_positions(base: BaseData, verts: np.ndarray) -> dict[str, np.ndarray]:
    return {name: verts[idx].mean(axis=0) for name, idx in base.skel["joints"].items()}


def vertex_normals(verts: np.ndarray, faces: list[list[int]]) -> np.ndarray:
    normals = np.zeros_like(verts)
    for f in faces:
        p = verts[f]
        # Newell's method handles quads and triangles.
        n = np.zeros(3)
        for a, b in zip(p, np.roll(p, -1, axis=0)):
            n += np.array([(a[1] - b[1]) * (a[2] + b[2]), (a[2] - b[2]) * (a[0] + b[0]), (a[0] - b[0]) * (a[1] + b[1])])
        normals[f] += n
    lens = np.linalg.norm(normals, axis=1, keepdims=True)
    lens[lens == 0] = 1
    return normals / lens


def adjacency(faces: list[list[int]], n: int) -> list[set[int]]:
    adj = [set() for _ in range(n)]
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            adj[a].add(b)
            adj[b].add(a)
    return adj


def laplacian(verts: np.ndarray, adj: list[set[int]], idx, iters: int, factor: float = 0.5, pinned=()) -> np.ndarray:
    v = verts.copy()
    idx = [i for i in idx if adj[i] and i not in set(pinned)]
    for _ in range(iters):
        avg = np.array([v[list(adj[i])].mean(axis=0) for i in idx])
        v[idx] += factor * (avg - v[idx])
    return v


def straighten_hems(verts: np.ndarray, faces, iters: int = 24, lam: float = 0.5, mu: float = -0.53) -> np.ndarray:
    """ART4: clean hems. Taubin-smooths every open boundary loop of a garment along the loop only, so
    the zig-zag left by cutting the region on mesh faces becomes a smooth hem line without the loop
    shrinking. `faces` index into `verts`; interior vertices are untouched."""
    count = collections.Counter()
    for f in faces:
        for a, b in zip(f, list(f[1:]) + [f[0]]):
            count[(min(a, b), max(a, b))] += 1
    nbr = collections.defaultdict(set)
    for (a, b), n in count.items():
        if n == 1:
            nbr[a].add(b)
            nbr[b].add(a)
    idx = [i for i, n in nbr.items() if len(n) == 2]
    if not idx:
        return verts
    v = verts.copy()
    pairs = np.array([sorted(nbr[i]) for i in idx])
    for _ in range(iters):
        for k in (lam, mu):
            avg = (v[pairs[:, 0]] + v[pairs[:, 1]]) / 2
            v[idx] += k * (avg - v[idx])
    # Slide along the surface only: drop the normal part of each move, so a hem never gains or loses
    # its offset from the body (a hidden hem under another garment must not poke through it).
    n = vertex_normals(verts, faces)[idx]
    delta = v[idx] - verts[idx]
    v[idx] = verts[idx] + delta - n * np.sum(delta * n, axis=1, keepdims=True)
    return v


# --- Region selection ------------------------------------------------------------------


def limb_param(p: np.ndarray, a: np.ndarray, b: np.ndarray) -> float:
    """Position of p along the segment a→b (0 at a, 1 at b)."""
    ab = b - a
    return float(np.dot(p - a, ab) / np.dot(ab, ab))


def limb_radial(p, a, b):
    """Returns (t, radial unit vector, radius) of p relative to the axis a→b."""
    ab = b - a
    t = np.dot(p - a, ab) / np.dot(ab, ab)
    foot = a + t * ab
    r = p - foot
    rl = np.linalg.norm(r)
    return t, (r / rl if rl > 1e-9 else r), rl


class Regions:
    """Per-vertex garment regions on the shaped body, from skin weights and limb positions."""

    def __init__(self, base: BaseData, verts: np.ndarray, joints: dict):
        self.base, self.v, self.j = base, verts, joints
        self.body = sorted({i for f in base.group_faces["body"] for i in base.faces[f]})
        self.body_set = set(self.body)

    def joint(self, name):
        return self.j[name]

    def side(self, i):
        return "L" if self.v[i, 0] > 0 else "R"

    def arm_t(self, i):
        s = self.side(i)
        return limb_param(self.v[i], self.joint(f"upperarm01.{s}____head"), self.joint(f"wrist.{s}____head"))

    def leg_t(self, i):
        s = self.side(i)
        return limb_param(self.v[i], self.joint(f"upperleg01.{s}____head"), self.joint(f"foot.{s}____head"))

    def w(self, i, prefixes):
        return self.base.weight_sum(i, prefixes)

    def torso(self, i, neck_cut: float) -> bool:
        """Trunk skin below the neckline, excluding arms past the shoulder and the legs."""
        arm = self.w(i, ("upperarm", "lowerarm", "wrist", "finger", "metacarpal"))
        leg = self.w(i, ("upperleg", "lowerleg", "foot", "toe"))
        head = self.w(i, ("neck", "head", "jaw", "eye", "oculi", "special", "levator", "oris", "orbicularis", "risorius", "tongue"))
        z = self.v[i, 2]
        return arm < 0.5 and leg < 0.5 and head < 0.35 and z < neck_cut

    def sleeve(self, i, t_end: float) -> bool:
        arm = self.w(i, ("upperarm", "lowerarm", "wrist", "shoulder", "clavicle"))
        return arm >= 0.5 and self.arm_t(i) <= t_end

    def legwear(self, i, t_end: float, waist_z: float) -> bool:
        leg = self.w(i, ("upperleg", "lowerleg", "pelvis", "root"))
        hand = self.w(i, ("wrist", "finger", "metacarpal", "lowerarm"))
        return hand < 0.2 and self.v[i, 2] <= waist_z and leg + self.w(i, ("spine05", "spine04")) >= 0.5 and self.leg_t(i) <= t_end

    def foot(self, i) -> bool:
        return self.w(i, ("foot", "toe")) >= 0.35 or (self.w(i, ("lowerleg02",)) > 0.3 and self.v[i, 2] < 0.09)


# --- Blender object helpers --------------------------------------------------------------


# ART4 look: flatter, crisper shading. Each material mixes a Toon diffuse (a crisp terminator and
# a near-flat lit side) into the Principled BSDF (ART3's soft gradient and a little specular).
TOON_MIX = 0.9  # 0 = ART3's soft look
TOON_SIZE = 0.55  # lit-area size of the Toon BSDF (0..1)
TOON_SMOOTH = 0.12  # softness of the terminator


def material(name: str, hex_colour: str, roughness=0.75, sheen=0.0, subsurface=0.0, toon=None):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    colour = srgb_to_linear(hex_colour)
    bsdf.inputs["Base Color"].default_value = colour
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    if sheen:
        bsdf.inputs["Sheen Weight"].default_value = sheen
        bsdf.inputs["Sheen Roughness"].default_value = 0.6
    if subsurface:
        bsdf.inputs["Subsurface Weight"].default_value = subsurface
        bsdf.inputs["Subsurface Radius"].default_value = (0.9, 0.35, 0.2)
        bsdf.inputs["Subsurface Scale"].default_value = 0.012
    mix_amount = TOON_MIX if toon is None else toon
    if mix_amount > 0:
        out = nt.nodes["Material Output"]
        tb = nt.nodes.new("ShaderNodeBsdfToon")
        tb.component = "DIFFUSE"
        tb.inputs["Color"].default_value = colour
        tb.inputs["Size"].default_value = TOON_SIZE
        tb.inputs["Smooth"].default_value = TOON_SMOOTH
        mix = nt.nodes.new("ShaderNodeMixShader")
        mix.inputs["Fac"].default_value = mix_amount
        nt.links.new(bsdf.outputs["BSDF"], mix.inputs[1])
        nt.links.new(tb.outputs["BSDF"], mix.inputs[2])
        nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def mesh_object(name, verts, faces, collection, mat, base: BaseData, keep_index, armature, subdiv=1, solidify=0.0,
                weights=None, hems=False):
    """Creates a skinned mesh from a subset of base-mesh vertices (keep_index maps new→old).
    `hems` straightens the open edges (ART4) before the mesh is built."""
    if hems:
        verts = straighten_hems(np.asarray(verts, dtype=float), faces)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in verts], [], faces)
    me.update()
    for poly in me.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    collection.objects.link(obj)
    obj.data.materials.append(mat)
    groups = {}
    weights = weights or base.vertex_weights
    for new_i, old_i in enumerate(keep_index):
        for bone, w in weights[old_i].items():
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([new_i], w, "REPLACE")
    if solidify:
        mod = obj.modifiers.new("Thickness", "SOLIDIFY")
        mod.thickness = solidify
        mod.offset = -1
        mod.use_rim = True
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = armature
    mod.use_deform_preserve_volume = True
    if subdiv:
        mod = obj.modifiers.new("Smooth", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    obj.parent = armature
    return obj


def submesh(base: BaseData, face_ids, positions):
    used = sorted({i for f in face_ids for i in base.faces[f]})
    remap = {old: new for new, old in enumerate(used)}
    faces = [[remap[i] for i in base.faces[f]] for f in face_ids]
    return positions[used], faces, used


def build_armature(name, base: BaseData, joints, collection):
    arm_data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, arm_data)
    collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    bones = base.skel["bones"]
    for bname, spec in bones.items():
        eb = arm_data.edit_bones.new(bname)
        eb.head = Vector(joints[spec["head"]])
        tail = Vector(joints[spec["tail"]])
        if (tail - eb.head).length < 1e-4:
            tail = eb.head + Vector((0, 0, 0.01))
        eb.tail = tail
        plane = spec.get("rotation_plane")
        if plane and plane in base.skel["planes"]:
            a, b, c = (Vector(joints[j]) for j in base.skel["planes"][plane])
            normal = (b - a).cross(c - b)
            if normal.length > 1e-6:
                eb.align_roll(normal.normalized())
    for bname, spec in bones.items():
        if spec["parent"]:
            arm_data.edit_bones[bname].parent = arm_data.edit_bones[spec["parent"]]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.show_in_front = False
    return arm


# --- Garments --------------------------------------------------------------------------


def inflate_limb(pos, idx, a, b, min_r, base_offset, normals):
    """Pushes vertices away from the limb axis a→b to at least min_r(t), plus a cloth offset."""
    out = pos.copy()
    for i in idx:
        t, radial, r = limb_radial(pos[i], a, b)
        target = max(r + base_offset, min_r(min(max(t, 0.0), 1.0)))
        out[i] = pos[i] + radial * (target - r) if r > 1e-6 else pos[i] + normals[i] * base_offset
    return out


def garment(name, base, pos, normals, adj, region_faces, offset, smooth_iters, collection, mat, armature,
            shaper=None, solidify=0.004, weights=None):
    face_ids = list(region_faces)
    used = sorted({i for f in face_ids for i in base.faces[f]})
    shaped = pos.copy()
    shaped[used] = pos[used] + normals[used] * offset
    if shaper:
        shaped = shaper(shaped, used)
    if smooth_iters:
        shaped = laplacian(shaped, adj, used, smooth_iters, 0.5)
        # Re-inflate after smoothing so the cloth does not shrink into the body.
        for i in used:
            d = shaped[i] - pos[i]
            if np.dot(d, normals[i]) < offset * 0.8:
                shaped[i] += normals[i] * (offset * 0.8 - np.dot(d, normals[i]))
    verts, faces, keep = submesh(base, face_ids, shaped)
    return (mesh_object(name, verts, faces, collection, mat, base, keep, armature, subdiv=1, solidify=solidify,
                        weights=weights, hems=True), set(used))


def faces_where(base, face_ids, pred, frac=1.0):
    out = []
    for f in face_ids:
        fv = base.faces[f]
        hits = sum(1 for i in fv if pred(i))
        if hits >= frac * len(fv):
            out.append(f)
    return out


def build(variant: str, base: BaseData, scene_collection=None):
    """Builds the variant's armature, body and garments in a new collection. Returns the armature."""
    spec = VARIANTS[variant]
    coll = bpy.data.collections.new(f"azm_{variant}")
    (scene_collection or bpy.context.scene.collection).children.link(coll)
    pos = base.shaped(spec["sex"], spec["muscle"], spec["slim"])
    joints = joint_positions(base, pos)
    pos = stylise_face(base, pos, joints)
    arm = build_armature(f"rig_{variant}", base, joints, coll)
    reg = Regions(base, pos, joints)
    body_faces = base.group_faces["body"]
    normals = vertex_normals(pos, [base.faces[f] for f in body_faces])
    adj = adjacency([base.faces[f] for f in body_faces], base.n)

    neck_z = joints["neck01____head"][2] - 0.01
    waist_z = joints["spine03____head"][2]
    hidden: set[int] = set()

    cloth_top = material(f"top_{variant}", TOP_BLUE, roughness=0.8, sheen=0.4)
    cloth_legs = material(f"legs_{variant}", NEUTRAL, roughness=0.85, sheen=0.4)
    shoe_mat = material("shoe_upper", SHOE_UPPER, roughness=0.65, sheen=0.3)

    # Shoes: the foot and toes, smoothed so the toes disappear.
    shoe_faces = faces_where(base, body_faces, reg.foot, 0.5)
    shoe_obj, shoe_used = garment(f"shoes_{variant}", base, pos, normals, adj, shoe_faces, 0.007, 16, coll, shoe_mat,
                                  arm, solidify=0.0, weights=toe_box_weights(base))
    trainers(shoe_obj)
    hidden |= shoe_used

    if spec["legs"] == "shorts":
        legs_faces = faces_where(base, body_faces, lambda i: reg.legwear(i, 0.56, waist_z + 0.02), 0.75)
        legs_offset, min_r = 0.012, lambda t: 0.075 - 0.02 * t
    else:
        legs_faces = faces_where(base, body_faces, lambda i: reg.legwear(i, 0.985, waist_z + 0.02), 0.75)
        legs_offset, min_r = 0.014, lambda t: 0.085 - 0.03 * t

    def legs_shaper(p, used):
        out = p
        for s in "LR":
            a, b = joints[f"upperleg01.{s}____head"], joints[f"foot.{s}____head"]
            ids = [i for i in used if reg.side(i) == s and reg.leg_t(i) > 0.12]
            out = inflate_limb(out, ids, a, b, min_r, 0.0, normals)
        return out

    _, legs_used = garment(f"legs_{variant}", base, pos, normals, adj, legs_faces, legs_offset, 4, coll, cloth_legs,
                           arm, shaper=legs_shaper)
    hidden |= legs_used

    if spec["top"] == "tshirt":
        sleeve_end, top_offset = 0.24, 0.010
    else:
        sleeve_end, top_offset = 0.93, 0.014
    top_faces = faces_where(base, body_faces, lambda i: reg.torso(i, neck_z) or reg.sleeve(i, sleeve_end), 0.75)

    def top_shaper(p, used):
        out = p
        for s in "LR":
            a, b = joints[f"upperarm01.{s}____head"], joints[f"wrist.{s}____head"]
            ids = [i for i in used if reg.w(i, ("upperarm", "lowerarm")) > 0.5 and reg.side(i) == s]
            out = inflate_limb(out, ids, a, b, lambda t: 0.05 - 0.012 * t, 0.0, normals)
        if spec["top"] == "tunic":
            # ART4: the tunic body flares from the waist to the hips over the skirt's waistband, so the
            # top and the skirt read as one garment (no ledge where the skirt starts).
            hip_z = joints["upperleg01.L____head"][2]
            out = out.copy()
            for i in used:
                if reg.w(i, ("upperarm", "lowerarm")) > 0.5:
                    continue
                t = min(max((waist_z - pos[i, 2]) / max(waist_z - hip_z, 1e-3), 0.0), 1.0)
                out[i] = out[i] + normals[i] * 0.018 * t * t * (3 - 2 * t)
        return out

    _, top_used = garment(f"top_{variant}", base, pos, normals, adj, top_faces, top_offset, 4, coll, cloth_top, arm,
                          shaper=top_shaper)
    hidden |= top_used

    if spec["top"] == "tunic":
        # The tunic skirt: the MakeHuman skirt helper, cut at mid-thigh and worn over the trousers.
        skirt_faces = base.group_faces["helper-skirt"]
        hip_z = joints["upperleg01.L____head"][2]
        skirt_faces = [f for f in skirt_faces if min(pos[i, 2] for i in base.faces[f]) > hip_z - 0.24]
        sk_used = sorted({i for f in skirt_faces for i in base.faces[f]})
        sk_pos = pos.copy()
        centre = np.array([0.0, pos[sk_used, 1].mean(), 0.0])
        top_z = max(pos[i, 2] for i in sk_used)
        for i in sk_used:
            radial = pos[i] - centre
            radial[2] = 0
            drop = min(max((hip_z - pos[i, 2]) / 0.24, 0.0), 1.0)
            # ART4: the waistband tapers in under the tunic top (offset 0.014), so its edge leaves no ledge.
            tuck = min(max((top_z - pos[i, 2]) / 0.07, 0.0), 1.0)
            off = 0.011 + (0.026 + 0.004 * drop - 0.011) * tuck
            sk_pos[i] = pos[i] + radial / max(np.linalg.norm(radial), 1e-6) * off
        # The back of the hem hangs from the pelvis; the front rides on the thighs; the sides blend.
        # ART4: below the waistband this is only the cloth's starting shape; `cloth.py` simulates it.
        pin = dict(zip(sk_used, cloth_pin_weights([pos[i, 2] for i in sk_used], hip_z)))
        sk_weights = {}
        for i in sk_used:
            radial = pos[i] - centre
            radial[2] = 0
            front = -radial[1] / max(np.linalg.norm(radial), 1e-6)
            drop = min(max((hip_z + 0.06 - pos[i, 2]) / 0.30, 0.0), 1.0)
            share = (0.45 + 0.55 * max(front, 0.0) ** 0.7) * drop
            share *= 1.0 - pin[i]  # ART4: the pinned waistband follows the trunk, not the thighs
            mixed = {b: w * share for b, w in base.vertex_weights[i].items()}
            mixed["root"] = mixed.get("root", 0.0) + (1.0 - share)
            sk_weights[i] = mixed
        verts, faces, keep = submesh(base, skirt_faces, sk_pos)
        tunic = mesh_object(f"tunic_{variant}", verts, faces, coll, cloth_top, base, keep, arm, subdiv=1,
                            solidify=0.004, weights=sk_weights, hems=True)
        pin_group = tunic.vertex_groups.new(name="pin")
        for new_i, old_i in enumerate(keep):
            pin_group.add([new_i], pin[old_i], "REPLACE")

    head_faces_pred = None
    if spec["head"] in ("hair", "bun"):
        build_hair(variant, base, reg, pos, normals, adj, joints, coll, arm, bun=spec["head"] == "bun")
    elif spec["head"] == "hijab":
        head_faces_pred = build_hijab(variant, base, reg, pos, normals, adj, joints, coll, arm)

    # Eyes (helper eyeballs) so the sockets are closed.
    eye_faces = base.group_faces["helper-l-eye"] + base.group_faces["helper-r-eye"]
    verts, faces, keep = submesh(base, eye_faces, pos)
    mesh_object(f"eyes_{variant}", verts, faces, coll, material("eye", EYE, roughness=0.3), base, keep, arm, subdiv=1)

    # Body: drop faces fully hidden under clothing (shrunk by two rings so hems stay closed).
    inner = set(hidden)
    for _ in range(2):
        edge = {i for i in inner if any(n not in inner for n in adj[i])}
        inner -= edge
    keep_faces = [f for f in body_faces if not all(i in inner for i in base.faces[f])]
    if head_faces_pred:
        keep_faces = [f for f in keep_faces if not head_faces_pred(f)]
    verts, faces, keep = submesh(base, keep_faces, pos)
    mesh_object(f"body_{variant}", verts, faces, coll, material("skin", SKIN, roughness=0.55, subsurface=0.15), base,
                keep, arm, subdiv=1)
    arm["azm_variant"] = variant
    return arm


def toe_box_weights(base: BaseData):
    """ART3: the five toes bend as one toe box (the middle toe's first joint), as a shoe does."""
    out = collections.defaultdict(dict)
    for i, vw in base.vertex_weights.items():
        merged = {}
        for b, w in vw.items():
            if b.startswith("toe"):
                b = "toe3-1." + b.rsplit(".", 1)[1]
            merged[b] = merged.get(b, 0.0) + w
        out[i] = merged
    return out


def toe_box(verts):
    """Replaces the toes ahead of the ball of the foot with a smooth, rounded toe box: every
    cross-section becomes a half-ellipse that narrows and lowers toward the tip."""
    ys = [v.co.y for v in verts]
    tip_y = min(ys)  # the figure faces -Y
    ball_y = tip_y + 0.075
    near = [v for v in verts if abs(v.co.y - ball_y) < 0.012]
    xc = sum(v.co.x for v in near) / len(near)
    w0 = max(abs(v.co.x - xc) for v in near)
    h0 = max(v.co.z for v in near)
    for v in verts:
        if v.co.y >= ball_y:
            continue
        t = (ball_y - v.co.y) / (ball_y - tip_y)
        a = w0 * math.sqrt(max(1.0 - 0.75 * t ** 2.2, 0.02))
        top = 0.0015 + (h0 - 0.0015) * (1.0 - 0.45 * t ** 1.6)
        b = (top - 0.0015) / 2
        zc = 0.0015 + b
        dx, dz = (v.co.x - xc) / a, (v.co.z - zc) / b
        r = math.hypot(dx, dz) or 1.0
        v.co.x = xc + a * dx / r
        v.co.z = zc + b * dz / r


def trainers(obj):
    """ART3: turns the smoothed foot shell into a plain trainer with a flat, slightly wider sole."""
    me = obj.data
    top = SOLE + 0.022
    for sign in (1, -1):
        side = [v for v in me.vertices if v.co.x * sign > 0]
        toe_box(side)
        xc = sum(v.co.x for v in side) / len(side)
        for v in side:
            z = v.co.z
            if z < top:
                k = 1.0 - z / top
                if z < SOLE + 0.004:  # flatten the bottom onto the floor
                    v.co.z = 0.0015
                v.co.x += (v.co.x - xc) * 0.06 * k  # the sole is a little wider than the upper
    sole = material("shoe_sole", SHOE_SOLE, roughness=0.7)
    me.materials.append(sole)
    sole_v, upper_v = set(), set()
    for poly in me.polygons:
        zs = [me.vertices[i].co.z for i in poly.vertices]
        if sum(zs) / len(zs) < SOLE + 0.010:
            poly.material_index = 1
            sole_v.update(poly.vertices)
        else:
            upper_v.update(poly.vertices)
    # ART4: a clean sole line. The vertices shared by the sole and the upper go to one height, so the
    # material edge is level instead of following the faces' zig-zag (visible with the crisper shading).
    for i in sole_v & upper_v:
        me.vertices[i].co.z = SOLE + 0.010
    me.update()


def stylise_face(base: BaseData, pos: np.ndarray, joints) -> np.ndarray:
    """ART3: softens the eyes, lips and nostrils into a simpler face (the reference figures read as
    clean, stylised faces); the head outline and the nose bridge stay."""
    if not FACE_SMOOTH:
        return pos
    reg = Regions(base, pos, joints)
    lm = HeadLandmarks(reg, pos, joints)
    face = [i for i in reg.body if lm.in_face(i, 0.012) and reg.w(i, ("head", "jaw", "eye", "oculi", "levator",
                                                                       "oris", "orbicularis", "risorius")) > 0.3]
    body_faces = base.group_faces["body"]
    adj = adjacency([base.faces[f] for f in body_faces], base.n)
    face_set = set(face)
    edge = {i for i in face if any(n not in face_set for n in adj[i])}
    return laplacian(pos, adj, face, FACE_SMOOTH, 0.45, pinned=edge)


class HeadLandmarks:
    """Heights and the face oval on the shaped head, from the rig joints and the body vertices."""

    def __init__(self, reg, pos, joints):
        self.centre = joints["head____head"]
        self.top_z = pos[reg.body, 2].max()
        self.chin_z = joints["jaw____tail"][2] if "jaw____tail" in joints else self.centre[2] - 0.05
        self.neck_base_z = joints["neck01____head"][2]
        self.nape_z = joints["neck03____head"][2]
        self.shoulder_z = joints["upperarm01.L____head"][2]
        head_ids = [i for i in reg.body if pos[i, 2] > self.chin_z]
        self.front_y = pos[head_ids, 1].min()
        self.back_y = pos[head_ids, 1].max()
        self.brow_z = joints["oculi01.L____head"][2] + 0.022 if "oculi01.L____head" in joints else self.centre[2] + 0.06
        self.pos = pos

    def in_face(self, i, margin=0.0):
        x, y, z = self.pos[i]
        lo, hi = self.chin_z - 0.012 - margin, self.brow_z + margin
        cz, hz, hx = (lo + hi) / 2, (hi - lo) / 2, 0.056 + margin
        return y < self.front_y + 0.07 and (x / hx) ** 2 + ((z - cz) / hz) ** 2 < 1.0

    def depth(self, i):
        """0 at the front of the face, 1 at the back of the head."""
        return (self.pos[i, 1] - self.front_y) / (self.back_y - self.front_y)


def shell(name, base, pos, normals, adj, faces, offset_fn, smooth, coll, mat, arm, min_offset, solidify=0.004):
    used = sorted({i for f in faces for i in base.faces[f]})
    out = pos.copy()
    for i in used:
        out[i] = pos[i] + normals[i] * offset_fn(i)
    out = laplacian(out, adj, used, smooth, 0.5)
    for i in used:
        d = np.dot(out[i] - pos[i], normals[i])
        if d < min_offset:
            out[i] += normals[i] * (min_offset - d)
    verts, f2, keep = submesh(base, faces, out)
    mesh_object(name, verts, f2, coll, mat, base, keep, arm, subdiv=1, solidify=solidify, hems=True)
    return set(used)


def build_hair(variant, base, reg, pos, normals, adj, joints, coll, arm, bun=False):
    """Short hair (or hair gathered into a low bun) as a shell over the scalp."""
    lm = HeadLandmarks(reg, pos, joints)
    ear_z = lm.brow_z - 0.045

    def scalp(i):
        if reg.w(i, ("head",)) < 0.4 or lm.in_face(i, 0.01):
            return False
        x, y, z = pos[i]
        d = lm.depth(i)
        if z > lm.brow_z + 0.012:
            return d > 0.04 or z > lm.brow_z + 0.03
        if d > 0.55:  # back of the head down to the nape
            return z > lm.nape_z + 0.01
        return d > 0.38 and z > ear_z  # sideburn area above the ear

    faces = faces_where(base, base.group_faces["body"], scalp, 0.75)
    hair_mat = material("hair", HAIR, roughness=0.9)
    shell(f"hair_{variant}", base, pos, normals, adj, faces, lambda i: 0.007 if pos[i, 2] > lm.brow_z else 0.004,
          3, coll, hair_mat, arm, 0.003, solidify=0.003)
    if bun:
        # A low bun at the back of the head, skinned rigidly to the head bone.
        centre = np.array([0.0, lm.back_y + 0.025, lm.brow_z - 0.035])
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=24, ring_count=12)
        tmp = bpy.context.active_object
        verts = [np.array(v.co) * np.array([0.045, 0.036, 0.038]) + centre for v in tmp.data.vertices]
        faces_b = [list(p.vertices) for p in tmp.data.polygons]
        bpy.data.objects.remove(tmp)
        me = bpy.data.meshes.new(f"bun_{variant}")
        me.from_pydata([tuple(v) for v in verts], [], faces_b)
        for poly in me.polygons:
            poly.use_smooth = True
        obj = bpy.data.objects.new(f"bun_{variant}", me)
        coll.objects.link(obj)
        obj.data.materials.append(hair_mat)
        obj.vertex_groups.new(name="head").add(list(range(len(verts))), 1.0, "REPLACE")
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        obj.parent = arm


def build_hijab(variant, base, reg, pos, normals, adj, joints, coll, arm):
    """A fitted sports hijab: an offset shell over the head, neck and upper shoulders, face open."""
    lm = HeadLandmarks(reg, pos, joints)

    def covered(i):
        z = pos[i, 2]
        if lm.in_face(i):
            return False
        if z > lm.neck_base_z - 0.005:
            return reg.w(i, ("upperarm", "lowerarm")) < 0.3
        # The collar drapes over the top of the shoulders, chest and upper back.
        return z > lm.shoulder_z - 0.03 and abs(pos[i, 0]) < 0.15 and reg.w(i, ("upperarm",)) < 0.2

    def offset(i):
        z = pos[i, 2]
        if z < lm.chin_z:
            return 0.010
        if z > lm.brow_z - 0.03 and lm.depth(i) > 0.55:
            return 0.024  # volume over the gathered hair at the back of the head
        return 0.013

    faces = faces_where(base, base.group_faces["body"], covered, 0.5)
    used = sorted({i for f in faces for i in base.faces[f]})
    # Over the skull the cloth follows a smooth ellipsoid around the head, so the ears and the
    # hair volume disappear under it; toward the face opening it hugs the face edge.
    head_ids = [i for i in reg.body if pos[i, 2] > lm.chin_z and reg.w(i, ("head",)) > 0.3]
    hp = pos[head_ids]
    lo, hi = np.percentile(hp, 1, axis=0), np.percentile(hp, 99, axis=0)
    centre = (lo + hi) / 2
    axes = (hi - lo) / 2
    # Skull width above the ears, so the ears do not set the ellipsoid.
    skull = [i for i in head_ids if pos[i, 2] > lm.brow_z + 0.03]
    axes[0] = np.percentile(np.abs(pos[skull, 0] - centre[0]), 99) * 1.04
    ears = {i for i in head_ids if abs(pos[i, 0] - centre[0]) > axes[0] * 0.86 and pos[i, 2] < lm.brow_z + 0.02}
    out = pos.copy()
    for i in used:
        out[i] = pos[i] + normals[i] * offset(i)
        if pos[i, 2] > lm.chin_z - 0.03:
            v = pos[i] - centre
            r = np.linalg.norm(v)
            direction = v / r
            r_e = 1.0 / math.sqrt(float(np.sum((direction / axes) ** 2)))
            blend = min(max((lm.depth(i) - 0.12) / 0.25, 0.0), 1.0)
            if pos[i, 2] < lm.chin_z:
                blend *= (pos[i, 2] - (lm.chin_z - 0.03)) / 0.03
            r_t = r + offset(i)
            if i in ears:
                out[i] = centre + direction * (r_e + 0.016)
            else:
                out[i] = centre + direction * max(r_t, (1 - blend) * r_t + blend * (r_e + 0.012))
    out = laplacian(out, adj, used, 14, 0.5)
    for i in used:
        if i in ears:
            continue
        dd = np.dot(out[i] - pos[i], normals[i])
        if dd < 0.008:
            out[i] += normals[i] * (0.008 - dd)
    verts, f2, keep = submesh(base, faces, out)
    mesh_object(f"hijab_{variant}", verts, f2, coll, material("hijab", HIJAB, roughness=0.85, sheen=0.4), base, keep,
                arm, subdiv=1, solidify=0.004, hems=True)
    inner = set(used)
    for _ in range(2):
        inner -= {i for i in inner if any(n not in inner for n in adj[i])}
    return lambda f: all(i in inner for i in base.faces[f])
