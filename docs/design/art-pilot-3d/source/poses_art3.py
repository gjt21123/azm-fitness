"""ART3 rig extension: leg IK, planted and pitched feet, lying poses, hand orientation, arm IK to
the body, breathing holds, front and 45° views and props, proved on five exercises.

Every exercise is still a joint-angle table solved per frame in code (ART2's method, `poses.py`).
New here:

- `leg_ik`: a two-bone leg IK from the placed hip joint to an ankle target with a knee pole, so a
  foot can stay planted while the pelvis moves (split stance, kneeling, narrow stance);
- `pitch_foot` / `flat_toes`: the heel rises about the planted ball of the foot and the toes stay on
  the floor (lunge back foot);
- `lie_down`: a pose built in the standing body frame is turned rigidly onto the floor (supine);
  `render.py` then grounds it on the mat from the evaluated mesh (a floor-contact pass);
- `orient_hand`: a palm direction for any forearm, the forearm twist shared with the wrist;
- `hands_on_hips`: an arm IK to a point on the waist with the elbows out and back;
- `breath`: a 4 s breathing cycle for holds and stretches (MEDIA_SPEC §2.1);
- props: a dumbbell in the fist and a resistance band from under the foot to the fist, as world
  transforms per frame (`props()`), keyed by `render.py`.

World axes as in `poses.py`: Z up, the figure faces -Y, its left side is +X. Angles in the side plane
are measured from vertical-up, positive forward.
"""

from __future__ import annotations

import math

from mathutils import Matrix, Vector

from poses import (FPS, F, X, Z, Exercise, Pose, Rig, arm_hinge, d, keep_lateral, map_dirs, place_root, quad3,
                   relax_hands, rep_progress, settle, smootherstep, solve, swing_twist, trunk_chain, two_bone_ik)

BACK = Vector((0, 1, 0))
ROT_LIE = Matrix.Rotation(math.radians(-90), 3, "X")  # supine: the head goes to +Y, the face up


# --- Generic helpers ---------------------------------------------------------------------------


def clamp01(x: float) -> float:
    return min(max(x, 0.0), 1.0)


def ease(x: float) -> float:
    return smootherstep(clamp01(x))


def lerp(a, b, t):
    return a + (b - a) * t


def breath(t: float, period: float = 4.0) -> float:
    """0 at full exhale (t = 0), 1 at full inhale (t = period / 2); smooth and periodic."""
    return 0.5 - 0.5 * math.cos(2 * math.pi * t / period)


def leg_ik(rig: Rig, pose: Pose, s: str, H: Vector, A: Vector, pole: Vector) -> dict:
    """Thigh and shin deltas so the hip joint at H reaches the ankle target A, the knee toward `pole`.

    Returns the knee position and the reach margin (negative = the target was out of reach and the
    leg is straight toward it)."""
    l1 = (rig.knee(s) - rig.hip(s)).length
    l2 = (rig.ankle(s) - rig.knee(s)).length
    margin = l1 + l2 - (A - H).length
    K = two_bone_ik(H, A, l1, l2, pole)
    u_th = (K - H).normalized()
    A_reached = K + (A - K).normalized() * l2
    u_sh = (A_reached - K).normalized()
    u0 = (rig.knee(s) - rig.hip(s)).normalized()
    v0 = (rig.ankle(s) - rig.knee(s)).normalized()
    f0 = (BACK - u0 * BACK.dot(u0)).normalized()  # the knee flexes backward
    f_t = u_sh - u_th * u_sh.dot(u_th)
    if f_t.length < 0.03:
        f_t = -pole - u_th * (-pole).dot(u_th)
    f_t.normalize()
    R_th = map_dirs(u0, f0, u_th, f_t)
    h0 = u0.cross(f0).normalized()
    h_t = u_th.cross(f_t).normalized()
    R_sh = map_dirs(v0, h0.cross(v0), u_sh, h_t.cross(u_sh))
    for b in ("upperleg01", "upperleg02"):
        pose.delta[f"{b}.{s}"] = R_th
    for b in ("lowerleg01", "lowerleg02"):
        pose.delta[f"{b}.{s}"] = R_sh
    return dict(knee=K, ankle=A_reached, margin=margin)


def foot_vec(rig: Rig, s: str) -> Vector:
    return rig.ball(s) - rig.ankle(s)


def pitch_foot(rig: Rig, pose: Pose, s: str, pitch_deg: float, yaw: Matrix | None = None) -> Matrix:
    """Heel up by `pitch_deg` about the lateral axis (0 = flat as at rest); the toes stay flat."""
    R = Matrix.Rotation(math.radians(pitch_deg), 3, "X")
    if yaw is not None:
        R = yaw @ R
    pose.delta[f"foot.{s}"] = R
    flat_toes(rig, pose, s, yaw)
    return R


