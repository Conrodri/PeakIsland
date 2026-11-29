import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

pi.reset_scene()

parts = [
    (pi.sphere("noyau", 0.15, (0, 0, 1.0), "cyan", segments=10, rings=8, scale=(1, 1, 1)), "corps"),
    (pi.sphere("oeil", 0.08, (0, -0.12, 1.02), "white", scale=(1, 1, 1)), "corps"),
    (pi.cone("queue", 0.11, 0.30, (0, 0, 0.80), "glow", vertices=8, rot=(180, 0, 0), radius_top=0), "queue"),
    (pi.sphere("etincelle_g", 0.04, (0.2, 0.05, 1.05), "glow", scale=(1, 1, 1)), "corps"),
    (pi.sphere("etincelle_d", 0.04, (-0.2, 0.05, 1.05), "glow", scale=(1, 1, 1)), "corps"),
    # Formes internes invisibles, egalement liees rigidement au corps.
    (pi.box("interieur_boite", (0.01, 0.01, 0.01), (0, 0, 1), "cyan"), "corps"),
    (pi.cylinder("interieur_cylindre", 0.005, 0.01, (0, 0, 1), "cyan", vertices=8), "corps"),
]
pi.empty("centre_wisp", (0, 0, 1))
for part, bone in parts:
    pi.assign_part(part, bone)
mesh = pi.join([part for part, _ in parts], "wisp")
arm = pi.make_armature("wisp_arm", [
    ("racine", (0, 0, 1.0), (0, 0, 1.3), None),
    ("corps", (0, 0, 1.0), (0, 0, 1.3), "racine"),
    ("queue", (0, 0, 0.95), (0, 0, 1.25), "corps"),
])
pi.bind(mesh, arm)

pi.make_animation(arm, "idle", {
    0:  {"racine": {}, "corps": {}, "queue": {}},
    6:  {"racine": {"loc": (0, 0.05, 0)}, "corps": {"scale": (1.12, 1.12, 1.12)}, "queue": {"rot": (0, 0, 12)}},
    12: {"racine": {}, "corps": {}, "queue": {}},
    18: {"racine": {"loc": (0, -0.05, 0)}, "corps": {"scale": (1.12, 1.12, 1.12)}, "queue": {"rot": (0, 0, -12)}},
    24: {"racine": {}, "corps": {}, "queue": {}},
})
pi.make_animation(arm, "run", {
    0:  {"racine": {"rot": (35, 0, 0)}, "corps": {"scale": (1, 1, 1.15)}, "queue": {"rot": (55, 0, 0)}},
    6:  {"racine": {"rot": (35, 0, 0), "loc": (0, 0.04, 0)}, "corps": {}, "queue": {"rot": (70, 0, 0)}},
    12: {"racine": {"rot": (35, 0, 0)}, "corps": {"scale": (1, 1, 1.15)}, "queue": {"rot": (55, 0, 0)}},
})
pi.make_animation(arm, "attack", {
    0:  {"racine": {}, "corps": {}, "queue": {}},
    6:  {"racine": {"rot": (-12, 0, 0), "loc": (0, 0, -0.1)}, "corps": {"scale": (0.8, 0.8, 0.8)}, "queue": {}},
    10: {"racine": {"rot": (10, 0, 0), "loc": (0, 0, 0.18)}, "corps": {"scale": (1.6, 1.6, 1.6)}, "queue": {"rot": (60, 0, 0)}},
    14: {"racine": {"loc": (0, 0, 0.08)}, "corps": {"scale": (1.2, 1.2, 1.2)}, "queue": {}},
    20: {"racine": {}, "corps": {}, "queue": {}},
})
pi.make_animation(arm, "hit", {
    0: {"racine": {}, "corps": {}, "queue": {}},
    3: {"racine": {"loc": (0, 0, -0.08)}, "corps": {"scale": (1.2, 0.7, 1.2)}, "queue": {}},
    8: {"racine": {}, "corps": {}, "queue": {}},
})
pi.make_animation(arm, "death", {
    0:  {"racine": {}, "corps": {}, "queue": {}},
    8:  {"racine": {}, "corps": {"scale": (1.3, 1.3, 1.3)}, "queue": {}},
    20: {"racine": {"loc": (0, -0.3, 0)}, "corps": {"scale": (0.05, 0.05, 0.05)}, "queue": {"scale": (0.05, 0.05, 0.05)}},
})

triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")
pi.export_glb("assets/models/monsters/wisp.glb", animated=True)
pi.render_views("monsters", "wisp")
pi.render_animation_frames("monsters", "wisp", "idle", [0, 6, 12])
pi.render_animation_frames("monsters", "wisp", "run", [0, 6, 12])
pi.render_animation_frames("monsters", "wisp", "attack", [0, 10, 20])
pi.render_animation_frames("monsters", "wisp", "hit", [0, 3, 8])
pi.render_animation_frames("monsters", "wisp", "death", [0, 8, 20])
