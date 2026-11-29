import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("body", (2.2, 0.9, 0.9), (0, 0, 0.45), "white"),
    pi.box("counter", (2.3, 1.0, 0.08), (0, 0, 0.94), "dark_grey"),
    pi.box("backsplash", (2.2, 0.15, 0.6), (0, 0.4, 1.3), "grey"),
    pi.cylinder("pot", 0.25, 0.25, (0.5, -0.05, 1.105), "grey", vertices=10),
    pi.cylinder("pot_lid", 0.26, 0.04, (0.5, -0.05, 1.245), "dark_grey", vertices=10),
    pi.box("cutting_board", (0.4, 0.4, 0.05), (-0.5, -0.05, 1.005), "tan"),
    pi.cylinder("burner_a", 0.12, 0.02, (-0.2, 0.05, 0.985), "black", vertices=8),
    pi.cylinder("burner_b", 0.12, 0.02, (-0.85, 0.05, 0.985), "black", vertices=8),
    pi.box("oven_door", (0.9, 0.04, 0.5), (0, -0.46, 0.45), "dark_grey"),
]
prop = pi.join(parts, "kitchen")
triangles = pi.count_triangles([prop])
print("Triangles: ", triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse : %d" % triangles)
pi.export_glb("assets/models/props/kitchen.glb")
pi.render_views("props", "kitchen")