def flat_toes(rig: Rig, pose: Pose, s: str, yaw: Matrix | None = None):
    for n in range(1, 6):
        for k in (1, 2, 3):
            bone = f"toe{n}-{k}.{s}"
            if bone in rig.rest:
                pose.delta[bone] = yaw.copy() if yaw is not None else Matrix.Identity(3)


def ankle_for_ball(rig: Rig, s: str, ball: Vector, pitch_deg: float) -> Vector:
    """Ankle position that puts the ball of the foot at `ball` with the heel raised by pitch_deg."""
    return ball - Matrix.Rotation(math.radians(pitch_deg), 3, "X") @ foot_vec(rig, s)


def lie_down(rig: Rig, pose: Pose, R: Matrix = ROT_LIE):
    """Turns a pose built in the standing body frame rigidly about the origin (supine by default)."""
    for name in list(pose.delta):
        pose.delta[name] = R @ pose.delta[name]
    if "root" not in pose.delta:
        pose.delta["root"] = R.copy()
    loc = pose.root_loc if pose.root_loc is not None else rig.j("root")
    pose.root_loc = R @ loc


def root_point(rig: Rig, pose: Pose, rest_point: Vector) -> Vector:
    """World position of a rest point carried rigidly by the root (pelvis)."""
    R = pose.delta.get("root", Matrix.Identity(3))
    loc = pose.root_loc if pose.root_loc is not None else rig.j("root")
    return loc + R @ (rest_point - rig.j("root"))


def aim_arm(rig, pose, s, u_up: Vector, elbow_deg: float, f_hint: Vector):
    """Upper arm along u_up; the forearm bends by elbow_deg toward f_hint (the elbow stays a hinge)."""
    f = (f_hint - u_up * f_hint.dot(u_up)).normalized()
    e = math.radians(elbow_deg)
    u_fore = (u_up * math.cos(e) + f * math.sin(e)).normalized()
    R_up, R_fore = arm_hinge(rig, pose, s, u_up.normalized(), u_fore, f_hint)
    return R_up, R_fore, u_fore


def orient_hand(rig: Rig, pose: Pose, s: str, R_fore: Matrix, u_fore: Vector, u_hand: Vector, n_palm: Vector,
                share=0.6) -> Matrix:
    """Hand along u_hand with the palm facing n_palm; `share` of the forearm twist goes to lowerarm02."""
    u_hand0 = (rig.hand_tip(s) - rig.wrist(s)).normalized()
    n0 = rig.palm_normal(s)
    n = (n_palm - u_hand * n_palm.dot(u_hand)).normalized()
    R_hand = map_dirs(u_hand0, n0, u_hand, n)
    rel = (R_hand @ R_fore.inverted()).to_quaternion()
    twist = swing_twist(rel, u_fore)
    pose.delta[f"lowerarm02.{s}"] = Matrix.Rotation(twist * share, 3, u_fore) @ R_fore
    pose.delta[f"wrist.{s}"] = R_hand
    return R_hand


def elevate_clavicles(pose: Pose, deg: float, base: Matrix | None = None, sides="LR"):
    """Raises the lateral end of each clavicle by `deg` (scapular elevation; shoulders follow)."""
    for s in sides:
        side = 1 if s == "L" else -1
        R = Matrix.Rotation(math.radians(-side * deg), 3, "Y")
        pose.delta[f"clavicle.{s}"] = (base @ R) if base is not None else R


def waist_half_width(rig: Rig) -> float:
    """Half the width at the waist (iliac crest height), over the clothes of the rest mesh."""
    w = getattr(rig, "_waist", None)
    if w:
        return w
    cloth = [o for o in rig.arm.users_collection[0].objects if o.name.startswith(("top_", "legs_", "tunic_"))]
    hz = rig.hip("L").z
    hy = rig.hip("L").y
    xs = [abs(v.co.x) for o in cloth for v in o.data.vertices
          if hz + 0.10 < v.co.z < hz + 0.17 and abs(v.co.y - hy) < 0.07 and abs(v.co.x) < 0.3]
    rig._waist = max(xs)
    return rig._waist


def hands_on_hips(rig: Rig, pose: Pose, R_body: Matrix):
    """Arm IK: the palms rest on the iliac crests, fingers forward and down, elbows out and back."""
    P = solve(rig, pose)
    w = waist_half_width(rig)
    hip_mid = rig.mid("upperleg01.L", "upperleg01.R")
    for s, side in (("L", 1), ("R", -1)):
        n_palm = R_body @ (X * -side)
        u_hand = (R_body @ Vector((0, -0.45, -0.89))).normalized()
        rest_palm = Vector((side * (w + 0.004), hip_mid.y + 0.015, hip_mid.z + 0.135))
        palm = root_point(rig, pose, rest_palm)
        # wrist = palm centre minus 4.5 cm along the hand and 2 cm off the palm surface
        W = palm - u_hand * 0.045 - n_palm * 0.02
        S = P[f"upperarm01.{s}"].to_translation()
        l1 = (rig.elbow(s) - rig.shoulder(s)).length
        l2 = (rig.wrist(s) - rig.elbow(s)).length
        pole = (R_body @ Vector((side * 1.0, 0.75, 0.0))).normalized()
        E = two_bone_ik(S, W, l1, l2, pole)
        u_up = (E - S).normalized()
        u_fore = (W - E).normalized()
        _, R_fore = arm_hinge(rig, pose, s, u_up, u_fore, -pole)
        orient_hand(rig, pose, s, R_fore, u_fore, u_hand, n_palm, share=0.5)
    relax_hands(rig, pose, curl=10.0, together=0.8)


