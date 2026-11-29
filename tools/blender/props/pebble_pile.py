import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.sphere("pebble_1", 0.12, (0, 0, 0.096), "stone", segments=6, rings=4, scale=(1, 1, 0.8)),
    pi.sphere("pebble_2", 0.10, (-0.2, -0.1, 0.08), "grey", segments=6, rings=4, scale=(1, 1, 0.8)),
    pi.sphere("pebble_3", 0.09, (0.18, -0.12, 0.072), "white", segments=6, rings=4, scale=(1, 1, 0.8)),
    pi.sphere("pebble_4", 0.08, (-0.05, 0.2, 0.064), "grey", segments=6, rings=4, scale=(1, 1, 0.8)),
    pi.sphere("pebble_5", 0.07, (0.12, 0.17, 0.056), "stone", segments=6, rings=4, scale=(1, 1, 0.8)),
]
prop = pi.join(parts, "pebble_pile")
triangles = pi.count_triangles([prop])
print("Triangles: %d" % triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse")
pi.export_glb("assets/models/props/pebble_pile.glb")
pi.render_views("props", "pebble_pile")
