"""ART2 3D pilot: exercise poses authored as joint-angle tables, solved onto the CC0 rig.

The key poses reuse ART1's coach table (docs/design/art-pilot/STYLE.md §6) so a coach checks
one set of numbers for both pilots. Every frame is solved in code:

- sagittal forward kinematics from the planted contact (feet in the squat; balls of the feet
  and hands in the push-up), using each variant's own segment lengths, so the male and female
  models perform the identical angles and timing (MEDIA_SPEC §4 "التطابق");
- a two-bone IK for the push-up arms with the elbows pointing back and out;
- eased timing (smootherstep), and simple secondary motion: arm follow-through, a trunk settle
  after each turnaround, and a head that trails the trunk.

World axes: Z up, the figure faces -Y (frame right in the side view, MEDIA_SPEC §3.1), and its
left side is +X. An angle `a` in the side plane is measured from vertical-up, positive forward.
"""

from __future__ import annotations

import math

from mathutils import Matrix, Quaternion, Vector

FPS = 30
F = Vector((0, -1, 0))  # forward
Z = Vector((0, 0, 1))
X = Vector((1, 0, 0))


def d(a_deg: float) -> Vector:
    a = math.radians(a_deg)
    return F * math.sin(a) + Z * math.cos(a)


def smootherstep(x: float) -> float:
    x = min(max(x, 0.0), 1.0)
    return x * x * x * (x * (x * 6 - 15) + 10)


def quad3(p: float, top: float, mid: float, bottom: float) -> float:
    """Quadratic through (0, top), (0.5, mid), (1, bottom)."""
    return top * (1 - p) * (1 - 2 * p) + mid * 4 * p * (1 - p) + bottom * p * (2 * p - 1)


def rep_progress(t: float, holds: tuple[float, float, float, float]) -> float:
    """0 at the start position, 1 at the turnaround. holds = (hold_start, out, hold_turn, back) in s."""
    period = sum(holds)
    t %= period
    h0, out, h1, back = holds
    if t < h0:
        return 0.0
    if t < h0 + out:
        return smootherstep((t - h0) / out)
    if t < h0 + out + h1:
        return 1.0
    return 1.0 - smootherstep((t - h0 - out - h1) / back)


def settle(t: float, events: list[tuple[float, float]], period: float, tau=0.18, freq=2.2) -> float:
    """Damped wobble after each event (time, amplitude in degrees): the trunk settling."""
    total = 0.0
    for t0, amp in events:
        dt = (t - t0) % period
        total += amp * math.exp(-dt / tau) * math.sin(2 * math.pi * freq * dt)
    return total


def basis(u: Vector, f: Vector) -> Matrix:
    u = u.normalized()
    f = (f - u * f.dot(u)).normalized()
    return Matrix((u, f, u.cross(f))).transposed()


def map_dirs(u_rest: Vector, f_rest: Vector, u_t: Vector, f_t: Vector) -> Matrix:
    """World rotation taking (u_rest, f_rest) to (u_t, f_t)."""
    return basis(u_t, f_t) @ basis(u_rest, f_rest).transposed()


def keep_lateral(u_rest: Vector, u_t: Vector) -> Matrix:
    """Rotation taking u_rest to u_t while the lateral axis (X) stays lateral: a sagittal hinge."""
    return map_dirs(u_rest, X.cross(u_rest), u_t, X.cross(u_t))


def swing_twist(q: Quaternion, axis: Vector) -> float:
    """Twist angle (rad) of rotation q about axis."""
    proj = Vector((q.x, q.y, q.z)).dot(axis)
    twist = Quaternion((q.w, *(axis * proj)))
    twist.normalize()
    angle = 2 * math.atan2(Vector((twist.x, twist.y, twist.z)).length, twist.w)
    if Vector((twist.x, twist.y, twist.z)).dot(axis) < 0:
        angle = -angle
    return angle