# ART4: a closed power grip. Per-joint flexion (MCP, PIP, DIP) for the four fingers and the thumb
# wrapped across them, instead of ART3's uniform 62–64° curl that left the fingers loose on the handle.
FIST = {"mcp": 72.0, "pip": 96.0, "dip": 58.0, "thumb": (28.0, 40.0, 34.0), "together": 0.9}


def fist(rig: Rig, pose: Pose, fist_spec: dict = FIST, sides="LR"):
    """Closes the hands around a handle (dumbbell, band): fingers flexed joint by joint toward the
    palm, drawn together, the thumb across the middle phalanges."""
    for s in sides:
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
                        amount = fist_spec["together"] * (0.35 if k == 1 else 1.0)
                        R = Matrix.Rotation(u.angle(mid) * amount, 3, axis.normalized())
                if k == 1:
                    bend = fist_spec["thumb"][seg - 1]
                else:
                    bend = fist_spec[("mcp", "pip", "dip")[seg - 1]]
                axis = u.cross(n)
                if axis.length > 1e-6:
                    R = Matrix.Rotation(math.radians(bend), 3, axis.normalized()) @ R
                pose.rel[bone] = R


GRIP_ALONG = 0.86  # ART4: handle centre along wrist→knuckles (ART3 0.78), under the closed fingers
GRIP_DEPTH = 0.021  # and off the palm (ART3 0.024), so the fingers wrap the handle


def grip_frame(rig: Rig, s: str) -> Matrix:
    """Rest-space frame of a fist grip: origin inside the curled fingers, X across the palm."""
    wrist = rig.wrist(s)
    knuckle = rig.head[f"finger3-1.{s}"]
    n = rig.palm_normal(s)
    origin = wrist.lerp(knuckle, GRIP_ALONG) + n * GRIP_DEPTH
    across = (rig.head[f"finger2-1.{s}"] - rig.head[f"finger5-1.{s}"]).normalized()
    u = (knuckle - wrist).normalized()
    across = (across - u * across.dot(u)).normalized()
    M = Matrix((across, u, across.cross(u))).transposed().to_4x4()
    M.translation = origin
    return M


def bone_world(rig: Rig, P: dict, bone: str, rest_matrix: Matrix) -> Matrix:
    """World matrix of a rest-space frame carried by `bone` in the solved pose."""
    return P[bone] @ rig.rest[bone].inverted() @ rest_matrix


def strand(p0: Vector, p1: Vector) -> Matrix:
    """Transform of a unit cylinder (0..1 along +Z) stretched from p0 to p1."""
    v = p1 - p0
    R = v.to_track_quat("Z", "Y").to_matrix().to_4x4()
    S = Matrix.Diagonal((1, 1, v.length, 1))
    return Matrix.Translation(p0) @ R @ S


def stand_legs(rig: Rig, pose: Pose, width=0.115, knee_pole=F):
    """Hip-width stance: ankles under the hips, feet flat, knees soft."""
    out = {}
    for s, side in (("L", 1), ("R", -1)):
        A = rig.ankle(s).copy()
        A.x = side * width
        H = root_point(rig, pose, rig.hip(s))
        out[s] = leg_ik(rig, pose, s, H, A, knee_pole)
        pose.delta[f"foot.{s}"] = Matrix.Identity(3)
    return out


def sag_angle(v: Vector) -> float:
    """Angle of v in the side plane from vertical-up, positive forward (degrees)."""
    return math.degrees(math.atan2(-v.y, v.z))


def flexion(a: Vector, b: Vector) -> float:
    """Angle between two segment directions (0 = straight)."""
    return math.degrees(a.angle(b))


class Art3Exercise(Exercise):
    """An ART3 exercise: `rep_seconds` of unique frames shown `repeats` times in the loop."""

    repeats = 2
    view = "side"
    ground = False  # floor-contact pass in render.py (lying and kneeling poses)
    mat = False
    side_shown = "—"
    loop_note = ""

    def props(self, rig: Rig, P: dict, c: dict) -> dict:
        return {}

    def prop_specs(self) -> dict:
        return {}

    def measure(self, rig: Rig, P: dict, c: dict) -> dict:
        return {}

    def measure_times(self) -> dict:
        h0, out, h1, back = self.holds
        return {"start": 0.0, "mid": h0 + out * 0.5, "end": h0 + out + h1 * 0.5}


# --- 1. Dead bug: lying core, alternating, on a mat ----------------------------------------------


