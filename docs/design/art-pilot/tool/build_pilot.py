#!/usr/bin/env python3
"""ART1 illustration pilot: builds AZM's exercise SVGs from hand-authored poses.

Every shape below is a hand-written vector path in a segment's local frame
(the segment points along +x from its parent joint). Each exercise is a
hand-written pose function of the loop phase t in [0, 1): world angles,
joint positions and two-bone IK for planted hands and feet. The script only
samples those poses and writes the files; it does not trace, import or
generate imagery. Rules and joint-angle tables: docs/design/art-pilot/STYLE.md.

Usage (from the repository root):
    python3 docs/design/art-pilot/tool/build_pilot.py

Outputs:
    frontend/assets/exercise_media/pilot/pilot_<slug>_<variant>_{key*,loop,poster}.svg
    docs/design/art-pilot/head-variants.svg
    docs/design/art-pilot/preview.html
"""

from __future__ import annotations

import base64
import math
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[4]
ASSET_DIR = ROOT / "frontend/assets/exercise_media/pilot"
DOC_DIR = ROOT / "docs/design/art-pilot"

CANVAS = 512
SAFE = 41  # 8 % safe margin (MEDIA_SPEC §2.1).
SAMPLES = 24  # Samples per loop; transforms interpolate linearly between them.

# --- Skeleton (px at scale 1; a 388 px standing adult, ~7.5 heads) -----------

PELVIS_TO_LUMBAR = 50
LUMBAR_TO_SHOULDER = 70
NECK = 16
HEAD_R = 24
UPPER_ARM = 74
FOREARM = 66
HAND = 22
THIGH = 98
SHIN = 94
ANKLE_H = 12  # Ankle joint above the sole.
TOE = 44  # Ankle to the ball/toe contact, along the foot.

# --- Palette (STYLE.md §3) ----------------------------------------------------

SKIN = ("#C68A62", "#A9714D")  # (near, far)
HAIR = "#2A1E19"
NAVY = ("#1B3A45", "#102830")  # Trousers/shorts: AZM navy #0F3138, lifted.
SHOE = ("#6E7787", "#565E6B")
SOLE = "#2E333B"
INK = "#0A0A0C"
MAT = "#E9DCC6"
MAT_EDGE = "#D9C8AB"

VARIANTS = {
    "male": {
        "top": ("#1FA2B0", "#17818C"),  # T-shirt, from the 1.8.0 cyan #65CFD7.
        "sleeve": "short",
        "legwear": "shorts",
        "head": "hair",
        "torso_w": 1.15,
        "hip_w": 1.1,
    },
    "female": {
        "top": ("#D8764D", "#B85F3A"),  # Tunic, AZM terracotta (DS1 graphic).
        "sleeve": "long",
        "legwear": "trousers",
        "head": "hijab",
        "torso_w": 1.06,
        "hip_w": 1.18,
    },
}
HIJAB = ("#2C4A57", "#223A45")


# --- Geometry helpers ---------------------------------------------------------


def f(v: float) -> str:
    s = f"{v:.1f}"
    if s.endswith(".0"):
        s = s[:-2]
    return "0" if s == "-0" else s


def polar(p, ang, length):
    r = math.radians(ang)
    return (p[0] + length * math.cos(r), p[1] + length * math.sin(r))


def direction(a, b):
    return math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))


def dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def lerp(a, b, k):
    return a + (b - a) * k


def lerp_p(a, b, k):
    return (lerp(a[0], b[0], k), lerp(a[1], b[1], k))


def ease(k):
    """Cosine ease-in-out on [0, 1]."""
    return (1 - math.cos(math.pi * max(0.0, min(1.0, k)))) / 2


def wave(t):
    """0 at t=0, 1 at t=0.5, back to 0 at t=1, eased at both ends."""
    return (1 - math.cos(2 * math.pi * t)) / 2


def ik(a, c, l1, l2, bend):
    """Middle joint of a two-bone chain from a to c; bend=+1/-1 picks the side.

    bend=+1 puts the joint to the left of a->c when walking from a to c in
    screen space (y down), i.e. a counter-clockwise turn on screen.
    """
    d = min(dist(a, c), l1 + l2 - 0.01)
    base = direction(a, c)
    cos_a = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
    ang = math.degrees(math.acos(max(-1.0, min(1.0, cos_a))))
    return polar(a, base - bend * ang, l1)


def foot_ankle(contact, foot_dir):
    """Ankle position for a foot whose ball/toe touches `contact`."""
    r = math.radians(foot_dir)
    dx = TOE * math.cos(r) - ANKLE_H * math.sin(r)
    dy = TOE * math.sin(r) + ANKLE_H * math.cos(r)
    return (contact[0] - dx, contact[1] - dy)


# --- Poses ----------------------------------------------------------------------
# A pose is a dict of world joints. Side views share one hip and shoulder for
# both sides ("n" near = the model's right side, toward the camera; "f" far).


def side_pose(hip, torso_low_dir, torso_up_dir, head_tilt=0.0):
    lumbar = polar(hip, torso_low_dir, PELVIS_TO_LUMBAR)
    shoulder = polar(lumbar, torso_up_dir, LUMBAR_TO_SHOULDER)
    neck_dir = torso_up_dir + head_tilt * 0.5
    neck_end = polar(shoulder, neck_dir, NECK)
    return {
        "hip": hip,
        "lumbar": lumbar,
        "shoulder": shoulder,
        "neck_dir": neck_dir,
        "neck_end": neck_end,
        "head_dir": torso_up_dir + head_tilt,
    }


