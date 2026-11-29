import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.sphere("rock", 0.75, (0, 0, 0.675), "dark_grey", segments=8, rings=5, scale=(1, 1, 0.9)),
    pi.cone("ore_a", 0.17, 0.6, (0.2, 0, 1.25), "orange", vertices=4, rot=(0, 15, 0)),
    pi.cone("ore_b", 0.2, 0.5, (-0.25, 0.2, 1.25), "tan", vertices=4, rot=(0, -20, 0)),
    pi.cone("ore_c", 0.16, 0.45, (0, -0.3, 1.22), "orange", vertices=4),
    pi.cone("ore_d", 0.14, 0.4, (0.5, -0.15, 1.05), "tan", vertices=4, rot=(0, 40, 0)),
]
prop = pi.join(parts, "iron_vein")
triangles = pi.count_triangles([prop])
print("Triangles: %d" % triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse")
pi.export_glb("assets/models/props/iron_vein.glb")
pi.render_views("props", "iron_vein")