class DeadBug(Art3Exercise):
    """Supine on a mat, arms to the ceiling, hips and knees at 90°; the opposite arm and leg lower
    and return, then the other pair (MEDIA_SPEC §2.1: alternating moves show both sides)."""

    slug = "dead-bug"
    rep_seconds = 4.0  # side A then side B
    repeats = 1
    holds = (0.15, 0.85, 0.2, 0.8)  # per side
    ground = True
    mat = True
    cloth_goal = 0.08  # ART4: supine, the tunic falls onto the belly instead of following the thighs up
    side_shown = "both (alternating): right arm with left leg, then left arm with right leg"
    KEYS = {
        "hip": (90, 52, 14),  # hip flexion of the lowering leg (90 = tabletop)
        "knee": (90, 46, 6),  # its knee flexion
        "shoulder": (90, 130, 170),  # shoulder flexion of the lowering arm (180 = along the floor)
        "elbow": (4, 4, 4),
        "head": (6, 6, 6),  # chin slightly tucked (flexion vs the trunk)
    }
    keyframes = {"key1_start": 0, "key2_mid": 15, "key3_extended": 30, "key4_other_side": 90}

    def half(self, t):
        t %= self.rep_seconds
        side_a = t < self.rep_seconds / 2
        return side_a, rep_progress(t % (self.rep_seconds / 2), self.holds)

    def measure_times(self):
        h0, out, h1, _ = self.holds
        return {"start": 0.0, "mid": h0 + out * 0.5, "extended": h0 + out + h1 * 0.5,
                "other side": 2.0 + h0 + out + h1 * 0.5}

    def pose(self, rig: Rig, t: float):
        side_a, p = self.half(t)
        # Side A lowers the right arm and the left leg; side B the left arm and the right leg.
        arm_moving = "R" if side_a else "L"
        leg_moving = "L" if side_a else "R"
        c = {"p": p, "side": "A" if side_a else "B"}
        pose = Pose()
        pose.delta["root"] = Matrix.Identity(3)
        pose.delta["spine02"] = Matrix.Identity(3)
        pose.delta["head"] = Matrix.Rotation(math.radians(self.KEYS["head"][0]), 3, "X")
        for s in "LR":
            moving = s == leg_moving
            hip_f = quad3(p, *self.KEYS["hip"]) if moving else self.KEYS["hip"][0]
            knee_f = quad3(p, *self.KEYS["knee"]) if moving else self.KEYS["knee"][0]
            c[f"hip_{s}"], c[f"knee_{s}"] = hip_f, knee_f
            for bones, a, b, ang in ((("upperleg01", "upperleg02"), rig.hip(s), rig.knee(s), 180 - hip_f),
                                     (("lowerleg01", "lowerleg02"), rig.knee(s), rig.ankle(s), 180 - hip_f + knee_f)):
                seg = b - a
                target = d(ang) * math.hypot(seg.y, seg.z) + Vector((seg.x, 0, 0))
                R_seg = keep_lateral(seg.normalized(), target.normalized())
                for bone in bones:
                    pose.delta[f"{bone}.{s}"] = R_seg
        for s, side in (("L", 1), ("R", -1)):
            moving = s == arm_moving
            sh = quad3(p, *self.KEYS["shoulder"]) if moving else self.KEYS["shoulder"][0]
            c[f"shoulder_{s}"] = sh
            u_up = -d(-sh)
            u_up = (u_up + X * side * 0.04).normalized()
            f_hint = d(90 - sh)
            aim_arm(rig, pose, s, u_up, self.KEYS["elbow"][0], f_hint)
        relax_hands(rig, pose, curl=8.0, together=0.6)
        lie_down(rig, pose)
        return pose, c

    def measure(self, rig, P, c):
        def at(b):
            return P[b].to_translation()
        out = {}
        hip_mid = (at("upperleg01.L") + at("upperleg01.R")) / 2
        sh_mid = (at("upperarm01.L") + at("upperarm01.R")) / 2
        out["trunk_from_floor"] = math.degrees(math.atan2((sh_mid - hip_mid).z, (sh_mid - hip_mid).y))
        for s in "LR":
            hip, knee, ank = at(f"upperleg01.{s}"), at(f"lowerleg01.{s}"), at(f"foot.{s}")
            out[f"hip_flexion_{s}"] = 180 - flexion(knee - hip, sh_mid - hip_mid)
            out[f"knee_flexion_{s}"] = flexion(knee - hip, ank - knee)
            elbow = at(f"lowerarm01.{s}")
            out[f"shoulder_flexion_{s}"] = flexion(elbow - at(f"upperarm01.{s}"), hip_mid - sh_mid)
            out[f"heel_height_{s}_m"] = ank.z
            out[f"wrist_height_{s}_m"] = at(f"wrist.{s}").z
        return out


# --- 2. Reverse lunge: per side, split stance, leg IK -------------------------------------------


