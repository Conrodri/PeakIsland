import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.sphere("rock_main", 0.8, (0, 0, 0.6), "stone", segments=7, rings=5, scale=(1, 1, 0.75)),
    pi.sphere("rock_side", 0.45, (-0.8, 0.3, 0.45), "grey", segments=7, rings=5),
    pi.sphere("rock_small", 0.3, (0.5, -0.7, 0.24), "stone", segments=7, rings=5, scale=(1, 1, 0.8)),
]
prop = pi.join(parts, "rock")
triangles = pi.count_triangles([prop])
print("Triangles: %d" % triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse")
pi.export_glb("assets/models/props/rock.glb")
pi.render_views("props", "rock")
