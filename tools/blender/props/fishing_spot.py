import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.cylinder("water", 0.65, 0.08, (0, 0, 0.04), "blue", vertices=12),
    pi.cylinder("ripple", 0.42, 0.03, (0, 0, 0.095), "cyan", vertices=12),
    pi.sphere("buoy", 0.18, (0, 0, 0.24), "red", segments=8, rings=5),
    pi.cone("buoy_cap", 0.2, 0.1, (0, 0, 0.43), "white", vertices=8, radius_top=0.14),
    pi.cylinder("pole", 0.02, 0.3, (0, 0, 0.63), "black", vertices=6),
]
prop = pi.join(parts, "fishing_spot")
triangles = pi.count_triangles([prop])
print("Triangles: %d" % triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse")
pi.export_glb("assets/models/props/fishing_spot.glb")
pi.render_views("props", "fishing_spot")
