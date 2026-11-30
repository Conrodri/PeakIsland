import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

pi.reset_scene()

parts = []
def part(obj, bone):
    pi.assign_part(obj, bone)
    parts.append(obj)

part(pi.box("socle_x", (0.8, 0.12, 0.1), (0, 0, 0.05), "dark_brown"), "socle")
part(pi.box("socle_y", (0.12, 0.8, 0.1), (0, 0, 0.05), "dark_brown"), "socle")
part(pi.box("poteau", (0.1, 0.1, 1.2), (0, 0, 0.6), "wood"), "poteau")
part(pi.cylinder("torse", 0.225, 0.6, (0, 0, 1.0), "yellow", vertices=12), "corps")
for name, z in (("lien_bas", 0.8), ("lien_haut", 1.2)):
    part(pi.cylinder(name, 0.235, 0.05, (0, 0, z), "tan", vertices=12), "corps")
part(pi.box("bras", (1.1, 0.08, 0.08), (0, 0, 1.2), "wood"), "corps")
for name, x in (("paille_g", 0.58), ("paille_d", -0.58)):
    part(pi.cylinder(name, 0.07, 0.12, (x, 0, 1.2), "yellow", vertices=8, rot=(0, 90, 0)), "corps")
part(pi.sphere("tete", 0.15, (0, 0, 1.65), "tan", segments=10, rings=8), "tete")
part(pi.box("cou", (0.08, 0.08, 0.26), (0, 0, 1.42), "wood"), "tete")
for name, radius, y, color in (("cible_rouge", 0.16, -0.228, "red"),
                               ("cible_blanche", 0.10, -0.236, "white"),
                               ("cible_centre", 0.045, -0.244, "red")):
    part(pi.cylinder(name, radius, 0.02, (0, y, 1.0), color, vertices=16, rot=(90, 0, 0)), "corps")

mesh = pi.join(parts, "training_dummy")
arm = pi.make_armature("training_dummy_arm", [
    ("socle", (0, 0, 0), (0, 0, 0.3), None),
    ("poteau", (0, 0, 0), (0, 0, 0.3), "socle"),
    ("corps", (0, 0, 0.7), (0, 0, 1.4), "poteau"),
    ("tete", (0, 0, 1.5), (0, 0, 1.8), "corps"),
])
pi.bind(mesh, arm)

def pose(corps=0, tete=0):
    return {"socle": {}, "poteau": {}, "corps": {"rot": (corps, 0, 0)},
            "tete": {"rot": (tete, 0, 0)}}

pi.make_animation(arm, "idle", {
    0: pose(), 12: pose(2, 1), 24: pose(), 36: pose(-2, -1), 48: pose(),
})
pi.make_animation(arm, "run", {
    0: pose(), 6: pose(2), 12: pose(), 18: pose(-2), 24: pose(),
})
pi.make_animation(arm, "attack", {
    0: pose(), 5: pose(10), 10: pose(20, 5), 15: pose(8), 20: pose(),
})
pi.make_animation(arm, "hit", {
    0: pose(), 3: pose(-14, -8), 6: pose(4), 8: pose(),
})

triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")
pi.export_glb("assets/models/monsters/training_dummy.glb", animated=True)
pi.render_views("monsters", "training_dummy")
pi.render_animation_frames("monsters", "training_dummy", "idle", [0, 12, 24, 36, 48])
pi.render_animation_frames("monsters", "training_dummy", "run", [0, 6, 12, 18, 24])
pi.render_animation_frames("monsters", "training_dummy", "attack", [0, 5, 10, 15, 20])
pi.render_animation_frames("monsters", "training_dummy", "hit", [0, 3, 8])
