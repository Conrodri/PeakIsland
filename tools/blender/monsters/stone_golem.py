import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

pi.reset_scene()

parts = [
    (pi.box("jambe_g", (0.7, 0.8, 0.8), (0.5, 0, 0.4), "grey"), "jambe_g"),
    (pi.box("jambe_d", (0.7, 0.8, 0.8), (-0.5, 0, 0.4), "grey"), "jambe_d"),
    (pi.box("torse", (1.6, 1.0, 0.9), (0, 0, 1.25), "stone"), "corps"),
    (pi.box("bras_g", (0.5, 0.6, 1.1), (1.05, 0, 1.25), "grey"), "bras_g"),
    (pi.box("bras_d", (0.5, 0.6, 1.1), (-1.05, 0, 1.25), "grey"), "bras_d"),
    (pi.box("poing_g", (0.6, 0.7, 0.45), (1.05, 0, 0.55), "stone"), "bras_g"),
    (pi.box("poing_d", (0.6, 0.7, 0.45), (-1.05, 0, 0.55), "stone"), "bras_d"),
    (pi.box("tete", (0.7, 0.7, 0.5), (0, 0, 1.95), "stone"), "tete"),
    (pi.box("oeil_g", (0.12, 0.05, 0.1), (0.15, -0.36, 2.0), "orange"), "tete"),
    (pi.box("oeil_d", (0.12, 0.05, 0.1), (-0.15, -0.36, 2.0), "orange"), "tete"),
    (pi.box("crete", (0.3, 0.3, 0.3), (0, 0, 2.35), "grey"), "tete"),
]
for part, bone in parts:
    pi.assign_part(part, bone)
mesh = pi.join([part for part, _ in parts], "stone_golem")

def bone(name, x, y, z, parent):
    return (name, (x, y, z), (x, y, z + 0.3), parent)

arm = pi.make_armature("stone_golem_arm", [
    bone("racine", 0, 0, 0.8, None),
    bone("corps", 0, 0, 0.8, "racine"),
    bone("tete", 0, 0, 1.7, "corps"),
    bone("bras_g", 1.05, 0, 1.75, "corps"),
    bone("bras_d", -1.05, 0, 1.75, "corps"),
    bone("jambe_g", 0.5, 0, 0.8, "racine"),
    bone("jambe_d", -0.5, 0, 0.8, "racine"),
])
pi.bind(mesh, arm)

BONES = ("racine", "corps", "tete", "bras_g", "bras_d", "jambe_g", "jambe_d")

def pose(**changes):
    return {name: changes.get(name, {}) for name in BONES}

def rot(x=0, y=0, z=0):
    return {"rot": (x, y, z)}

def loc(x=0, y=0, z=0):
    return {"loc": (x, y, z)}

pi.make_animation(arm, "idle", {
    0: pose(),
    6: pose(racine=loc(y=0.02), corps=rot(z=3), tete=rot(y=5), bras_g=rot(x=-4), bras_d=rot(x=4)),
    12: pose(),
    18: pose(racine=loc(y=0.02), corps=rot(z=-3), tete=rot(y=-5), bras_g=rot(x=4), bras_d=rot(x=-4)),
    24: pose(),
})

run_left = pose(racine=loc(y=-0.06), corps=rot(x=8, z=3), tete=rot(x=-6),
                bras_g=rot(x=-30), bras_d=rot(x=30), jambe_g=rot(x=35), jambe_d=rot(x=-35))
run_mid = pose(racine=loc(y=0.06), corps=rot(x=8), tete=rot(x=-6))
run_right = pose(racine=loc(y=-0.06), corps=rot(x=8, z=-3), tete=rot(x=-6),
                 bras_g=rot(x=30), bras_d=rot(x=-30), jambe_g=rot(x=-35), jambe_d=rot(x=35))
pi.make_animation(arm, "run", {0: run_left, 4: run_mid, 8: run_right, 12: run_mid, 16: run_left})

impact = pose(racine=loc(y=-0.12), corps=rot(x=18), tete=rot(x=10),
              bras_g=rot(x=-20), bras_d=rot(x=-20), jambe_g=rot(x=-10), jambe_d=rot(x=-10))
pi.make_animation(arm, "attack", {
    0: pose(),
    6: pose(corps=rot(x=-10), tete=rot(x=-8), bras_g=rot(x=-160), bras_d=rot(x=-160),
            jambe_g=rot(x=8), jambe_d=rot(x=8)),
    10: impact,
    14: impact,
    20: pose(),
})
pi.make_animation(arm, "hit", {
    0: pose(),
    3: pose(corps=rot(x=-12), tete=rot(x=-10), bras_g=rot(x=10), bras_d=rot(x=10)),
    8: pose(),
})

triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")

pi.export_glb("assets/models/monsters/stone_golem.glb", animated=True)
pi.render_views("monsters", "stone_golem")
pi.render_animation_frames("monsters", "stone_golem", "idle", [0, 6, 12])
pi.render_animation_frames("monsters", "stone_golem", "run", [0, 4, 8])
pi.render_animation_frames("monsters", "stone_golem", "attack", [0, 6, 10, 14, 20])
pi.render_animation_frames("monsters", "stone_golem", "hit", [0, 3, 8])
