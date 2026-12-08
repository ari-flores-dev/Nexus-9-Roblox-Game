"""Generates first-pass R15 KeyframeSequences for Nexus 9 as Rojo .model.json files.

Run from the repo root:  python3 tools/animations/generate.py
Output goes to assets/animations/, which Rojo places in ServerStorage.NexusAnimations.
Each file is one KeyframeSequence that can be uploaded from Studio (see docs/ANIMATIONS.md).

Poses are joint rotations in degrees: (pitch about X, yaw about Y, roll about Z), applied as
yaw * pitch * roll in the joint's frame, plus an optional translation (only used on the root).
On R15 joints: +pitch swings a limb forward (arms and legs) or leans the torso back,
-pitch on a knee bends it, +pitch on an elbow bends it, +roll on the right arm lifts it out
to the side (-roll for the left arm), +yaw swings an arm toward the left and turns the
torso to the left.
"""

import json
import math
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "animations")

# Joint tree: pose name -> parent pose name. The pose for a part drives the Motor6D that
# attaches it to its parent (LowerTorso drives Root, UpperTorso drives Waist, and so on).
PARENT = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "LeftUpperArm": "UpperTorso",
    "LeftLowerArm": "LeftUpperArm",
    "LeftHand": "LeftLowerArm",
    "RightUpperArm": "UpperTorso",
    "RightLowerArm": "RightUpperArm",
    "RightHand": "RightLowerArm",
    "LeftUpperLeg": "LowerTorso",
    "LeftLowerLeg": "LeftUpperLeg",
    "LeftFoot": "LeftLowerLeg",
    "RightUpperLeg": "LowerTorso",
    "RightLowerLeg": "RightUpperLeg",
    "RightFoot": "RightLowerLeg",
}

# Short names used in the tables below.
J = {
    "root": "LowerTorso",
    "waist": "UpperTorso",
    "neck": "Head",
    "lsh": "LeftUpperArm",
    "lel": "LeftLowerArm",
    "lwr": "LeftHand",
    "rsh": "RightUpperArm",
    "rel": "RightLowerArm",
    "rwr": "RightHand",
    "lhip": "LeftUpperLeg",
    "lknee": "LeftLowerLeg",
    "lank": "LeftFoot",
    "rhip": "RightUpperLeg",
    "rknee": "RightLowerLeg",
    "rank": "RightFoot",
}

PRIORITY = {"Idle": 0, "Movement": 1, "Action": 2, "Action2": 3, "Action3": 4, "Action4": 5, "Core": 1000}
EASING = {"Linear": 0, "Constant": 1, "Elastic": 2, "Cubic": 3, "Bounce": 4}


def rot(pitch=0.0, yaw=0.0, roll=0.0):
    p, y, r = (math.radians(v) for v in (pitch, yaw, roll))
    rx = [[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]]
    ry = [[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]]
    rz = [[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]]

    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

    m = mul(mul(ry, rx), rz)
    return [[round(v, 5) for v in row] for row in m]


def pose_props(spec, weight):
    pitch, yaw, roll = (list(spec) + [0, 0, 0])[:3] if not isinstance(spec, dict) else spec.get("r", (0, 0, 0))
    move = spec.get("t", (0, 0, 0)) if isinstance(spec, dict) else (0, 0, 0)
    return {
        "Weight": weight,
        "EasingStyle": {"Enum": EASING["Cubic"]},
        "EasingDirection": {"Enum": 2},  # InOut
        "CFrame": {"CFrame": {"position": [round(v, 4) for v in move], "orientation": rot(pitch, yaw, roll)}},
    }


def keyframe(time, poses, joints):
    """Builds one Keyframe. Every joint the animation uses is keyed in every keyframe (missing
    ones go back to rest), and parents that are only there for the hierarchy get Weight 0."""
    nodes = {}

    def node(part):
        if part in nodes:
            return nodes[part]
        n = {"name": part, "className": "Pose", "properties": pose_props((0, 0, 0), 0), "children": []}
        nodes[part] = n
        if part != "HumanoidRootPart":
            node(PARENT[part])["children"].append(n)
        return n

    node("HumanoidRootPart")
    for short in joints:
        part = J[short]
        n = node(part)
        n["properties"] = pose_props(poses.get(short, (0, 0, 0)), 1)

    def strip(n):
        if not n["children"]:
            del n["children"]
        else:
            for c in n["children"]:
                strip(c)

    root = nodes["HumanoidRootPart"]
    strip(root)
    return {"name": "Keyframe", "className": "Keyframe", "properties": {"Time": round(time, 4)}, "children": [root]}