class Rig:
    """Rest data of a built armature (armature space = world; the armature sits at the origin)."""

    def __init__(self, arm):
        self.arm = arm
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in arm.data.bones}
        self.order = []
        seen = set()

        def visit(b):
            if b.name in seen:
                return
            seen.add(b.name)
            self.order.append(b.name)
            for c in b.children:
                visit(c)

        for b in arm.data.bones:
            if b.parent is None:
                visit(b)
        self.head = {b.name: b.head_local.copy() for b in arm.data.bones}
        self.tail = {b.name: b.tail_local.copy() for b in arm.data.bones}

    def j(self, bone: str) -> Vector:
        return self.head[bone].copy()

    def mid(self, a: str, b: str) -> Vector:
        return (self.head[a] + self.head[b]) / 2

    # Rest landmarks
    def hip(self, s):
        return self.j(f"upperleg01.{s}")

    def knee(self, s):
        return self.j(f"lowerleg01.{s}")

    def ankle(self, s):
        return self.j(f"foot.{s}")

    def ball(self, s):
        return self.tail[f"foot.{s}"].copy()

    def shoulder(self, s):
        return self.j(f"upperarm01.{s}")

    def elbow(self, s):
        return self.j(f"lowerarm01.{s}")

    def wrist(self, s):
        return self.j(f"wrist.{s}")

    def hand_tip(self, s):
        return self.head[f"finger3-1.{s}"].copy()

    def elbow_flex_dir(self, s) -> Vector:
        """Side the forearm bends toward, from the slight elbow bend of the rest pose."""
        u = (self.elbow(s) - self.shoulder(s)).normalized()
        w = self.wrist(s) - self.elbow(s)
        f = w - u * w.dot(u)
        if f.length < 1e-4:
            raise ValueError("rest arm is straight; cannot infer the elbow hinge")
        return f.normalized()

    def palm_normal(self, s) -> Vector:
        """Unit normal on the palm side of the hand (the side the fingers curl toward)."""
        u = (self.hand_tip(s) - self.wrist(s)).normalized()
        across = self.head[f"finger2-1.{s}"] - self.head[f"finger5-1.{s}"]
        n = u.cross(across).normalized()
        tip = self.tail[f"finger3-3.{s}"] - self.head[f"finger3-1.{s}"]
        curl = tip - u * tip.dot(u)
        return n if n.dot(curl) > 0 else -n


class Pose:
    def __init__(self):
        self.delta: dict[str, Matrix] = {}  # world rotation applied to the bone's rest orientation
        self.rel: dict[str, Matrix] = {}  # rotation (in rest world axes) on top of the parent's motion
        self.root_loc: Vector | None = None


def solve(rig: Rig, pose: Pose) -> dict[str, Matrix]:
    """Armature-space matrices for every bone; bones without a delta follow their parent."""
    P: dict[str, Matrix] = {}
    for name in rig.order:
        B = rig.rest[name]
        par = rig.parent[name]
        inherited = P[par] @ rig.rest[par].inverted() @ B if par else B.copy()
        delta = pose.delta.get(name)
        if name in pose.rel:
            parent_delta = (P[par].to_3x3() @ rig.rest[par].to_3x3().inverted()) if par else Matrix.Identity(3)
            delta = parent_delta @ pose.rel[name]
        if delta is not None:
            rot = (delta @ B.to_3x3()).to_4x4()
            loc = inherited.to_translation()
            if par is None and pose.root_loc is not None:
                loc = pose.root_loc
            P[name] = Matrix.Translation(loc) @ rot
        else:
            P[name] = inherited
    return P


def to_basis(rig: Rig, P: dict[str, Matrix]) -> dict[str, Matrix]:
    out = {}
    for name in rig.order:
        B = rig.rest[name]
        par = rig.parent[name]
        if par:
            out[name] = (rig.rest[par].inverted() @ B).inverted() @ P[par].inverted() @ P[name]
        else:
            out[name] = B.inverted() @ P[name]
    return out


