import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

pi.reset_scene()

parts = [
    (pi.cone("tronc", 0.45, 1.6, (0, 0, 0.9), "brown", vertices=10, radius_top=0.35), "tronc"),
    (pi.box("racine_g", (0.35, 0.8, 0.2), (0.45, -0.1, 0.1), "dark_brown"), "pied_g"),
    (pi.box("racine_d", (0.35, 0.8, 0.2), (-0.45, -0.1, 0.1), "dark_brown"), "pied_d"),
    (pi.sphere("cime_a", 1.0, (0, 0, 2.0), "dark_green", segments=10, rings=8, scale=(1, 1, 0.8)), "cime"),
    (pi.sphere("cime_b", 0.7, (0.6, 0.2, 2.3), "green", segments=8, rings=6), "cime"),
    (pi.sphere("cime_c", 0.7, (-0.6, -0.1, 2.2), "lime", segments=8, rings=6), "cime"),
    (pi.box("oeil_g", (0.15, 0.1, 0.15), (0.18, -0.38, 1.375), "yellow"), "tronc"),
    (pi.box("oeil_d", (0.15, 0.1, 0.15), (-0.18, -0.38, 1.375), "yellow"), "tronc"),
    (pi.box("bouche", (0.3, 0.1, 0.08), (0, -0.4, 1.09), "black"), "tronc"),
    (pi.box("branche_g", (0.2, 0.2, 1.0), (0.75, 0, 1.0), "wood", rot=(0, -20, 0)), "branche_g"),
    (pi.box("branche_d", (0.2, 0.2, 1.0), (-0.75, 0, 1.0), "wood", rot=(0, 20, 0)), "branche_d"),
    (pi.cylinder("noeud_ecorce", 0.065, 0.025, (0, -0.405, 0.72), "dark_brown", vertices=6, rot=(90, 0, 0)), "tronc"),
]
pi.empty("zone_eye", (0, -0.43, 1.375))
for part, bone in parts:
    pi.assign_part(part, bone)
mesh = pi.join([part for part, _ in parts], "tree_monster")

pivots = [
    ("racine", (0, 0, 0), None),
    ("tronc", (0, 0, 0.3), "racine"),
    ("cime", (0, 0, 1.6), "tronc"),
    ("branche_g", (0.55, 0, 1.45), "tronc"),
    ("branche_d", (-0.55, 0, 1.45), "tronc"),
    ("pied_g", (0.45, 0, 0.2), "racine"),
    ("pied_d", (-0.45, 0, 0.2), "racine"),
]
arm = pi.make_armature("tree_monster_arm", [
    (name, head, (head[0], head[1], head[2] + 0.3), parent)
    for name, head, parent in pivots
])
pi.bind(mesh, arm)

# Chaque image cle contient explicitement tous les os, meme au repos.
def pose(**changes):
    result = {name: {} for name, _, _ in pivots}
    result.update(changes)
    return result

pi.make_animation(arm, "idle", {
    0: pose(branche_g={"rot": (4, 0, 0)}),
    6: pose(branche_g={"rot": (4, 0, 8)}, branche_d={"rot": (0, 0, -8)}, cime={"rot": (0, 0, 3)}),
    12: pose(branche_g={"rot": (4, 0, 0)}, tronc={"scale": (1.01, 1.02, 1.01)}),
    18: pose(branche_g={"rot": (4, 0, -8)}, branche_d={"rot": (0, 0, 8)}, cime={"rot": (0, 0, -3)}),
    24: pose(branche_g={"rot": (4, 0, 0)}),
})
run_start = pose(pied_g={"rot": (-25, 0, 0), "loc": (0, 0.05, 0)},
                 pied_d={"rot": (20, 0, 0)}, tronc={"rot": (0, 0, 6)},
                 cime={"rot": (0, 0, -3)}, branche_g={"rot": (-30, 0, 0)},
                 branche_d={"rot": (30, 0, 0)})
run_mid = pose(racine={"loc": (0, 0.06, 0)})
pi.make_animation(arm, "run", {
    0: run_start, 4: run_mid,
    8: pose(pied_g={"rot": (20, 0, 0)}, pied_d={"rot": (-25, 0, 0), "loc": (0, 0.05, 0)},
            tronc={"rot": (0, 0, -6)}, cime={"rot": (0, 0, 3)},
            branche_g={"rot": (30, 0, 0)}, branche_d={"rot": (-30, 0, 0)}),
    12: run_mid, 16: run_start,
})
pi.make_animation(arm, "attack", {
    0: pose(),
    6: pose(tronc={"rot": (0, 15, 0)}, branche_g={"rot": (35, 0, 70)},
            branche_d={"rot": (0, 0, 10)}, cime={"rot": (0, 0, 5)}),
    10: pose(tronc={"rot": (0, -20, 0)}, branche_g={"rot": (-25, 0, -70)},
             branche_d={"rot": (0, 0, -10)}, cime={"rot": (0, 0, -5)}),
    14: pose(tronc={"rot": (0, -12, 0)}, branche_g={"rot": (-20, 0, -65)},
             branche_d={"rot": (0, 0, -10)}, cime={"rot": (0, 0, -5)}),
    20: pose(),
})
pi.make_animation(arm, "hit", {
    0: pose(),
    3: pose(tronc={"rot": (-10, 0, 0)}, cime={"rot": (-8, 0, 4)},
            branche_g={"rot": (10, 0, 0)}, branche_d={"rot": (10, 0, 0)}),
    8: pose(),
})
pi.make_animation(arm, "death", {
    0: pose(), 5: pose(racine={"rot": (-5, 0, 0)}),
    24: pose(racine={"rot": (88, 0, 0), "loc": (0, 0.55, 0)},
             branche_g={"rot": (-20, 0, 0)}, branche_d={"rot": (-20, 0, 0)}),
})

triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")
pi.export_glb("assets/models/monsters/tree_monster.glb", animated=True)
pi.render_views("monsters", "tree_monster")
pi.render_animation_frames("monsters", "tree_monster", "idle", [0, 6, 12])
pi.render_animation_frames("monsters", "tree_monster", "run", [0, 4, 8])
pi.render_animation_frames("monsters", "tree_monster", "attack", [0, 6, 10, 14, 20])
pi.render_animation_frames("monsters", "tree_monster", "hit", [0, 3, 8])
pi.render_animation_frames("monsters", "tree_monster", "death", [0, 12, 24])