class ReverseLunge(Art3Exercise):
    """Standing, hands on hips; the left foot steps back onto its ball, both knees bend to about 90°,
    then the left foot returns. The right (near) leg is the front, working leg (MEDIA_SPEC §2.1:
    the right side is shown; the app says "switch sides")."""

    slug = "reverse-lunge"
    rep_seconds = 2.5
    repeats = 2
    holds = (0.25, 1.0, 0.15, 1.1)
    side_shown = "right leg in front (working), left foot steps back"
    KEYS = {
        "front_knee": (0, 48, 92),
        "front_shin": (0, 5, 8),  # front shin forward of vertical
        "trunk": (0, 5, 9),  # slight forward lean, neutral spine
        "back_pitch": (0, 40, 62),  # back heel raised: ankle→ball line below horizontal
        "head": (0, 3, 5),  # head extension vs the trunk (eyes forward)
    }
    BACK_THIGH = 8.0  # back thigh behind vertical at the bottom (degrees)
    keyframes = {"key1_start": 0, "key2_step": 22, "key3_bottom": 39}

    def phases(self, t):
        """(drop, travel, lift): pelvis drop 0→1, back-foot travel 0→1, foot lift 0..1."""
        h0, out, h1, back = self.holds
        t %= self.rep_seconds
        if t < h0:
            return 0.0, 0.0, 0.0
        if t < h0 + out:
            u = (t - h0) / out
            travel = ease(u / 0.72)
            drop = ease(u)
        elif t < h0 + out + h1:
            return 1.0, 1.0, 0.0
        else:
            u = (t - h0 - out - h1) / back
            drop = 1.0 - ease(u / 0.95)
            travel = 1.0 - ease((u - 0.42) / 0.58)
        lift = math.sin(math.pi * travel) if travel < 1.0 else 0.0
        return drop, travel, lift

    def _geometry(self, rig):
        g = getattr(self, "_g", None)
        if g and g["rig"] is rig:
            return g
        g = {"rig": rig}
        self._g = g
        g["front_ankle"] = Vector((-0.11, rig.ankle("R").y, rig.ankle("R").z))
        # The bottom position fixes the stride: back thigh 8° behind vertical, back knee bent until
        # the ball of the foot reaches the floor with the heel raised by back_pitch.
        pose, c = Pose(), {}
        self._front_and_pelvis(rig, pose, 1.0, c, stride_known=False)
        H = root_point(rig, pose, rig.hip("L"))
        l1 = (rig.knee("L") - rig.hip("L")).length
        l2 = (rig.ankle("L") - rig.knee("L")).length
        K = H + d(180 + self.BACK_THIGH) * l1
        ball_z = rig.ball("L").z
        pitch = self.KEYS["back_pitch"][2]
        fv = Matrix.Rotation(math.radians(pitch), 3, "X") @ foot_vec(rig, "L")
        # ankle z must equal ball_z - fv.z; the shin from K reaches it: pick the backward solution
        dz = (ball_z - fv.z) - K.z
        dy = math.sqrt(max(l2 * l2 - dz * dz, 0.0))
        A = Vector((rig.ankle("L").x * 0.55, K.y + dy, ball_z - fv.z))
        g["back_ball"] = A + fv
        g["back_ball"].x = 0.11
        g["back_ball"].z = ball_z
        return g

    def _front_and_pelvis(self, rig, pose, drop, c, stride_known=True):
        ank = Vector((-0.11, rig.ankle("R").y, rig.ankle("R").z))
        kf = quad3(drop, *self.KEYS["front_knee"])
        shin = quad3(drop, *self.KEYS["front_shin"])
        lean = quad3(drop, *self.KEYS["trunk"])
        sh_vec = rig.knee("R") - rig.ankle("R")
        th_vec = rig.hip("R") - rig.knee("R")
        l_shin, l_thigh = sh_vec.length, th_vec.length
        knee = ank + d(shin) * l_shin
        hip_R = knee + d(shin - kf) * l_thigh
        c.update(front_knee=kf, front_shin=shin, trunk=lean)
        trunk_rest = rig.mid("upperarm01.L", "upperarm01.R") - rig.mid("upperleg01.L", "upperleg01.R")
        rest_lean = math.degrees(math.atan2(-trunk_rest.y, trunk_rest.z))
        R = trunk_chain(pose, lean - rest_lean, 0.0, quad3(drop, *self.KEYS["head"]))
        hip_mid = hip_R - R @ (rig.hip("R") - rig.mid("upperleg01.L", "upperleg01.R"))
        hip_mid.x = 0.0
        place_root(rig, pose, R, hip_mid)
        return ank, R

    def pose(self, rig: Rig, t: float):
        g = self._geometry(rig)
        drop, travel, lift = self.phases(t)
        c = {"p": drop, "travel": travel}
        pose = Pose()
        ank_R, R = self._front_and_pelvis(rig, pose, drop, c)
        H_R = root_point(rig, pose, rig.hip("R"))
        c["front"] = leg_ik(rig, pose, "R", H_R, ank_R, F)
        pose.delta["foot.R"] = Matrix.Identity(3)
        # Back (left) foot: from its start position to the landing on the ball, then planted.
        H_L = root_point(rig, pose, rig.hip("L"))
        start_ball = Vector((0.11, rig.ball("L").y, rig.ball("L").z))
        pitch_sched = quad3(drop, *self.KEYS["back_pitch"])
        if travel < 1.0:
            ball = start_ball.lerp(g["back_ball"], travel) + Z * 0.07 * lift
            pitch = pitch_sched * travel
        else:
            ball = g["back_ball"].copy()
            pitch = pitch_sched
        A = ankle_for_ball(rig, "L", ball, pitch)
        # Keep the leg reachable: raise the heel further if needed (only while the ball is planted).
        l_leg = (rig.knee("L") - rig.hip("L")).length + (rig.ankle("L") - rig.knee("L")).length
        while travel >= 1.0 and (A - H_L).length > l_leg - 0.004 and pitch < 85:
            pitch += 0.5
            A = ankle_for_ball(rig, "L", ball, pitch)
        c["back_pitch"] = pitch
        c["back"] = leg_ik(rig, pose, "L", H_L, A, F)
        pitch_foot(rig, pose, "L", pitch)
        hands_on_hips(rig, pose, R)
        return pose, c

    def measure_times(self):
        h0, out, h1, _ = self.holds
        return {"start": 0.0, "step lands": h0 + out * 0.72, "bottom": h0 + out + h1 * 0.5}

    def measure(self, rig, P, c):
        def at(b):
            return P[b].to_translation()
        hip_mid = (at("upperleg01.L") + at("upperleg01.R")) / 2
        sh_mid = (at("upperarm01.L") + at("upperarm01.R")) / 2
        out = {"trunk_from_vertical": abs(sag_angle(sh_mid - hip_mid))}
        for s, name in (("R", "front"), ("L", "back")):
            hip, knee, ank = at(f"upperleg01.{s}"), at(f"lowerleg01.{s}"), at(f"foot.{s}")
            out[f"{name}_knee_flexion"] = flexion(knee - hip, ank - knee)
            out[f"{name}_shin_from_vertical"] = sag_angle(knee - ank)
        out["front_hip_flexion"] = 180 - flexion(at("lowerleg01.R") - at("upperleg01.R"), sh_mid - hip_mid)
        out["back_knee_height_m"] = at("lowerleg01.L").z
        out["back_heel_pitch"] = c["back_pitch"]
        out["feet_apart_m"] = abs(at("foot.L").y - at("foot.R").y)
        out["back_leg_reach_margin_m"] = c["back"]["margin"]
        return out


