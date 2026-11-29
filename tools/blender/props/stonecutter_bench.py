import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("body", (1.4, 0.7, 0.8), (0, 0, 0.4), "grey"),
    pi.box("top", (1.5, 0.8, 0.1), (0, 0, 0.85), "stone"),
    pi.box("block", (0.6, 0.4, 0.3), (-0.3, 0, 1.05), "white"),
    pi.box("chisel", (0.06, 0.06, 0.35), (0.3, -0.1, 1.1), "dark_grey", rot=(0, 25, 0)),
    pi.cylinder("mallet_handle", 0.025, 0.3, (0.5, 0.15, 0.98), "wood", vertices=6, rot=(0, 90, 0)),
    pi.box("mallet_head", (0.12, 0.1, 0.1), (0.36, 0.15, 0.98), "brown"),
    pi.box("chips", (0.15, 0.12, 0.05), (0.45, -0.35, 0.025), "stone"),
]
prop = pi.join(parts, "stonecutter_bench")
triangles = pi.count_triangles([prop])
print("Triangles: ", triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse : %d" % triangles)
pi.export_glb("assets/models/props/stonecutter_bench.glb")
pi.render_views("props", "stonecutter_bench")
