import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("body", (2.0, 0.8, 0.85), (0, 0, 0.425), "brown"),
    pi.box("top", (2.1, 0.95, 0.1), (0, 0, 0.9), "tan"),
    pi.sphere("flour_sack", 0.2, (0.65, 0.1, 1.1), "white", segments=8, rings=5, scale=(1, 1, 1.0)),
    pi.sphere("loaf_a", 0.16, (-0.5, -0.1, 1.05), "orange", segments=8, rings=5, scale=(1.4, 0.8, 0.6)),
    pi.sphere("loaf_b", 0.14, (-0.1, -0.15, 1.04), "orange", segments=8, rings=5, scale=(1.4, 0.8, 0.6)),
    pi.cylinder("rolling_pin", 0.035, 0.5, (0.25, -0.25, 0.98), "wood", vertices=6, rot=(0, 90, 0)),
]
prop = pi.join(parts, "baker_bench")
triangles = pi.count_triangles([prop])
print("Triangles: ", triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse : %d" % triangles)
pi.export_glb("assets/models/props/baker_bench.glb")
pi.render_views("props", "baker_bench")