def sequence(name, priority, loop, frames):
    joints = []
    for _, poses in frames:
        for short in poses:
            if short not in joints:
                joints.append(short)
    data = {
        "className": "KeyframeSequence",
        "properties": {"Loop": loop, "Priority": {"Enum": PRIORITY[priority]}},
        "children": [keyframe(t, poses, joints) for t, poses in frames],
    }
    with open(os.path.join(OUT, f"{name}.model.json"), "w") as f:
        json.dump(data, f, indent=1)
        f.write("\n")


def mirror(poses):
    """Swaps left and right and flips yaw and roll."""
    out = {}
    for short, spec in poses.items():
        other = short
        if short.startswith("l") and "r" + short[1:] in J:
            other = "r" + short[1:]
        elif short.startswith("r") and short != "root" and "l" + short[1:] in J:
            other = "l" + short[1:]
        if isinstance(spec, dict):
            p, y, r = spec.get("r", (0, 0, 0))
            tx, ty, tz = spec.get("t", (0, 0, 0))
            out[other] = {"r": (p, -y, -r), "t": (-tx, ty, tz)}
        else:
            p, y, r = (list(spec) + [0, 0, 0])[:3]
            out[other] = (p, -y, -r)
    return out


def merge(*parts):
    out = {}
    for p in parts:
        out.update(p)
    return out


# ---------------------------------------------------------------------------------------
# Locomotion (Movement priority: plays over the default walk and run, under weapon holds)