def place_root(rig: Rig, pose: Pose, R: Matrix, hip_target_mid: Vector):
    """Sets the root rotation R and the location that puts the hip-joint midpoint at the target."""
    h0 = rig.j("root")
    hip_mid = rig.mid("upperleg01.L", "upperleg01.R")
    pose.delta["root"] = R
    # The root's matrix is T(t) R Rot0, so a rest point x moves to R (x - h0) + t.
    pose.root_loc = hip_target_mid - R @ (hip_mid - h0)


def trunk_chain(pose: Pose, lean: float, curl: float, head_ext: float, extra: Matrix | None = None):
    """Pelvis and lumbar take the lean; the thoracic spine adds the curl; the head extends."""
    R = Matrix.Rotation(math.radians(lean), 3, "X")
    if extra is not None:
        R = extra @ R
    pose.delta["root"] = R
    upper = Matrix.Rotation(math.radians(curl), 3, "X") @ R
    pose.delta["spine02"] = upper
    pose.delta["head"] = Matrix.Rotation(math.radians(-head_ext), 3, "X") @ upper
    return R


def arm_hinge(rig, pose, s, u_upper, u_fore, f_hint):
    """Upper arm and forearm deltas for target directions, keeping the elbow a hinge."""
    u0 = (rig.elbow(s) - rig.shoulder(s)).normalized()
    f0 = rig.elbow_flex_dir(s)
    f_t = u_fore - u_upper * u_fore.dot(u_upper)
    if f_t.length < 0.05:
        f_t = f_hint - u_upper * f_hint.dot(u_upper)
    R_up = map_dirs(u0, f0, u_upper, f_t)
    h0 = u0.cross(f0).normalized()
    v0 = (rig.wrist(s) - rig.elbow(s)).normalized()
    h_t = u_upper.cross(f_t.normalized()).normalized()
    R_fore = map_dirs(v0, h0.cross(v0), u_fore, h_t.cross(u_fore))
    for b in ("upperarm01", "upperarm02"):
        pose.delta[f"{b}.{s}"] = R_up
    for b in ("lowerarm01", "lowerarm02"):
        pose.delta[f"{b}.{s}"] = R_fore
    return R_up, R_fore


def relax_hands(rig: Rig, pose: Pose, curl: float, together: float):
    """Fingers drawn together toward the middle finger and curled toward the palm (degrees per joint)."""
    for s in "LR":
        n = rig.palm_normal(s)
        mid = (rig.tail["finger3-1." + s] - rig.head["finger3-1." + s]).normalized()
        for k in range(1, 6):
            for seg in (1, 2, 3):
                bone = f"finger{k}-{seg}.{s}"
                if bone not in rig.rest:
                    continue
                u = (rig.tail[bone] - rig.head[bone]).normalized()
                R = Matrix.Identity(3)
                if seg == 1 and k != 3:
                    axis = u.cross(mid)
                    if axis.length > 1e-6:
                        amount = together * (0.5 if k == 1 else 1.0)
                        R = Matrix.Rotation(u.angle(mid) * amount, 3, axis.normalized())
                bend = curl * (0.4 if k == 1 else 1.0) * (0.6 if seg == 1 else 1.0)
                axis = u.cross(n)
                if axis.length > 1e-6 and seg != 1:
                    R = Matrix.Rotation(math.radians(bend), 3, axis.normalized()) @ R
                elif axis.length > 1e-6:
                    R = Matrix.Rotation(math.radians(bend), 3, axis.normalized()) @ R
                pose.rel[bone] = R


def two_bone_ik(S: Vector, H: Vector, l1: float, l2: float, pole: Vector) -> Vector:
    dvec = H - S
    dist = min(dvec.length, l1 + l2 - 1e-5)
    u = dvec.normalized()
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    p = (pole - u * pole.dot(u)).normalized()
    return S + u * a + p * h


# --- Exercises -----------------------------------------------------------------------------


class Exercise:
    slug = ""
    rep_seconds = 2.0
    reps = 2
    holds = (0.1, 0.9, 0.1, 0.9)
    view = "side"
    keyframes: dict[str, float] = {}

    @property
    def frames(self) -> int:
        return round(self.rep_seconds * FPS)

    def progress(self, t, lag=0.0):
        return rep_progress(t - lag, self.holds)

    def turn_events(self):
        h0, out, h1, back = self.holds
        return h0 + out, h0 + out + h1 + back