def add_leg(p, side, hip, knee, ankle, foot_dir):
    p.update({f"hip_{side}": hip, f"knee_{side}": knee, f"ankle_{side}": ankle, f"foot_{side}": foot_dir})


def add_arm(p, side, shoulder, elbow, wrist, hand_dir):
    p.update({f"sh_{side}": shoulder, f"elbow_{side}": elbow, f"wrist_{side}": wrist, f"hand_{side}": hand_dir})


def arm_fk(p, side, shoulder, upper_dir, fore_dir, hand_dir=None):
    elbow = polar(shoulder, upper_dir, UPPER_ARM)
    wrist = polar(elbow, fore_dir, FOREARM)
    add_arm(p, side, shoulder, elbow, wrist, fore_dir if hand_dir is None else hand_dir)


def leg_fk_up(p, side, ankle, shin_dir_up, thigh_dir_up, foot_dir):
    """Builds a leg from a planted ankle upward; returns the hip."""
    knee = polar(ankle, shin_dir_up, SHIN)
    hip = polar(knee, thigh_dir_up, THIGH)
    add_leg(p, side, hip, knee, ankle, foot_dir)
    return hip


# Squat: feet planted, side view facing right. Keyframes top (t=0) and
# bottom (t=0.5): shin 35° forward of vertical, thigh 15° above horizontal,
# trunk 40° forward, parallel to the shin (neutral spine).
def pose_squat(t):
    k = wave(t)
    floor = 0.0
    ankle = (0.0, floor - ANKLE_H)
    shin = lerp(-91, -55, k)
    thigh = lerp(-90, -165, k)
    p = {}
    hip = leg_fk_up(p, "n", ankle, shin, thigh, 0)
    leg_fk_up(p, "f", ankle, shin, thigh, 0)
    trunk = lerp(-89, -50, k)
    p.update(side_pose(hip, trunk, trunk - lerp(1, 4, k), head_tilt=lerp(-2, -12, k)))
    upper = lerp(96, -4, k)
    fore = lerp(92, -6, k)
    arm_fk(p, "n", p["shoulder"], upper, fore)
    arm_fk(p, "f", p["shoulder"], upper + 3, fore + 3)
    return p


def plank_line(shoulder_h, contact_x, foot_base):
    """Straight body line from the toes to the shoulder at a given height."""
    body = SHIN + THIGH + PELVIS_TO_LUMBAR + LUMBAR_TO_SHOULDER
    theta = 15.0
    for _ in range(40):
        foot_dir = foot_base - theta
        ankle = foot_ankle((contact_x, 0.0), foot_dir)
        rise = shoulder_h - (-ankle[1])
        theta = math.degrees(math.asin(max(-1.0, min(1.0, rise / body))))
    foot_dir = foot_base - theta
    ankle = foot_ankle((contact_x, 0.0), foot_dir)
    return ankle, -theta, foot_dir


def straight_body(ankle, body_dir, foot_dir, head_tilt=0.0):
    p = {}
    knee = polar(ankle, body_dir, SHIN)
    hip = polar(knee, body_dir, THIGH)
    add_leg(p, "n", hip, knee, ankle, foot_dir)
    add_leg(p, "f", hip, knee, ankle, foot_dir)
    p.update(side_pose(hip, body_dir, body_dir, head_tilt))
    return p


# Push-up: toes planted, hands planted under the top-position shoulders.
# Top: arms straight. Bottom: elbows ~90°, chest a fist above the floor.
def pose_push_up(t):
    k = wave(t)
    top = plank_line(146, 0.0, 84)
    sh_top = straight_body(*top)["shoulder"]
    ankle, body_dir, foot_dir = plank_line(lerp(146, 74, k), 0.0, 84)
    p = straight_body(ankle, body_dir, foot_dir, head_tilt=-4)
    wrist = (sh_top[0] + 4, -7.0)
    for side in ("n", "f"):
        elbow = ik(p["shoulder"], wrist, UPPER_ARM, FOREARM, -1)
        add_arm(p, side, p["shoulder"], elbow, wrist, 0)
    return p


# Forearm plank: a 4 s breathing hold. Elbows under the shoulders, forearms
# flat and parallel, one straight line from the ankle to the ear.
def pose_plank(t):
    k = wave(t)
    ankle, body_dir, foot_dir = plank_line(86, 0.0, 84)
    p = straight_body(ankle, body_dir, foot_dir, head_tilt=-3)
    p["breath"] = k
    elbow = polar(p["shoulder"], 88, UPPER_ARM)
    for side in ("n", "f"):
        wrist = polar(elbow, 0, FOREARM)
        add_arm(p, side, p["shoulder"], elbow, wrist, 0)
    return p