def locomotion():
    stride_a = {
        "root": {"r": (-6, 0, 0), "t": (0, -0.15, 0)},
        "waist": (-12, 6, 0),
        "lhip": (50,), "lknee": (-25,), "lank": (10,),
        "rhip": (-35,), "rknee": (-75,), "rank": (-15,),
        "lsh": (-45,), "lel": (70,),
        "rsh": (50,), "rel": (80,),
    }
    stride_b = mirror(stride_a)
    stride_b["root"] = {"r": (-6, 0, 0), "t": (0, 0.1, 0)}
    stride_b["waist"] = (-12, -6, 0)
    sequence("Sprint", "Movement", True, [(0, stride_a), (0.3, stride_b), (0.6, stride_a)])

    crouch = {
        "root": {"r": (-12, 0, 0), "t": (0, -1.3, 0)},
        "waist": (-8,),
        "lhip": (80, -8, 0), "lknee": (-115,), "lank": (35,),
        "rhip": (65, 8, 0), "rknee": (-100,), "rank": (35,),
    }
    breathe = merge(crouch, {"waist": (-11,)})
    sequence("CrouchIdle", "Movement", True, [(0, crouch), (0.7, breathe), (1.4, crouch)])

    walk_a = merge(crouch, {"lhip": (95, -8, 0), "lknee": (-100,), "rhip": (45, 8, 0), "rknee": (-120,)})
    walk_b = merge(crouch, {"lhip": (45, -8, 0), "lknee": (-120,), "rhip": (95, 8, 0), "rknee": (-100,)})
    sequence("CrouchWalk", "Movement", True, [(0, walk_a), (0.4, walk_b), (0.8, walk_a)])

    slide = {
        "root": {"r": (50, 0, 8), "t": (0, -1.9, 0)},
        "waist": (-20, -10, 0),
        "neck": (-25,),
        "lhip": (45, -10, 0), "lknee": (-5,), "lank": (-20,),
        "rhip": (15, 10, 0), "rknee": (-110,), "rank": (20,),
        "lsh": (-20, 0, -45), "lel": (15,),
    }
    slide_b = merge(slide, {"root": {"r": (52, 0, 8), "t": (0, -1.95, 0)}})
    sequence("Slide", "Movement", True, [(0, slide), (0.2, slide_b), (0.4, slide)])

    prone = {
        "root": {"r": (-85, 0, 0), "t": (0, -2.3, 0.4)},
        "waist": (10,),
        "neck": (60,),
        "lsh": (150, -20, 0), "lel": (60,),
        "rsh": (150, 20, 0), "rel": (60,),
        "lhip": (-5, 0, -8), "rhip": (-5, 0, 8),
        "lank": (-40,), "rank": (-40,),
    }
    prone_b = merge(prone, {"waist": (12,)})
    sequence("Prone", "Movement", True, [(0, prone), (0.8, prone_b), (1.6, prone)])

    fly_a = {
        "root": {"r": (-25, 0, 0)},
        "waist": (-10,),
        "neck": (15,),
        "lsh": (20, 0, -45), "lel": (30,),
        "rsh": (20, 0, 45), "rel": (30,),
        "lhip": (-15,), "lknee": (-30,),
        "rhip": (25,), "rknee": (-60,),
    }
    fly_b = merge(fly_a, {"lhip": (10,), "lknee": (-55,), "rhip": (-10,), "rknee": (-35,),
                          "lsh": (25, 0, -50), "rsh": (25, 0, 50)})
    sequence("RigFly", "Movement", True, [(0, fly_a), (0.6, fly_b), (1.2, fly_a)])

    # Wall climbing: facing the wall, hands reaching up in turn, knees stepping up in turn.
    climb_a = {
        "root": {"r": (8, 0, 0), "t": (0, 0, 0.3)},
        "waist": (-10,),
        "neck": (-25,),
        "lsh": (165, -8, 0), "lel": (25,), "lwr": (-20,),
        "rsh": (110, 8, 0), "rel": (70,), "rwr": (-30,),
        "lhip": (25,), "lknee": (-40,), "lank": (15,),
        "rhip": (80,), "rknee": (-110,), "rank": (25,),
    }
    climb_b = mirror(climb_a)
    climb_b["root"] = {"r": (8, 0, 0), "t": (0, 0.15, 0.3)}
    sequence("WallClimb", "Movement", True, [(0, climb_a), (0.4, climb_b), (0.8, climb_a)])


# ---------------------------------------------------------------------------------------
# One-shot moves (Action2: full body, over weapon holds)

def moves():
    dive = [
        (0, {"root": {"r": (-20, 0, 0), "t": (0, -0.6, 0)}, "lhip": (60,), "lknee": (-80,),
             "rhip": (60,), "rknee": (-80,), "lsh": (60,), "rsh": (60,), "waist": (-10,)}),
        (0.18, {"root": {"r": (-80, 0, 0)}, "waist": (-5,), "neck": (55,),
                "lsh": (165, -10, 0), "lel": (10,), "rsh": (165, 10, 0), "rel": (10,),
                "lhip": (-10,), "lknee": (-10,), "rhip": (-5,), "rknee": (-25,)}),
        (0.6, {"root": {"r": (-85, 0, 0), "t": (0, -1.2, 0)}, "waist": (-5,), "neck": (60,),
               "lsh": (160, -15, 0), "lel": (25,), "rsh": (160, 15, 0), "rel": (25,),
               "lhip": (-5,), "lknee": (-15,), "rhip": (-5,), "rknee": (-20,)}),
    ]
    sequence("Dive", "Action2", False, dive)

    mantle = [
        (0, {"lsh": (160, -10, 0), "rsh": (160, 10, 0), "lel": (20,), "rel": (20,),
             "waist": (-15,), "lhip": (30,), "rhip": (10,), "lknee": (-40,), "rknee": (-20,)}),
        (0.14, {"lsh": (60, -10, 0), "rsh": (60, 10, 0), "lel": (100,), "rel": (100,),
                "waist": (-30,), "lhip": (90,), "lknee": (-130,), "rhip": (70,), "rknee": (-120,)}),
        (0.32, {"lsh": (20,), "rsh": (20,), "lel": (20,), "rel": (20,), "waist": (-10,),
                "lhip": (40,), "lknee": (-60,), "rhip": (10,), "rknee": (-20,)}),
    ]
    sequence("Mantle", "Action2", False, mantle)

    dash = [
        (0, {"waist": (-30,), "lhip": (60,), "lknee": (-90,), "rhip": (50,), "rknee": (-90,),
             "lsh": (-50, 0, -20), "rsh": (-50, 0, 20), "neck": (15,)}),
        (0.35, {"waist": (-10,), "lhip": (10,), "lknee": (-20,), "rhip": (0,), "rknee": (-30,),
                "lsh": (-15, 0, -30), "rsh": (-15, 0, 30)}),
    ]
    sequence("AirDash", "Action2", False, dash)