class Squat(Exercise):
    """Bodyweight squat, side view. Angles: STYLE.md §6 (top, mid, bottom)."""

    slug = "bodyweight-squat"
    holds = (0.12, 0.88, 0.12, 0.88)
    cloth_goal = 0.5  # ART4: the 0.12 s top hold is too short for the hem to fall at 0.3 (it stayed hiked up)
    KEYS = {
        "knee": (1, 54, 110),
        "ankle": (-1, 17, 35),  # shin forward of vertical (dorsiflexion), heels down
        "trunk": (0, 19, 38),  # hip→shoulder line from vertical
        "curl": (1, 2, 4),
        "head": (2, 7, 12),  # head extension relative to the trunk
        "shoulder": (6, 63, 132),  # arm flexion relative to the trunk
        "elbow": (8, 10, 12),
        "abduction": (9, 5, 2),  # arms clear the thighs at the top, parallel at the bottom
    }
    keyframes = {"key1_top": 0.0, "key2_mid": None, "key3_bottom": 1.0}

    def channels(self, t):
        p = self.progress(t)
        c = {k: quad3(p, *v) for k, v in self.KEYS.items()}
        pa = self.progress(t, lag=0.06)  # arms follow through
        for k in ("shoulder", "elbow", "abduction"):
            c[k] = quad3(pa, *self.KEYS[k])
        ph = self.progress(t, lag=0.04)
        c["head"] = quad3(ph, *self.KEYS["head"])
        down, up = self.turn_events()
        c["trunk"] += settle(t, [(down, 1.6), (up, -0.8)], self.rep_seconds)
        c["p"] = p
        return c

    def pose(self, rig: Rig, t: float) -> tuple[Pose, dict]:
        c = self.channels(t)
        pose = Pose()
        hips = {}
        for s in "LR":
            ank = rig.ankle(s)
            sh_vec = rig.knee(s) - ank
            th_vec = rig.hip(s) - rig.knee(s)
            l_shin = math.hypot(sh_vec.y, sh_vec.z)
            l_thigh = math.hypot(th_vec.y, th_vec.z)
            shin_dir = d(c["ankle"])
            thigh_dir = d(c["ankle"] - c["knee"])
            knee = ank + Vector((sh_vec.x, 0, 0)) + shin_dir * l_shin
            hip = knee + Vector((th_vec.x, 0, 0)) + thigh_dir * l_thigh
            hips[s] = hip
            R_shin = keep_lateral(-sh_vec.normalized(), (ank - knee).normalized())
            R_thigh = keep_lateral((rig.knee(s) - rig.hip(s)).normalized(), (knee - hip).normalized())
            for b in ("upperleg01", "upperleg02"):
                pose.delta[f"{b}.{s}"] = R_thigh
            for b in ("lowerleg01", "lowerleg02"):
                pose.delta[f"{b}.{s}"] = R_shin
            pose.delta[f"foot.{s}"] = Matrix.Identity(3)  # feet stay flat
        trunk_rest = rig.mid("upperarm01.L", "upperarm01.R") - rig.mid("upperleg01.L", "upperleg01.R")
        rest_lean = math.degrees(math.atan2(-trunk_rest.y, trunk_rest.z))
        R = trunk_chain(pose, c["trunk"] - rest_lean, c["curl"], c["head"])
        place_root(rig, pose, R, (hips["L"] + hips["R"]) / 2)
        lean_upper = c["trunk"] + c["curl"]
        for s, side in (("L", 1), ("R", -1)):
            alpha = lean_upper - c["shoulder"]
            u_up = -d(alpha)
            ab = math.radians(c["abduction"])
            u_up = (u_up * math.cos(ab) + X * side * math.sin(ab)).normalized()
            f_hint = d(alpha + 90)
            u_fore = (u_up * math.cos(math.radians(c["elbow"])) + f_hint * math.sin(math.radians(c["elbow"]))).normalized()
            arm_hinge(rig, pose, s, u_up, u_fore, f_hint)
        relax_hands(rig, pose, curl=14.0, together=0.75)
        return pose, c


