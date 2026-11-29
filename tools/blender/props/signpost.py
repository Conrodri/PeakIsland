import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.cylinder("post", 0.07, 2.0, (0, 0, 1.0), "dark_brown", vertices=8),
    pi.cone("post_cap", 0.1, 0.12, (0, 0, 2.06), "dark_brown", vertices=8),
    pi.box("board_a", (1.0, 0.07, 0.32), (0.1, -0.08, 1.7), "tan"),
    pi.box("tip_a", (0.22, 0.07, 0.22), (0.66, -0.08, 1.7), "tan", rot=(0, 45, 0)),
    pi.box("board_b", (0.8, 0.07, 0.28), (-0.05, -0.08, 1.2), "wood"),
    pi.box("tip_b", (0.2, 0.07, 0.2), (-0.5, -0.08, 1.2), "wood", rot=(0, 45, 0)),
    pi.sphere("stones", 0.15, (0, 0, 0.09), "grey", segments=8, rings=6, scale=(1.3, 1, 0.6)),
]
prop = pi.join(parts, "signpost")
triangles = pi.count_triangles([prop])
print("signpost triangles:", triangles)
if triangles > 500:
    pi.fail("signpost depasse 500 triangles")
pi.export_glb("assets/models/props/signpost.glb")
pi.render_views("props", "signpost")