# ---------------------------------------------------------------------------------------
# Weapons (holds are upper body only, Action priority; slashes and reloads are Action3)
# Weapons are welded to the hand pointing along the hand's forward when the arm hangs down,
# so each hold counter-rotates the wrist to keep the weapon level.

def weapons():
    hold_pistol = {
        "waist": (0, -6, 0),
        "rsh": (85, 10, 0), "rel": (5,), "rwr": (-90,),
        "lsh": (25, 0, -10), "lel": (40,),
    }
    breathe = merge(hold_pistol, {"rsh": (83, 10, 0)})
    sequence("HoldPistol", "Action", True, [(0, hold_pistol), (1, breathe), (2, hold_pistol)])

    hold_rifle = {
        "waist": (0, -12, 0),
        "rsh": (55, 25, 0), "rel": (45,), "rwr": (-100,),
        "lsh": (80, -40, 0), "lel": (25,), "lwr": (-20,),
    }
    breathe = merge(hold_rifle, {"rsh": (53, 25, 0), "lsh": (78, -40, 0)})
    sequence("HoldRifle", "Action", True, [(0, hold_rifle), (1, breathe), (2, hold_rifle)])

    hold_pike = {
        "waist": (0, -10, 0),
        "rsh": (75, 20, 0), "rel": (25,), "rwr": (-100,),
        "lsh": (95, -45, 0), "lel": (20,),
    }
    sequence("HoldPike", "Action", True, [(0, hold_pike), (1, merge(hold_pike, {"rsh": (73, 20, 0)})), (2, hold_pike)])

    guard = {
        "waist": (-5,),
        "rsh": (35, 15, 10), "rel": (55,), "rwr": (-50,),
        "lsh": (35, -15, -10), "lel": (55,), "lwr": (-50,),
    }
    sequence("HoldSabres", "Action", True, [(0, guard), (1, merge(guard, {"rsh": (32, 15, 10), "lsh": (32, -15, -10)})), (2, guard)])

    slash_a = [
        (0, merge(guard, {"rsh": (80, -70, 30), "rel": (30,), "waist": (0, -30, 0)})),
        (0.1, merge(guard, {"rsh": (85, 40, 10), "rel": (10,), "rwr": (-80,), "waist": (0, 25, 0)})),
        (0.22, merge(guard, {"rsh": (70, 60, 0), "rel": (25,), "waist": (0, 30, 0)})),
        (0.42, guard),
    ]
    sequence("SabreSlashA", "Action3", False, slash_a)
    sequence("SabreSlashB", "Action3", False, [(t, mirror(p)) for t, p in slash_a])

    reload = [
        (0, hold_rifle),
        (0.25, merge(hold_rifle, {"rwr": (-100, 0, 35), "lsh": (55, -30, 0), "lel": (90,)})),
        (0.55, merge(hold_rifle, {"rwr": (-100, 0, 35), "lsh": (15, -10, 0), "lel": (60,)})),
        (0.8, merge(hold_rifle, {"rwr": (-100, 0, 25), "lsh": (60, -30, 0), "lel": (85,)})),
        (1.0, hold_rifle),
    ]
    sequence("Reload", "Action3", False, reload)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".model.json"):
            os.remove(os.path.join(OUT, f))
    locomotion()
    moves()
    weapons()
    print("Wrote", len(os.listdir(OUT)), "animations to", os.path.normpath(OUT))
