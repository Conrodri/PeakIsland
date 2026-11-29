import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

pi.reset_scene()
parts = [
    (pi.box("jambe_g", (0.5, 0.5, 1.6), (0.35, 0, 0.8), "dark_grey"), "jambe_g"),
    (pi.box("jambe_d", (0.5, 0.5, 1.6), (-0.35, 0, 0.8), "dark_grey"), "jambe_d"),
    (pi.box("torse", (1.5, 0.9, 1.6), (0, 0, 2.4), "purple"), "corps"),
    (pi.box("bras_g", (0.4, 0.4, 1.6), (0.95, 0, 2.3), "grey"), "bras_g"),
    (pi.box("bras_d", (0.4, 0.4, 1.6), (-0.95, 0, 2.3), "grey"), "bras_d"),
    (pi.sphere("tete", 0.7, (0, 0, 3.2), "purple", segments=12, rings=8, scale=(1, 1, 1)), "tete"),
    (pi.sphere("globe", 0.42, (0, -0.5, 3.2), "white", segments=10, rings=8, scale=(1, 1, 1)), "tete"),
    (pi.sphere("iris", 0.2, (0, -0.87, 3.2), "red", segments=8, rings=6, scale=(1, 1, 1)), "tete"),
    (pi.sphere("pupille", 0.1, (0, -1.05, 3.2), "black", segments=8, rings=6, scale=(1, 1, 1)), "tete"),
    (pi.cylinder("corne", 0.12, 0.2, (0, 0, 3.9), "tan"), "tete"),
    (pi.cone("pointe_corne", 0.12, 0.02, (0, 0, 3.99), "tan", radius_top=0.0), "tete"),
]
pi.empty("zone_eye", (0, -0.9, 3.2))
for part, bone in parts:
    pi.assign_part(part, bone)
mesh = pi.join([part for part, _ in parts], "cyclops")

def bone(name, x, y, z, parent):
    return (name, (x, y, z), (x, y, z + 0.3), parent)

arm = pi.make_armature("cyclops_arm", [
    bone("racine", 0, 0, 1.6, None),
    bone("corps", 0, 0, 1.6, "racine"),
    bone("tete", 0, 0, 3.0, "racine"),
    bone("bras_g", 0.95, 0, 3.1, "corps"),
    bone("bras_d", -0.95, 0, 3.1, "corps"),
    bone("jambe_g", 0.35, 0, 1.6, "racine"),
    bone("jambe_d", -0.35, 0, 1.6, "racine"),
])
pi.bind(mesh, arm)

bones = ("racine", "corps", "tete", "bras_g", "bras_d", "jambe_g", "jambe_d")
def pose(**changes):
    return {name: changes.get(name, {}) for name in bones}

def rot(x, y=0, z=0):
    return {"rot": (x, y, z)}

animations = {
    "idle": {
        0: pose(),
        12: pose(corps={"scale": (1.02, 1.04, 1.02)}, bras_g=rot(3, 0, 2), bras_d=rot(3, 0, -2)),
        24: pose(),
    },
    "run": {
        0: pose(jambe_g=rot(40), jambe_d=rot(-40), bras_g=rot(-30), bras_d=rot(30), corps=rot(6, 0, 3)),
        4: pose(corps=rot(6)),
        8: pose(jambe_g=rot(-40), jambe_d=rot(40), bras_g=rot(30), bras_d=rot(-30), corps=rot(6, 0, -3)),
        12: pose(corps=rot(6)),
        16: pose(jambe_g=rot(40), jambe_d=rot(-40), bras_g=rot(-30), bras_d=rot(30), corps=rot(6, 0, 3)),
    },
    "attack": {
        0: pose(),
        6: pose(bras_d=rot(-150, 0, -10), corps=rot(-10), bras_g=rot(10), jambe_g=rot(8), jambe_d=rot(-8)),
        10: pose(bras_d=rot(-75), corps=rot(22), bras_g=rot(-20), jambe_g=rot(-12), jambe_d=rot(12)),
        14: pose(bras_d=rot(-75), corps=rot(22), bras_g=rot(-20), jambe_g=rot(-12), jambe_d=rot(12)),
        20: pose(),
    },
    "hit": {
        0: pose(),
        3: pose(corps=rot(-10), bras_g=rot(10), bras_d=rot(10)),
        8: pose(),
    },
}
for name, keys in animations.items():
    pi.make_animation(arm, name, keys)

triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")
pi.export_glb("assets/models/monsters/cyclops.glb", animated=True)

# Evaluer chaque piste seule, par rapport a la position du pivot au repos.
tracks = arm.animation_data.nla_tracks
for track in tracks:
    track.mute = True
pi.reset_pose(arm)
bpy.context.view_layer.update()
rest_head = (arm.matrix_world @ arm.pose.bones["tete"].head).copy()
for name, keys in animations.items():
    for track in tracks:
        track.mute = (track.name != name)
    for frame in keys:
        pi.reset_pose(arm)
        bpy.context.scene.frame_set(frame)
        bpy.context.view_layer.update()
        head = arm.matrix_world @ arm.pose.bones["tete"].head
        if (head - rest_head).length > 0.05:
            pi.fail("tete deplacee de plus de 0.05 m : %s image %d" % (name, frame))
for track in tracks:
    track.mute = False

pi.render_views("monsters", "cyclops")
pi.render_animation_frames("monsters", "cyclops", "idle", [0, 12, 24])
pi.render_animation_frames("monsters", "cyclops", "run", [0, 4, 8])
pi.render_animation_frames("monsters", "cyclops", "attack", [0, 6, 10, 14, 20])
pi.render_animation_frames("monsters", "cyclops", "hit", [0, 3, 8])