# --- 3. Resistance-band lateral raise: front view, band prop ------------------------------------


class BandLateralRaise(Art3Exercise):
    """Standing on the middle of a band, fists at the sides; the arms rise sideways to shoulder height
    with soft elbows and return. Front view (MEDIA_SPEC §3: frontal plane)."""

    slug = "resistance-band-lateral-raise"
    rep_seconds = 2.2
    repeats = 2
    holds = (0.15, 0.85, 0.2, 1.0)
    view = "front"
    KEYS = {
        "abduction": (8, 46, 84),  # arm from the side, in the scapular plane; not above the shoulder
        "elbow": (12, 15, 16),
        "clavicle": (0, 3, 7),  # natural upward rotation, not a shrug
    }
    SCAPULAR = 20.0  # arms 20° in front of the frontal plane
    keyframes = {"key1_start": 0, "key2_mid": 17, "key3_top": 30}

    def pose(self, rig: Rig, t: float):
        p = self.progress(t)
        pa = self.progress(t, lag=0.04)
        c = {k: quad3(pa if k != "clavicle" else p, *v) for k, v in self.KEYS.items()}
        c["p"] = p
        pose = Pose()
        R = trunk_chain(pose, 0.0, 0.0, 0.0)
        place_root(rig, pose, R, rig.mid("upperleg01.L", "upperleg01.R") + Vector((0, 0, -0.004)))
        stand_legs(rig, pose)
        elevate_clavicles(pose, c["clavicle"])
        th = math.radians(c["abduction"])
        sg = math.radians(self.SCAPULAR)
        for s, side in (("L", 1), ("R", -1)):
            u_up = Vector((side * math.sin(th) * math.cos(sg), -math.sin(th) * math.sin(sg), -math.cos(th)))
            _, R_fore, u_fore = aim_arm(rig, pose, s, u_up, c["elbow"], F)
            n = Vector((-side * math.cos(th), 0, -math.sin(th)))
            orient_hand(rig, pose, s, R_fore, u_fore, u_fore, n)
        fist(rig, pose)
        return pose, c

    def prop_specs(self):
        return {"band.L": "band", "band.R": "band"}

    def props(self, rig, P, c):
        out = {}
        for s, side in (("L", 1), ("R", -1)):
            grip = bone_world(rig, P, f"wrist.{s}", grip_frame(rig, s)).translation
            foot = P[f"foot.{s}"].to_translation()
            start = Vector((foot.x + side * 0.055, foot.y - 0.06, 0.004))
            out[f"band.{s}"] = strand(start, grip)
        return out

    def measure(self, rig, P, c):
        def at(b):
            return P[b].to_translation()
        out = {}
        for s in "LR":
            sh, el, wr = at(f"upperarm01.{s}"), at(f"lowerarm01.{s}"), at(f"wrist.{s}")
            out[f"abduction_{s}"] = flexion(el - sh, Vector((0, 0, -1)))
            out[f"elbow_flexion_{s}"] = flexion(el - sh, wr - el)
            out[f"wrist_minus_shoulder_height_{s}_m"] = wr.z - sh.z
        return out