# Forward lunge, right (near) leg forward. Stand -> step and lower -> push
# back -> stand. Back toe stays planted; the front foot swings in an arc.
def pose_forward_lunge(t):
    stance_x = 0.0
    if t < 0.5:
        k = ease(t / 0.5)
        swing = math.sin(math.pi * min(1.0, t / 0.3)) if t < 0.3 else 0.0
    else:
        k = ease((1 - t) / 0.5)
        swing = math.sin(math.pi * min(1.0, (1 - t) / 0.3)) if t > 0.7 else 0.0
    stride = 194.0
    front_contact_x = stance_x + TOE + stride * ease(min(1.0, k * 1.6))
    lift = 26 * swing
    front_foot = lerp(0, -14, swing)
    front_ankle = foot_ankle((front_contact_x, -lift), front_foot)
    back_foot = lerp(0, 52, k)
    back_ankle = foot_ankle((stance_x + TOE, 0.0), back_foot)
    hip = (lerp(stance_x + 1, stance_x + 100, k), lerp(-(SHIN + THIGH + ANKLE_H) + 0.3, -120, k))
    p = {}
    add_leg(p, "n", hip, ik(hip, front_ankle, THIGH, SHIN, 1), front_ankle, front_foot)
    add_leg(p, "f", hip, ik(hip, back_ankle, THIGH, SHIN, 1), back_ankle, back_foot)
    trunk = lerp(-89, -86, k)
    p.update(side_pose(hip, trunk, trunk - 1, head_tilt=-3))
    arm_fk(p, "n", p["shoulder"], lerp(94, 88, k), lerp(88, 70, k))
    arm_fk(p, "f", p["shoulder"], lerp(88, 96, k), lerp(84, 82, k))
    return p


# Jumping jack, front view: closed (t=0) -> airborne -> open (t=0.5) ->
# airborne -> closed. Soft knees on each landing.
def pose_jumping_jack(t):
    k = wave(t)
    # Airborne between the two landings, highest mid-transition.
    swing = abs(math.sin(2 * math.pi * t))
    air = 16 * swing ** 1.5
    p = {"front": True}
    feet_half = lerp(17, 78, k)
    # Knees ~18° bent at each landing, near straight in the air; the hip
    # height follows from that and the foot spacing.
    flex = math.radians(lerp(18, 4, swing))
    reach = math.sqrt(THIGH**2 + SHIN**2 + 2 * THIGH * SHIN * math.cos(flex))
    ankle_y = -ANKLE_H - air
    hip_y = ankle_y - math.sqrt(reach**2 - (feet_half - 13) ** 2)
    hip = (0.0, hip_y)
    for side, sgn in (("n", 1), ("f", -1)):
        ankle = (sgn * feet_half, ankle_y)
        hip_s = (sgn * 13, hip_y)
        knee = ik(hip_s, ankle, THIGH, SHIN, sgn)
        add_leg(p, side, hip_s, knee, ankle, 0)
    p.update(side_pose(hip, -90, -90))
    p["head_dir"] = -90
    alpha_u = lerp(12, 168, k)
    alpha_f = lerp(8, 186, k)
    for side, sgn in (("n", 1), ("f", -1)):
        sh = (sgn * 30, p["shoulder"][1] + 6)
        up = 90 - sgn * alpha_u if sgn > 0 else 90 + alpha_u
        fo = 90 - sgn * alpha_f if sgn > 0 else 90 + alpha_f
        arm_fk(p, side, sh, up, fo)
    return p


# Crunch, supine, head left. The lumbar segment stays on the floor; only the
# thoracic segment curls ~32° (shoulder blades clear the floor).
def pose_crunch(t):
    if t < 0.45:
        k = ease(t / 0.4)
    elif t < 0.55:
        k = 1.0
    else:
        k = ease((1 - t) / 0.45)
    hip = (0.0, -27.0)
    p = {}
    ankle = foot_ankle((128.0 + TOE, 0.0), 0)
    for side in ("n", "f"):
        add_leg(p, side, hip, ik(hip, ankle, THIGH, SHIN, 1), ankle, 0)
    up = 180 + lerp(0, 32, k)
    p.update(side_pose(hip, 180, up, head_tilt=lerp(-4, 14, k)))
    upper = lerp(4, -10, k)
    arm_fk(p, "n", p["shoulder"], upper, upper - 2, upper - 4)
    arm_fk(p, "f", p["shoulder"], upper - 4, upper - 6, upper - 8)
    return p


EXERCISES = [
    # slug, file stem, pose, loop seconds, floor y, scale, view, mat, keyframes
    ("bodyweight-squat", "bodyweight_squat", pose_squat, 2.0, 448, 1.0, "side", False,
     [(0.0, "top"), (0.25, "mid"), (0.5, "bottom")]),
    ("push-up", "push_up", pose_push_up, 2.0, 400, 0.9, "side", True,
     [(0.0, "top"), (0.25, "mid"), (0.5, "bottom")]),
    ("plank", "plank", pose_plank, 4.0, 400, 0.9, "side", True,
     [(0.0, "exhale"), (0.5, "inhale")]),
    ("forward-lunge", "forward_lunge", pose_forward_lunge, 2.4, 448, 1.0, "side", False,
     [(0.0, "stand"), (0.17, "step"), (0.5, "bottom")]),
    ("jumping-jack", "jumping_jack", pose_jumping_jack, 1.2, 452, 0.84, "front", False,
     [(0.0, "closed"), (0.25, "air"), (0.5, "open")]),
    ("crunch", "crunch", pose_crunch, 2.0, 400, 0.9, "side", True,
     [(0.0, "down"), (0.5, "up")]),
]


# --- Shapes (local frames: +x along the segment, +y = the front/face side) ----


def capsule(length, w0, w1, start=0.0):
    r0, r1 = w0 / 2, w1 / 2
    return (
        f"M{f(start)} {f(-r0)}L{f(length)} {f(-r1)}"
        f"A{f(r1)} {f(r1)} 0 0 1 {f(length)} {f(r1)}"
        f"L{f(start)} {f(r0)}A{f(r0)} {f(r0)} 0 0 1 {f(start)} {f(-r0)}Z"
    )


