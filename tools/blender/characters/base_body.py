import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi

BONE_DEFINITIONS = [
    ("root", (0, 0, 0.80), (0, 0, 0.90), None),
    ("body", (0, 0, 0.80), (0, 0, 1.42), "root"),
    ("head", (0, 0, 1.42), (0, 0, 1.80), "body"),
    ("arm_l", (0.30, 0, 1.40), (0.30, 0, 0.88), "body"),
    ("arm_r", (-0.30, 0, 1.40), (-0.30, 0, 0.88), "body"),
    ("hand_r", (-0.30, 0, 0.88), (-0.30, 0, 0.74), "arm_r"),
    ("leg_l", (0.11, 0, 0.84), (0.11, 0, 0.10), "root"),
    ("leg_r", (-0.11, 0, 0.84), (-0.11, 0, 0.10), "root"),
]
BONES = [bone[0] for bone in BONE_DEFINITIONS]


def build_character(name, shirt="blue", pants="dark_blue", boots="dark_brown",
                    skin="skin", hair="dark_brown", extras=None):
    extras = list(extras or [])
    for _, bone in extras:
        if bone not in BONES:
            pi.fail("os inconnu pour extras : %s" % bone)
    parts = [
        (pi.box("leg_l", (0.16, 0.18, 0.72), (0.11, 0, 0.45), pants), "leg_l"),
        (pi.box("leg_r", (0.16, 0.18, 0.72), (-0.11, 0, 0.45), pants), "leg_r"),
        (pi.box("boot_l", (0.18, 0.30, 0.10), (0.11, -0.05, 0.05), boots), "leg_l"),
        (pi.box("boot_r", (0.18, 0.30, 0.10), (-0.11, -0.05, 0.05), boots), "leg_r"),
        (pi.box("torso", (0.46, 0.26, 0.62), (0, 0, 1.11), shirt), "body"),
        (pi.box("pelvis", (0.38, 0.24, 0.12), (0, 0, 0.86), pants), "body"),
        (pi.box("arm_l", (0.12, 0.12, 0.52), (0.30, 0, 1.14), shirt), "arm_l"),
        (pi.box("arm_r", (0.12, 0.12, 0.52), (-0.30, 0, 1.14), shirt), "arm_r"),
        (pi.box("hand_l", (0.11, 0.11, 0.12), (0.30, 0, 0.82), skin), "arm_l"),
        (pi.box("hand_r", (0.11, 0.11, 0.12), (-0.30, 0, 0.82), skin), "hand_r"),
        (pi.sphere("head", 0.14, (0, 0, 1.62), skin, segments=8, rings=6), "head"),
        (pi.box("hair", (0.28, 0.28, 0.07), (0, 0.01, 1.765), hair), "head"),
        (pi.box("face_nose", (0.04, 0.05, 0.04), (0, -0.15, 1.60), skin), "head"),
    ] + extras
    for part, bone in parts:
        pi.assign_part(part, bone)
    mesh = pi.join([part for part, _ in parts], name)
    if pi.count_triangles([mesh]) > 1500:
        pi.fail("budget de 1500 triangles depasse")
    arm = pi.make_armature(name + "_arm", BONE_DEFINITIONS)
    pi.bind(mesh, arm)
    return mesh, arm


def add_idle(arm):
    rest = {"body": {}, "head": {}, "arm_l": {}, "arm_r": {}}
    pi.make_animation(arm, "idle", {
        0: rest,
        12: {"body": {"loc": (0, 0.012, 0)}, "head": {"rot": (2, 0, 0)},
             "arm_l": {"rot": (0, 0, -3)}, "arm_r": {"rot": (0, 0, 3)}},
        24: rest,
    })