# --- 4. Kneeling hip-flexor stretch: per side, kneeling contacts, breathing hold ---------------


class KneelingHipFlexorStretch(Art3Exercise):
    """Half-kneeling on a mat: right (near) knee down, left foot forward; pelvis tucked, hips
    forward, trunk upright, hands on hips. A 4 s breathing hold (MEDIA_SPEC §2.1): the chest rises on
    the inhale and the hips ease forward on the exhale. The stretched side is the right hip."""

    slug = "kneeling-hip-flexor-stretch"
    rep_seconds = 4.0
    repeats = 1
    holds = (0.0, 2.0, 0.0, 2.0)
    ground = True
    mat = True
    side_shown = "right hip stretched (right knee down, near the camera)"
    BACK_THIGH = 16.0  # hip extension of the kneeling leg: thigh forward of vertical (exhale)
    INHALE_THIGH = 3.0  # the hips ease back this much on the inhale and forward on the exhale
    TRUNK = -2.0  # trunk slightly behind vertical (pelvis tucked)
    KNEE_SURFACE = 0.062  # knee joint to the floor through the kneecap and the trousers (m)
    keyframes = {"key1_exhale": 0, "key2_inhale": 60}

    def measure_times(self):
        return {"exhale": 0.0, "half": 1.0, "inhale": 2.0}

    def knee_point(self, rig):
        return Vector((rig.knee("R").x * 0.8, 0.0, 0.0))

    def pose(self, rig: Rig, t: float):
        b = breath(t)
        c = {"p": b, "breath": b}
        pose = Pose()
        K = self.knee_point(rig)
        l_th = (rig.knee("R") - rig.hip("R")).length
        thigh = self.BACK_THIGH - self.INHALE_THIGH * b
        H_target = K + d(thigh) * l_th
        lean = self.TRUNK - 1.2 * b
        trunk_rest = rig.mid("upperarm01.L", "upperarm01.R") - rig.mid("upperleg01.L", "upperleg01.R")
        rest_lean = math.degrees(math.atan2(-trunk_rest.y, trunk_rest.z))
        R = trunk_chain(pose, lean - rest_lean, -1.5 * b, 2.0)
        hip_mid = H_target - R @ (rig.hip("R") - rig.mid("upperleg01.L", "upperleg01.R"))
        hip_mid.x = 0.0
        place_root(rig, pose, R, hip_mid)
        # Back (right) leg: thigh from the hip to the knee on the floor, shin flat on the mat pointing
        # back, the top of the foot on the mat.
        H_R = root_point(rig, pose, rig.hip("R"))
        u_th = (K - H_R).normalized()
        R_th = keep_lateral((rig.knee("R") - rig.hip("R")).normalized(), u_th)
        for bone in ("upperleg01", "upperleg02"):
            pose.delta[f"{bone}.R"] = R_th
        shin_t = BACK.copy()
        R_sh = keep_lateral((rig.ankle("R") - rig.knee("R")).normalized(), shin_t)
        for bone in ("lowerleg01", "lowerleg02"):
            pose.delta[f"{bone}.R"] = R_sh
        fr = foot_vec(rig, "R")
        hyp = math.hypot(fr.y, fr.z)
        pose.delta["foot.R"] = keep_lateral(fr.normalized(), Vector((fr.x, hyp, 0.03 * hyp)).normalized())
        # Front (left) foot: flat and planted where the front shin is vertical at the exhale.
        H_L = root_point(rig, pose, rig.hip("L"))
        c["front"] = leg_ik(rig, pose, "L", H_L, self._front_ankle(rig), F)
        pose.delta["foot.L"] = Matrix.Identity(3)
        elevate_clavicles(pose, 2.5 * b, base=pose.delta["spine02"])
        hands_on_hips(rig, pose, R)
        c["thigh"] = thigh
        return pose, c

    def _front_ankle(self, rig):
        g = getattr(self, "_fa", None)
        if g and g[0] is rig:
            return g[1].copy()
        K = self.knee_point(rig)
        l_th = (rig.knee("R") - rig.hip("R")).length
        H_R = K + d(self.BACK_THIGH) * l_th
        hip_L = H_R + (rig.hip("L") - rig.hip("R"))
        l1 = (rig.knee("L") - rig.hip("L")).length
        l2 = (rig.ankle("L") - rig.knee("L")).length
        # Same floor as the kneeling knee: the sole sits KNEE_SURFACE below the knee joint.
        ankle_z = K.z - self.KNEE_SURFACE + rig.ankle("L").z
        dz = hip_L.z - (ankle_z + l2)
        dy = math.sqrt(max(l1 * l1 - dz * dz, 0.0)) * 0.985
        A = Vector((rig.hip("L").x * 1.05, hip_L.y - dy, ankle_z))
        self._fa = (rig, A)
        return A.copy()

    def measure(self, rig, P, c):
        def at(b):
            return P[b].to_translation()
        hip_mid = (at("upperleg01.L") + at("upperleg01.R")) / 2
        sh_mid = (at("upperarm01.L") + at("upperarm01.R")) / 2
        out = {"trunk_from_vertical": sag_angle(sh_mid - hip_mid)}
        hip, knee, ank = at("upperleg01.R"), at("lowerleg01.R"), at("foot.R")
        out["back_hip_extension"] = sag_angle(hip - knee)
        out["back_knee_flexion"] = flexion(knee - hip, ank - knee)
        hip, knee, ank = at("upperleg01.L"), at("lowerleg01.L"), at("foot.L")
        out["front_knee_flexion"] = flexion(knee - hip, ank - knee)
        out["front_shin_from_vertical"] = sag_angle(knee - ank)
        out["front_hip_flexion"] = 180 - flexion(knee - hip, sh_mid - hip_mid)
        return out