def side_torso_up(w):
    # Lumbar (x=0) to the shoulder joint (x=70); back at -y, chest at +y.
    return (
        f"M-4 {f(-19 * w)}C24 {f(-23 * w)} 56 {f(-25 * w)} 74 {f(-17 * w)}"
        f"Q86 {f(-8 * w)} 84 {f(6 * w)}C80 {f(23 * w)} 60 {f(25 * w)} 40 {f(22 * w)}"
        f"C22 {f(20 * w)} 6 {f(19 * w)} -4 {f(18 * w)}Z"
    )


def side_torso_low(w, start=-12):
    # Hip joint (x=0) to the lumbar joint (x=50); seat at -y.
    return (
        f"M{start} {f(-17 * w)}Q{start - 8} {f(-26 * w)} {start + 8} {f(-25 * w)}"
        f"L54 {f(-20 * w)}L54 {f(19 * w)}L{start + 6} {f(20 * w)}"
        f"Q{start - 6} {f(16 * w)} {start} {f(-17 * w)}Z"
    )


def front_torso_up(w):
    return (
        f"M-4 {f(-24 * w)}C30 {f(-25 * w)} 56 {f(-30 * w)} 70 {f(-38 * w)}"
        f"Q84 {f(-36 * w)} 84 {f(-22 * w)}L84 {f(22 * w)}Q84 {f(36 * w)} 70 {f(38 * w)}"
        f"C56 {f(30 * w)} 30 {f(25 * w)} -4 {f(24 * w)}Z"
    )


def front_torso_low(w, start=-14):
    return (
        f"M{start} {f(-30 * w)}L54 {f(-25 * w)}L54 {f(25 * w)}L{start} {f(30 * w)}"
        f"Q{start - 8} 0 {start} {f(-30 * w)}Z"
    )


SHOE_SIDE = "M-17 12L46 12Q54 12 51 4Q46 -4 26 -6L10 -12Q-6 -15 -15 -6Q-19 2 -17 12Z"
SOLE_SIDE = "M-17 9L50 9Q53 9 52 12L-17 12Z"
SHOE_FRONT = "M-18 0Q-20 15 -7 15L8 15Q20 15 18 1Q13 -10 0 -10Q-14 -10 -18 0Z"
HAND_SIDE = capsule(HAND, 17, 12)


def head_side(kind):
    # Neck top at the origin; +x = crown direction, +y = face direction.
    skull = (
        "M2 -10C4 -21 16 -25 27 -24C40 -23 48 -12 48 1C48 11 44 18 38 21L32 23"
        "L26 28Q23 29 21 26L17 23Q12 23 8 21Q2 17 2 8Z"
    )
    if kind == "hijab":
        wrap = (
            "M-15 -25C-6 -30 6 -31 16 -30C36 -31 52 -18 51 1C50 13 46 19 40 22"
            "C36 15 30 13 23 14C17 15 12 17 8 20C1 22 -9 22 -15 19Z"
        )
        return [("skin", skull), ("hijab", wrap)]
    hair = (
        "M5 -19C13 -28 35 -29 44 -17C50 -9 50 7 42 17C38 12 35 8 31 5"
        "C27 2 23 -4 21 -8C17 -10 12 -12 7 -12Z"
    )
    ear = "M19 -9Q14 -5 17 2Q22 4 24 -1Q24 -8 19 -9Z"
    return [("skin", skull), ("hair", hair), ("skin_far", ear)]


def head_front(kind):
    face = "M2 -16C-2 -4 0 10 8 17C14 22 20 23 26 23C38 23 49 14 49 0C49 -14 40 -23 26 -23C14 -23 6 -22 2 -16Z"
    if kind == "hijab":
        wrap = (
            "M-14 -34C-18 -12 -18 12 -14 34C-4 33 4 26 8 19C2 8 2 -8 8 -19"
            "C14 -25 38 -25 45 -16C50 -8 50 8 45 16C52 10 54 0 53 -8C51 -30 34 -33 26 -33"
            "C12 -34 -2 -35 -14 -34ZM45 16C38 24 14 24 8 19C14 30 40 30 45 16Z"
        )
        return [("skin", face), ("hijab", wrap)]
    ears = "M16 -22Q20 -28 25 -24L23 -20ZM16 22Q20 28 25 24L23 20Z"
    hair = (
        "M14 -21C18 -27 38 -28 47 -17C52 -8 52 8 47 17C38 28 18 27 14 21"
        "C20 18 28 16 35 10C37 4 37 -4 35 -10C28 -16 20 -18 14 -21Z"
    )
    return [("skin", face), ("skin_far", ears), ("hair", hair)]


def colours(variant):
    v = VARIANTS[variant]
    return {
        "skin": SKIN,
        "skin_far": (SKIN[1], SKIN[1]),
        "hair": (HAIR, HAIR),
        "hijab": HIJAB,
        "top": v["top"],
        "legs": NAVY,
        "shoe": SHOE,
        "sole": (SOLE, SOLE),
    }


# Segment definitions: (key, origin joint, end joint or angle key, layers).
# Layers: list of (colour role, path). Colour role resolves near/far by depth.


