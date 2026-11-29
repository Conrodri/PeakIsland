# Fixture negative : mannequin SANS animation attack (check_glb -Animated doit echouer).
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "blender", "lib"))
import pi_common as pi

pi.reset_scene()

parts = [
    (pi.box("corps", (0.40, 0.25, 0.60), (0, 0, 0.80), "blue"), "corps"),
    (pi.sphere("tete", 0.18, (0, 0, 1.28), "skin", segments=8, rings=6), "tete"),
    (pi.box("bras_g", (0.12, 0.12, 0.50), (0.28, 0, 0.85), "skin"), "bras_g"),
    (pi.box("bras_d", (0.12, 0.12, 0.50), (-0.28, 0, 0.85), "skin"), "bras_d"),
    (pi.box("jambes", (0.30, 0.20, 0.50), (0, 0, 0.25), "dark_blue"), "racine"),
]
for part, bone in parts:
    pi.assign_part(part, bone)
mesh = pi.join([part for part, _ in parts], "proof_dummy")
arm = pi.make_armature("proof_dummy_arm", [
    ("racine", (0, 0, 0.0), (0, 0, 0.5), None),
    ("corps", (0, 0, 0.5), (0, 0, 1.1), "racine"),
    ("tete", (0, 0, 1.1), (0, 0, 1.5), "corps"),
    ("bras_g", (0.28, 0, 1.1), (0.28, 0, 0.6), "corps"),
    ("bras_d", (-0.28, 0, 1.1), (-0.28, 0, 0.6), "corps"),
])
pi.bind(mesh, arm)
triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")

pi.make_animation(arm, "idle", {
    0: {"corps": {}, "tete": {}},
    12: {"corps": {"loc": (0, 0.03, 0)}, "tete": {"rot": (4, 0, 0)}},
    24: {"corps": {}, "tete": {}},
})
pi.make_animation(arm, "run", {
    0: {"bras_g": {"rot": (40, 0, 0)}, "bras_d": {"rot": (-40, 0, 0)}, "corps": {"rot": (0, 0, 5)}},
    6: {"bras_g": {"rot": (-40, 0, 0)}, "bras_d": {"rot": (40, 0, 0)}, "corps": {"rot": (0, 0, -5)}},
    12: {"bras_g": {"rot": (40, 0, 0)}, "bras_d": {"rot": (-40, 0, 0)}, "corps": {"rot": (0, 0, 5)}},
})
pi.export_glb("assets/models/_proof/dummy_noattack.glb", animated=True)
