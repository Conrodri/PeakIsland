import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.cone("trunk", 0.30, 2.0, (0, 0, 1.0), "brown", vertices=8, radius_top=0.22),
    pi.sphere("crown_a", 1.3, (0, 0, 3.0), "dark_green", segments=8, rings=6, scale=(1, 1, 1.2)),
    pi.sphere("crown_b", 0.9, (-0.7, -0.3, 2.7), "green", segments=8, rings=6),
]
prop = pi.join(parts, "tree")
triangles = pi.count_triangles([prop])
print("Triangles:", triangles)
if triangles > 500:
    pi.fail("tree : budget de triangles depasse")
pi.export_glb("assets/models/props/tree.glb")
pi.render_views("props", "tree")