# --- 5. Dumbbell biceps curl: 45° view, dumbbell prop ---------------------------------------------


class DumbbellBicepsCurl(Art3Exercise):
    """Standing, a dumbbell in each hand, palms forward; both elbows bend to about 140° and the
    weights lower under control. Elbows stay at the sides. 45° front view (MEDIA_SPEC §3)."""

    slug = "dumbbell-biceps-curl"
    rep_seconds = 2.4
    repeats = 2
    holds = (0.15, 0.85, 0.2, 1.2)
    view = "three_quarter"
    KEYS = {
        "elbow": (10, 80, 140),
        "shoulder": (0, 3, 8),  # upper arm flexion; the elbows stay by the sides
        "abduction": (9, 9, 9),
    }
    keyframes = {"key1_start": 0, "key2_mid": 17, "key3_top": 30}

    def pose(self, rig: Rig, t: float):
        p = self.progress(t)
        c = {k: quad3(p, *v) for k, v in self.KEYS.items()}
        c["p"] = p
        pose = Pose()
        R = trunk_chain(pose, 0.0, 0.0, 0.0)
        place_root(rig, pose, R, rig.mid("upperleg01.L", "upperleg01.R") + Vector((0, 0, -0.004)))
        stand_legs(rig, pose)
        for s, side in (("L", 1), ("R", -1)):
            fl = math.radians(c["shoulder"])
            ab = math.radians(c["abduction"])
            u_up = Vector((side * math.sin(ab), -math.sin(fl), -math.cos(fl) * math.cos(ab))).normalized()
            _, R_fore, u_fore = aim_arm(rig, pose, s, u_up, c["elbow"], F)
            phi = math.atan2(-u_fore.y, -u_fore.z)
            n = Vector((0, -math.cos(phi), math.sin(phi)))
            n = (n + X * -side * 0.25).normalized()  # palms forward and slightly in
            orient_hand(rig, pose, s, R_fore, u_fore, u_fore, n)
        fist(rig, pose)
        return pose, c

    def prop_specs(self):
        return {"dumbbell.L": "dumbbell", "dumbbell.R": "dumbbell"}

    def props(self, rig, P, c):
        return {f"dumbbell.{s}": bone_world(rig, P, f"wrist.{s}", grip_frame(rig, s)) for s in "LR"}

    def measure(self, rig, P, c):
        def at(b):
            return P[b].to_translation()
        hip_mid = (at("upperleg01.L") + at("upperleg01.R")) / 2
        sh_mid = (at("upperarm01.L") + at("upperarm01.R")) / 2
        out = {}
        for s in "LR":
            sh, el, wr = at(f"upperarm01.{s}"), at(f"lowerarm01.{s}"), at(f"wrist.{s}")
            out[f"elbow_flexion_{s}"] = flexion(el - sh, wr - el)
            out[f"shoulder_flexion_{s}"] = sag_angle(-(el - sh)) * -1
        out["trunk_from_vertical"] = abs(sag_angle(sh_mid - hip_mid))
        return out


EXERCISES = {e.slug: e for e in (DeadBug(), ReverseLunge(), BandLateralRaise(), KneelingHipFlexorStretch(),
                                 DumbbellBicepsCurl())}

__all__ = ["EXERCISES", "FPS", "settle"]
