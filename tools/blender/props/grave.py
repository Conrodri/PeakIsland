import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("mound", (0.7, 1.6, 0.18), (0, 0.2, 0.09), "brown"),
    pi.box("headstone", (0.6, 0.12, 0.9), (0, -0.6, 0.45), "white"),
    pi.cylinder("headstone_top", 0.3, 0.11, (0, -0.6, 0.9), "white", vertices=12, rot=(90, 0, 0)),
    pi.box("cross_bar", (0.3, 0.03, 0.05), (0, -0.67, 0.95), "dark_grey"),
    pi.box("cross_bar_v", (0.05, 0.03, 0.3), (0, -0.67, 0.9), "dark_grey"),
    pi.box("moss", (0.5, 0.5, 0.03), (0, 0.3, 0.2), "dark_green"),
]
prop = pi.join(parts, "grave")
triangles = pi.count_triangles([prop])
print("Triangles: %d" % triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse")
pi.export_glb("assets/models/props/grave.glb")
pi.render_views("props", "grave")