class PushUp(Exercise):
    """Push-up on the balls of the feet, low side view. Angles: STYLE.md §6."""

    slug = "push-up"
    holds = (0.10, 0.85, 0.10, 0.95)
    KEYS = {
        "elbow": (13, 85, 120),
        "head": (4, 4, 4),
    }
    FOOT_ANGLE = 62.0  # ankle-to-ball line above the floor
    HAND_WIDTH = 1.3  # hands a little wider than the shoulders
    WRIST_HEIGHT = 0.035  # wrist joint above the mat with the palm flat
    MAT_TOP = 0.006
    keyframes = {"key1_top": 0.0, "key2_mid": None, "key3_bottom": 1.0}

    def channels(self, t):
        p = self.progress(t)
        c = {k: quad3(p, *v) for k, v in self.KEYS.items()}
        c["head"] = quad3(self.progress(t, lag=0.05), *self.KEYS["head"])
        down, up = self.turn_events()
        c["hip_lag"] = settle(t, [(down, 0.9), (up, -0.6)], self.rep_seconds)
        c["p"] = p
        return c

    def _geometry(self, rig):
        """Planted ball of the foot, hand positions and the body-line geometry (rest lengths)."""
        g = getattr(self, "_g", None)
        if g and g["rig"] is rig:
            return g
        s = "R"
        foot = rig.ankle(s) - rig.ball(s)
        l_foot = math.hypot(foot.y, foot.z)
        thigh, shin = rig.knee(s) - rig.hip(s), rig.ankle(s) - rig.knee(s)
        l_leg = math.hypot(thigh.y, thigh.z) + math.hypot(shin.y, shin.z)
        hip_mid = rig.mid("upperleg01.L", "upperleg01.R")
        trunk_rest = rig.mid("upperarm01.L", "upperarm01.R") - hip_mid
        l1 = (rig.elbow(s) - rig.shoulder(s)).length
        l2 = (rig.wrist(s) - rig.elbow(s)).length
        g = dict(rig=rig, l_foot=l_foot, l_leg=l_leg, trunk_rest=trunk_rest, l1=l1, l2=l2,
                 ball_y=0.0, ball_z=self.MAT_TOP)
        self._g = g
        # Solve the start position: elbows at 13°, hands right under the shoulders.
        d_top = self.arm_span(g, self.KEYS["elbow"][0])
        sx = rig.shoulder("R").x
        hx = sx * self.HAND_WIDTH
        need_h = math.sqrt(max(d_top ** 2 - (sx - hx) ** 2, 0)) + self.WRIST_HEIGHT + self.MAT_TOP
        lo, hi = 0.0, 45.0
        for _ in range(60):
            mid = (lo + hi) / 2
            if self.shoulders(rig, g, mid)["R"].z < need_h:
                lo = mid
            else:
                hi = mid
        g["beta_top"] = (lo + hi) / 2
        S = self.shoulders(rig, g, g["beta_top"])
        g["hands"] = {s2: Vector((S[s2].x * self.HAND_WIDTH, S[s2].y, self.WRIST_HEIGHT + self.MAT_TOP)) for s2 in "LR"}
        return g

    @staticmethod
    def arm_span(g, elbow_deg):
        e = math.radians(elbow_deg)
        return math.sqrt(g["l1"] ** 2 + g["l2"] ** 2 + 2 * g["l1"] * g["l2"] * math.cos(e))

    def body(self, rig, g, beta):
        ankle_y = g["ball_y"] - math.cos(math.radians(self.FOOT_ANGLE)) * g["l_foot"]
        ankle_z = g["ball_z"] + math.sin(math.radians(self.FOOT_ANGLE)) * g["l_foot"]
        D = F * math.cos(math.radians(beta)) + Z * math.sin(math.radians(beta))
        ankle = Vector((0, ankle_y, ankle_z))
        hip = ankle + D * g["l_leg"]
        return ankle, hip, D

    def trunk_rot(self, g, beta, hip_lag=0.0):
        tr = g["trunk_rest"].normalized()
        D = F * math.cos(math.radians(beta + hip_lag)) + Z * math.sin(math.radians(beta + hip_lag))
        return keep_lateral(tr, D)

    def shoulders(self, rig, g, beta, hip_lag=0.0):
        _, hip, _ = self.body(rig, g, beta)
        R = self.trunk_rot(g, beta, hip_lag)
        hip_mid = rig.mid("upperleg01.L", "upperleg01.R")
        return {s: hip + R @ (rig.shoulder(s) - hip_mid) for s in "LR"}

    def pose(self, rig: Rig, t: float) -> tuple[Pose, dict]:
        g = self._geometry(rig)
        c = self.channels(t)
        span = self.arm_span(g, c["elbow"])
        H = g["hands"]
        lo, hi = -10.0, g["beta_top"] + 5
        for _ in range(60):  # the body angle that gives this elbow angle
            mid = (lo + hi) / 2
            if (self.shoulders(rig, g, mid, c["hip_lag"])["R"] - H["R"]).length < span:
                lo = mid
            else:
                hi = mid
        beta = (lo + hi) / 2
        c["beta"] = beta
        pose = Pose()
        ankle_mid, hip_mid_t, D = self.body(rig, g, beta)
        for s in "LR":
            # Straight legs: thigh and shin each lie on the body line (lateral stance kept).
            for bones, a, b in ((("upperleg01", "upperleg02"), rig.hip(s), rig.knee(s)),
                                (("lowerleg01", "lowerleg02"), rig.knee(s), rig.ankle(s))):
                seg = b - a
                target = (-D) * math.hypot(seg.y, seg.z) + Vector((seg.x, 0, 0))
                R_seg = keep_lateral(seg.normalized(), target.normalized())
                for bone in bones:
                    pose.delta[f"{bone}.{s}"] = R_seg
            foot_rest = rig.ball(s) - rig.ankle(s)
            fa = math.radians(self.FOOT_ANGLE)
            foot_t = Vector((foot_rest.x, math.cos(fa) * math.hypot(foot_rest.y, foot_rest.z),
                             -math.sin(fa) * math.hypot(foot_rest.y, foot_rest.z)))
            R_foot = keep_lateral(foot_rest.normalized(), foot_t.normalized())
            pose.delta[f"foot.{s}"] = R_foot
            # Toes bend at the ball and lie on the mat, pointing back.
            for n in range(1, 6):
                for k in (1, 2, 3):
                    bone = f"toe{n}-{k}.{s}"
                    if bone in rig.rest:
                        tv = rig.tail[bone] - rig.head[bone]
                        tgt = Vector((tv.x, math.hypot(tv.y, tv.z), 0)).normalized()
                        pose.delta[bone] = keep_lateral(tv.normalized(), tgt)
        R = self.trunk_rot(g, beta, c["hip_lag"])
        head_ext = c["head"]
        pose.delta["root"] = R
        pose.delta["spine02"] = R
        pose.delta["head"] = Matrix.Rotation(math.radians(-head_ext), 3, "X") @ R
        # Hip midpoint lies on the body line from the ankles.
        place_root(rig, pose, R, hip_mid_t)
        P = solve(rig, pose)
        for s, side in (("L", 1), ("R", -1)):
            S = P[f"upperarm01.{s}"].to_translation()
            pole = (-F + X * side * 0.55).normalized()
            E = two_bone_ik(S, H[s], g["l1"], g["l2"], pole)
            u_up = (E - S).normalized()
            u_fore = (H[s] - E).normalized()
            R_up, R_fore = arm_hinge(rig, pose, s, u_up, u_fore, -pole)
            # Flat palm, fingers forward and slightly out; split the forearm twist over two bones.
            u_hand0 = (rig.hand_tip(s) - rig.wrist(s)).normalized()
            n0 = rig.palm_normal(s)
            u_hand = (F + X * side * 0.12).normalized()
            R_hand = map_dirs(u_hand0, n0, u_hand, -Z)
            rel = (R_hand @ R_fore.inverted()).to_quaternion()
            twist = swing_twist(rel, u_fore)
            pose.delta[f"lowerarm02.{s}"] = Matrix.Rotation(twist * 0.6, 3, u_fore) @ R_fore
            pose.delta[f"wrist.{s}"] = R_hand
        relax_hands(rig, pose, curl=4.0, together=0.45)
        return pose, c