def limb_layers(variant, view):
    v = VARIANTS[variant]
    thigh_len = THIGH
    shin_len = SHIN
    out = {}
    if v["legwear"] == "shorts":
        # Loose shorts to just below the knee (MEDIA_SPEC §4); bare shin.
        out["thigh"] = [("legs", capsule(thigh_len + 4, 48, 34, start=-4))]
        out["shin"] = [("skin", capsule(shin_len, 28, 20))]
    else:
        out["thigh"] = [("legs", capsule(thigh_len, 50, 38))]
        out["shin"] = [("legs", capsule(shin_len - 4, 37, 30))]
    if v["head"] == "hijab":
        # Tunic hem over the upper thigh.
        out["thigh"].append(("top", capsule(40, 52, 48, start=-8)))
    if v["sleeve"] == "short":
        out["upper"] = [("skin", capsule(UPPER_ARM, 25, 20)), ("top!", capsule(34, 30, 28, start=2))]
        out["fore"] = [("skin", capsule(FOREARM, 20, 15))]
    else:
        out["upper"] = [("top!", capsule(UPPER_ARM, 28, 23))]
        out["fore"] = [("top!", capsule(FOREARM - 6, 23, 18))]
    out["hand"] = [("skin", HAND_SIDE)]
    out["foot"] = [("shoe", SHOE_FRONT if view == "front" else SHOE_SIDE)] + (
        [] if view == "front" else [("sole", SOLE_SIDE)]
    )
    return out


def segments(pose, variant, view):
    """Ordered draw list: (name, origin, angle, layers, depth)."""
    v = VARIANTS[variant]
    limbs = limb_layers(variant, view)
    tw, hw = v["torso_w"], v["hip_w"]
    seat_start = -18 if v["head"] == "hijab" else -12
    if view == "front":
        torso_low = [("legs", front_torso_low(hw))]
        if v["head"] == "hijab":
            torso_low.append(("top", front_torso_low(hw * 1.08, start=-34)))
        else:
            torso_low.append(("top", "M20 -27L54 -25L54 25L20 27Z"))
        torso_up = [("top", front_torso_up(tw))]
        head = head_front(v["head"])
    else:
        torso_low = [("legs", side_torso_low(hw))]
        torso_low.append(("top", side_torso_low(hw * 1.04, start=seat_start) if v["head"] == "hijab"
                          else "M18 -23L54 -21L54 20L18 21Z"))
        torso_up = [("top", side_torso_up(tw))]
        head = head_side(v["head"])
    neck = [("skin", capsule(NECK + 6, 17, 16, start=-4))]
    if v["head"] == "hijab":
        neck = [("hijab", capsule(NECK + 8, 30, 26, start=-8))]

    def leg(side, depth):
        return [
            (f"thigh_{side}", pose[f"hip_{side}"], direction(pose[f"hip_{side}"], pose[f"knee_{side}"]), limbs["thigh"], depth),
            (f"shin_{side}", pose[f"knee_{side}"], direction(pose[f"knee_{side}"], pose[f"ankle_{side}"]), limbs["shin"], depth),
            (f"foot_{side}", pose[f"ankle_{side}"], pose[f"foot_{side}"], limbs["foot"], depth),
        ]

    def arm(side, depth):
        return [
            (f"upper_{side}", pose[f"sh_{side}"], direction(pose[f"sh_{side}"], pose[f"elbow_{side}"]), limbs["upper"], depth),
            (f"fore_{side}", pose[f"elbow_{side}"], direction(pose[f"elbow_{side}"], pose[f"wrist_{side}"]), limbs["fore"], depth),
            (f"hand_{side}", pose[f"wrist_{side}"], pose[f"hand_{side}"], limbs["hand"], depth),
        ]

    trunk = [
        ("torso_low", pose["hip"], direction(pose["hip"], pose["lumbar"]), torso_low, 0),
        ("neck", pose["shoulder"], pose["neck_dir"], neck, 0),
        ("torso_up", pose["lumbar"], direction(pose["lumbar"], pose["shoulder"]), torso_up, 0),
        ("head", pose["neck_end"], pose["head_dir"], head, 0),
    ]
    if view == "front":
        return leg("f", 0) + leg("n", 0) + trunk + arm("f", 0) + arm("n", 0)
    return arm("f", 1) + leg("f", 1) + trunk[:1] + leg("n", 0) + trunk[1:] + arm("n", 0)


# --- SVG writing ----------------------------------------------------------------


def frame_transform(exercise):
    """Places the figure: union bounding box centred, floor at its line."""
    _, _, pose_fn, _, floor_y, scale, _, _, _ = exercise
    xs = []
    for i in range(SAMPLES):
        p = pose_fn(i / SAMPLES)
        for key, val in p.items():
            # Hands and elbows swing wide; centre the body, not the reach.
            if isinstance(val, tuple) and not key.startswith(("wrist", "elbow")):
                xs.append(val[0])
    lo, hi = min(xs), max(xs)
    head_pad = HEAD_R + 22
    cx = (lo + hi) / 2
    # Then nudge so the full reach (hands, toes, head) stays in the safe area.
    reach = [v[0] for i in range(SAMPLES) for v in pose_fn(i / SAMPLES).values() if isinstance(v, tuple)]
    left = CANVAS / 2 + (min(reach) - head_pad - cx) * scale
    right = CANVAS / 2 + (max(reach) + head_pad - cx) * scale
    if right > CANVAS - SAFE:
        cx += (right - (CANVAS - SAFE)) / scale
    elif left < SAFE:
        cx -= (SAFE - left) / scale
    return cx, floor_y, scale, (lo - head_pad, hi + head_pad)


def to_canvas(pt, cx, floor_y, scale):
    return (CANVAS / 2 + (pt[0] - cx) * scale, floor_y + pt[1] * scale)