EXERCISES = {e.slug: e for e in (Squat(), PushUp())}


# --- Baking and measuring ------------------------------------------------------------------


def bake(arm, rig: Rig, ex: Exercise, frame_start=1, count=None):
    """Keys every frame of one rep (frame_start .. frame_start + frames - 1); with `count` (ART4,
    cloth pre-roll) the rep repeats until `count` frames are keyed."""
    import bpy

    arm.animation_data_create()
    action = bpy.data.actions.new(f"{ex.slug}__{arm.name}")
    arm.animation_data.action = action
    prev = {}
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
    for i in range(count or ex.frames):
        t = (i % ex.frames) / FPS
        pose, _ = ex.pose(rig, t)
        P = solve(rig, pose)
        B = to_basis(rig, P)
        for name in [*pose.delta, *pose.rel]:
            pb = arm.pose.bones[name]
            loc, rot, _ = B[name].decompose()
            if name in prev and prev[name].dot(rot) < 0:
                rot.negate()
            prev[name] = rot
            pb.rotation_quaternion = rot
            pb.keyframe_insert("rotation_quaternion", frame=frame_start + i)
            if rig.parent[name] is None:
                pb.location = loc
                pb.keyframe_insert("location", frame=frame_start + i)
    return action


def angle_between(a: Vector, b: Vector) -> float:
    return math.degrees(a.angle(b))


def sagittal(v: Vector) -> Vector:
    return Vector((0, v.y, v.z))


def measure(rig: Rig, ex: Exercise, t: float) -> dict[str, float]:
    """Joint angles of the solved pose for the coach table: side-plane projections, near (right) side."""
    pose, c = ex.pose(rig, t)
    P = solve(rig, pose)

    def at(b):
        return P[b].to_translation()

    hip, knee, ank = at("upperleg01.R"), at("lowerleg01.R"), at("foot.R")
    sh = (at("upperarm01.R") + at("upperarm01.L")) / 2
    hip_mid = (at("upperleg01.R") + at("upperleg01.L")) / 2
    ank_mid = (at("foot.R") + at("foot.L")) / 2
    elbow, wrist = at("lowerarm01.R"), at("wrist.R")
    sg = sagittal
    head_rel = (pose.delta["head"] @ pose.delta["spine02"].inverted()).to_quaternion()
    out = {
        "knee_flexion": angle_between(sg(knee - hip), sg(ank - knee)),
        "hip_flexion": 180 - angle_between(sg(knee - hip), sg(sh - hip_mid)),
        "ankle_dorsiflexion": math.degrees(math.atan2(-(knee - ank).y, (knee - ank).z)),
        "trunk_from_vertical": angle_between(sg(sh - hip_mid), Z),
        "body_line": angle_between(sg(hip_mid - ank_mid), sg(sh - hip_mid)),
        "body_above_floor": math.degrees(math.atan2((sh - ank_mid).z, -(sh - ank_mid).y)),
        "shoulder_flexion": angle_between(sg(elbow - at("upperarm01.R")), sg(hip_mid - sh)),
        "elbow_flexion": angle_between(elbow - at("upperarm01.R"), wrist - elbow),
        "head_vs_trunk": math.degrees(head_rel.angle),
        "wrist_height_m": min(at("wrist.R").z, at("wrist.L").z),
        "shoulder_height_m": at("upperarm01.R").z,
    }
    out["p"] = c["p"]
    return out