def render_layers(layers, cols, depth):
    out = []
    for role, d in layers:
        # "role!" adds a hairline in the role's far shade, so a sleeve reads
        # against a top of the same colour.
        edge = role.endswith("!")
        pair = cols[role.rstrip("!")]
        stroke = f' stroke="{pair[1]}" stroke-width="2.5"' if edge and depth == 0 else ""
        out.append(f'<path fill="{pair[depth]}"{stroke} d="{d}"/>')
    return "".join(out)


def unwrap(angles):
    out = [angles[0]]
    for a in angles[1:]:
        prev = out[-1]
        while a - prev > 180:
            a -= 360
        while a - prev < -180:
            a += 360
        out.append(a)
    return out


def shadow_of(pose):
    """Contact shadow (centre x, half width, opacity) from what is near the floor."""
    pts = [v for k, v in pose.items() if isinstance(v, tuple) and v[1] > -50]
    for side in ("n", "f"):
        pts.append(polar(pose[f"ankle_{side}"], pose[f"foot_{side}"], TOE))
    xs = [q[0] for q in pts]
    lift = max(0.0, -max(pose["ankle_n"][1], pose["ankle_f"][1]) - ANKLE_H - 1)
    rx = ((max(xs) - min(xs)) / 2 + 30) * (1 - lift / 80)
    return (min(xs) + max(xs)) / 2, rx, 0.14 - lift / 250


def background(exercise, cx, floor_y, scale, extent, shadows, dur=None):
    _, _, _, _, _, _, _, mat, _ = exercise
    lo = CANVAS / 2 + (extent[0] - cx) * scale
    hi = CANVAS / 2 + (extent[1] - cx) * scale
    parts = []
    if mat:
        parts.append(
            f'<rect x="{f(lo - 6)}" y="{f(floor_y - 3)}" width="{f(hi - lo + 12)}" height="10" rx="5" fill="{MAT}"/>'
            f'<rect x="{f(lo - 6)}" y="{f(floor_y + 4)}" width="{f(hi - lo + 12)}" height="3" rx="1.5" fill="{MAT_EDGE}"/>'
        )
    else:
        parts.append(
            f'<path d="M{SAFE} {floor_y}H{CANVAS - SAFE}" stroke="{INK}" stroke-opacity=".10" stroke-width="3" stroke-linecap="round"/>'
        )
    cxs = [f(CANVAS / 2 + (sx - cx) * scale) for sx, _, _ in shadows]
    rxs = [f(rx * scale) for _, rx, _ in shadows]
    ops = [f"{op:.3f}" for _, _, op in shadows]
    shadow = f'<ellipse cx="{cxs[0]}" cy="{f(floor_y + 1)}" rx="{rxs[0]}" ry="7" fill="{INK}" fill-opacity="{ops[0]}"'
    anims = ""
    for attr, vals in (("cx", cxs), ("rx", rxs), ("fill-opacity", ops)):
        if dur and len(set(vals)) > 1:
            anims += f'<animate attributeName="{attr}" dur="{f(dur)}s" repeatCount="indefinite" values="{";".join(vals)}"/>'
    shadow += f">{anims}</ellipse>" if anims else "/>"
    parts.append(shadow)
    return "".join(parts)


def svg_doc(title, body):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512" '
        f'role="img" aria-label="{title}">'
        f"<title>{title}</title>"
        "<!-- AZM ART1 illustration pilot (D-046). Hand-authored vector poses; not for production "
        "until a coach approves every pose (MEDIA_SPEC D-003, §9). -->"
        f"{body}</svg>\n"
    )


def static_svg(exercise, variant, t, label):
    slug, stem, pose_fn, _, _, _, view, _, _ = exercise
    cx, floor_y, scale, extent = frame_transform(exercise)
    cols = colours(variant)
    pose = pose_fn(t)
    body = [background(exercise, cx, floor_y, scale, extent, [shadow_of(pose)])]
    for name, origin, ang, layers, depth in segments(pose, variant, view):
        o = to_canvas(origin, cx, floor_y, scale)
        inner = render_layers(layers, cols, depth)
        extra = ""
        if name == "torso_up" and "breath" in pose:
            extra = f" scale(1 {1 + 0.05 * pose['breath']:.3f})"
        body.append(f'<g transform="translate({f(o[0])} {f(o[1])}) rotate({f(ang)}) scale({scale}){extra}">{inner}</g>')
    return svg_doc(f"{slug} {variant} {label}", "".join(body))


def loop_svg(exercise, variant):
    slug, stem, pose_fn, dur, _, _, view, _, _ = exercise
    cx, floor_y, scale, extent = frame_transform(exercise)
    cols = colours(variant)
    poses = [pose_fn(i / SAMPLES) for i in range(SAMPLES)] + [pose_fn(0.0)]
    per = [segments(p, variant, view) for p in poses]
    body = [background(exercise, cx, floor_y, scale, extent, [shadow_of(p) for p in poses], dur)]
    rep = 'dur="{d}s" repeatCount="indefinite"'.format(d=f(dur))
    for idx, (name, _, _, layers, depth) in enumerate(per[0]):
        origins = [to_canvas(seg[idx][1], cx, floor_y, scale) for seg in per]
        angles = unwrap([seg[idx][2] for seg in per])
        inner = render_layers(layers, cols, depth)
        tr0 = f"{f(origins[0][0])} {f(origins[0][1])}"
        moves = max(dist(origins[0], o) for o in origins) > 0.05
        turns = max(abs(a - angles[0]) for a in angles) > 0.05
        g = f'<g transform="translate({tr0})">'
        if moves:
            vals = ";".join(f"{f(o[0])} {f(o[1])}" for o in origins)
            g += f'<animateTransform attributeName="transform" type="translate" {rep} values="{vals}"/>'
        g += f'<g transform="rotate({f(angles[0])})">'
        if turns:
            vals = ";".join(f(a) for a in angles)
            g += f'<animateTransform attributeName="transform" type="rotate" {rep} values="{vals}"/>'
        if name == "torso_up" and "breath" in poses[0]:
            sv = ";".join(f"1 {1 + 0.05 * p['breath']:.3f}" for p in poses)
            g += f'<g transform="scale({scale})"><g>' \
                 f'<animateTransform attributeName="transform" type="scale" {rep} values="{sv}"/>{inner}</g></g>'
        else:
            g += f'<g transform="scale({scale})">{inner}</g>'
        g += "</g></g>"
        body.append(g)
    return svg_doc(f"{slug} {variant} loop", "".join(body))


def head_variants_svg():
    cols_m = colours("male")
    cols_f = colours("female")
    body = []
    for i, (kind, cols) in enumerate((("hair", cols_m), ("hijab", cols_f), ("hair", cols_f))):
        x = 90 + i * 166
        body.append(f'<g transform="translate({x} 330) rotate(-90) scale(2.2)">{render_layers(head_side(kind), cols, 0)}</g>')
        body.append(f'<g transform="translate({x} 180) rotate(-90) scale(1.6)">{render_layers(head_front(kind), cols, 0)}</g>')
    labels = ("male", "female, hijab (default)", "female, no head covering")
    return svg_doc("AZM head variants: " + ", ".join(labels), "".join(body))


# --- Preview page ---------------------------------------------------------------


def data_uri(svg):
    return "data:image/svg+xml;base64," + base64.b64encode(svg.encode()).decode()


def preview_html(cards, heads):
    rows = []
    for slug, title, cue, items in cards:
        cells = []
        for variant, loop, keys in items:
            for bg in ("white", "rest"):
                cells.append(
                    f'<figure class="tile {bg}"><img alt="{slug} {variant} loop on {bg}" src="{loop}"/>'
                    f"<figcaption>{variant} · {'player white' if bg == 'white' else 'rest blue'}</figcaption></figure>"
                )
            strip = "".join(
                f'<figure class="key"><img alt="{slug} {variant} {lab}" src="{uri}"/><figcaption>{lab}</figcaption></figure>'
                for lab, uri in keys
            )
            cells.append(f'<div class="keys"><span>{variant} keyframes</span>{strip}</div>')
        rows.append(
            f'<section><h2>{title} <code>{slug}</code></h2><p class="cue">{cue}</p>'
            f'<div class="grid">{"".join(cells)}</div></section>'
        )
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>AZM Art Pilot</title>
<style>
:root {{ --page:#F8F8F8; --card:#FFFFFF; --text:#000000; --muted:#6E6E6E; --line:#E1E1E1;
  --well:#FAFAFA; --rest-a:#0074FF; --rest-b:#004BFF; }}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{ --page:#0A0A0C; --card:#1C1C1E;
  --text:#FFFFFF; --muted:#B3B3B3; --line:#3E3E3E; }} }}
:root[data-theme="dark"] {{ --page:#0A0A0C; --card:#1C1C1E; --text:#FFFFFF; --muted:#B3B3B3; --line:#3E3E3E; }}
* {{ box-sizing:border-box; }}
body {{ margin:0; background:var(--page); color:var(--text);
  font:15px/1.45 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }}
main {{ max-width:1180px; margin:0 auto; padding:24px 16px 64px; }}
h1 {{ font-size:24px; margin:0 0 4px; }}
h2 {{ font-size:18px; margin:0 0 4px; }}
code {{ font-size:13px; color:var(--muted); }}
.lead, .cue {{ color:var(--muted); margin:0 0 12px; max-width:80ch; }}
section {{ background:var(--card); border:1px solid var(--line); border-radius:16px; padding:16px; margin:16px 0; }}
.grid {{ display:grid; grid-template-columns:repeat(4, minmax(0, 1fr)); gap:12px; }}
.keys {{ grid-column:span 2; display:flex; gap:8px; align-items:flex-start; flex-wrap:wrap; }}
.keys span {{ width:100%; font-size:12px; color:var(--muted); }}
.tile {{ margin:0; border-radius:14px; overflow:hidden; border:1px solid var(--line); }}
.tile img {{ display:block; width:100%; height:auto; aspect-ratio:1; }}
.tile.white {{ background:var(--well); }}
.tile.rest {{ background:linear-gradient(var(--rest-a), var(--rest-b)); }}
.tile figcaption {{ font-size:12px; padding:6px 10px; background:var(--card); color:var(--muted); }}
.key {{ margin:0; width:96px; }}
.key img {{ width:96px; height:96px; background:var(--well); border:1px solid var(--line); border-radius:10px; }}
.key figcaption {{ font-size:11px; color:var(--muted); text-align:center; }}
.heads img {{ width:100%; max-width:512px; background:var(--well); border-radius:14px; }}
@media (max-width: 760px) {{ .grid {{ grid-template-columns:repeat(2, minmax(0, 1fr)); }} }}
</style>
</head>
<body><main>
<h1>AZM exercise illustration pilot (ART1)</h1>
<p class="lead">Six exercises, male and female variants, looping on the player's white media well and on the blue rest screen.
Hand-authored vector poses for the owner's style decision (D-046). Not approved for production: a coach must review every pose (MEDIA_SPEC §9).
Joint-angle tables are in STYLE.md.</p>
{"".join(rows)}
<section class="heads"><h2>Head variants</h2><p class="cue">Male; female with sports hijab (MEDIA_SPEC §4 default); female without head covering (optional variant, not P0).</p>
<img alt="Head variants" src="{heads}"/></section>
</main></body></html>
"""


CUES = {
    "bodyweight-squat": "Side view, hip height. Feet flat, knees track over the toes, trunk parallel to the shin, neutral spine; 1 s down, 1 s up.",
    "push-up": "Low side view. One straight line ankle-hip-shoulder-ear; hands under shoulders; elbows back ~45° from the trunk; 1 s down, 1 s up.",
    "plank": "Low side view. Elbows under shoulders, forearms parallel, straight line ankle to ear, visible breathing; 4 s breath cycle.",
    "forward-lunge": "Side view. Right leg steps forward; front shin near vertical, knee over the ankle; back knee hovers above the floor; trunk upright; 2.4 s per rep.",
    "jumping-jack": "Front view, chest height. Land softly on the balls of the feet with bent knees tracking over the toes; arms meet overhead; 1.2 s per rep.",
    "crunch": "Low side view. Lower back stays on the floor; shoulder blades curl ~30°; chin a fist from the chest; arms reach toward the knees; 2 s per rep.",
}
TITLES = {
    "bodyweight-squat": "Bodyweight squat",
    "push-up": "Push-up",
    "plank": "Forearm plank",
    "forward-lunge": "Forward lunge",
    "jumping-jack": "Jumping jack",
    "crunch": "Crunch",
}


def angle_between(d1, d2):
    a = abs((d1 - d2 + 180) % 360 - 180)
    return a


def joint_angles(p):
    """Coach-check angles in degrees for the near side (0 = straight joint)."""
    hip, knee, ankle = p["hip_n"], p["knee_n"], p["ankle_n"]
    sh, elbow, wrist = p["sh_n"], p["elbow_n"], p["wrist_n"]
    trunk = direction(p["hip"], p["shoulder"])
    out = {
        "knee flexion": angle_between(direction(hip, knee), direction(knee, ankle)),
        ("hip abduction" if p.get("front") else "hip flexion"): 180 - angle_between(trunk, direction(hip, knee)),
        "ankle dorsiflexion": 90 - angle_between(direction(ankle, knee), p["foot_n"]),
        "elbow flexion": angle_between(direction(sh, elbow), direction(elbow, wrist)),
        ("shoulder abduction" if p.get("front") else "shoulder flexion"): angle_between(direction(p["shoulder"], p["hip"]), direction(sh, elbow)),
        "trunk from vertical": angle_between(trunk, -90),
        "spine curl (lumbar vs thoracic)": angle_between(
            direction(p["hip"], p["lumbar"]), direction(p["lumbar"], p["shoulder"])),
        "neck/head vs trunk": angle_between(p["head_dir"], direction(p["lumbar"], p["shoulder"])),
    }
    if not p.get("front"):
        out["body line ankle-hip vs hip-shoulder"] = angle_between(direction(ankle, hip), trunk)
    if "knee_f" in p:
        out["far knee flexion"] = angle_between(direction(p["hip_f"], p["knee_f"]), direction(p["knee_f"], p["ankle_f"]))
    return out


def check_rig():
    """Fails if any sampled frame stretches a limb (an unreachable IK target)."""
    bones = (("hip", "knee", THIGH), ("knee", "ankle", SHIN), ("sh", "elbow", UPPER_ARM), ("elbow", "wrist", FOREARM))
    for ex in EXERCISES:
        for i in range(SAMPLES):
            p = ex[2](i / SAMPLES)
            for side in ("n", "f"):
                for a, b, length in bones:
                    gap = abs(dist(p[f"{a}_{side}"], p[f"{b}_{side}"]) - length)
                    assert gap < 0.5, (ex[0], i, side, a, b, gap)


def print_angles():
    for ex in EXERCISES:
        slug, _, pose_fn, *_r, keys = ex
        print(f"## {slug}")
        for t, label in keys:
            a = joint_angles(pose_fn(t))
            print(f"  {label:7s} " + "; ".join(f"{k} {v:.0f}" for k, v in a.items()))


def main():
    check_rig()
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    for old in ASSET_DIR.glob("pilot_*.svg"):
        old.unlink()
    cards = []
    for ex in EXERCISES:
        slug, stem, *_rest, keys = ex
        items = []
        for variant in VARIANTS:
            base = f"pilot_{stem}_{variant}"
            key_uris = []
            for i, (t, label) in enumerate(keys, start=1):
                svg = static_svg(ex, variant, t, label)
                (ASSET_DIR / f"{base}_key{i}_{label}.svg").write_text(svg)
                key_uris.append((label, data_uri(svg)))
            (ASSET_DIR / f"{base}_poster.svg").write_text(static_svg(ex, variant, 0.0, "poster"))
            loop = loop_svg(ex, variant)
            (ASSET_DIR / f"{base}_loop.svg").write_text(loop)
            items.append((variant, data_uri(loop), key_uris))
        cards.append((slug, TITLES[slug], CUES[slug], items))
    heads = head_variants_svg()
    (DOC_DIR / "head-variants.svg").write_text(heads)
    (DOC_DIR / "preview.html").write_text(preview_html(cards, data_uri(heads)))


if __name__ == "__main__":
    import sys

    print_angles() if "--angles" in sys.argv else main()
