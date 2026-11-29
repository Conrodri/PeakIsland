import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = []
for i, (x, y) in enumerate(((0.2, 0.1), (0, -0.15), (-0.22, 0.05), (0.05, 0.25), (-0.15, -0.25)), 1):
    parts.append(pi.cylinder("stem_%d" % i, 0.018, 0.8, (x, y, 0.4), "tan", vertices=5))
    parts.append(pi.sphere("ear_%d" % i, 0.045, (x, y, 0.84), "yellow", segments=6, rings=4, scale=(1, 1, 2.1)))
prop = pi.join(parts, "wheat")
triangles = pi.count_triangles([prop])
print("Triangles:", triangles)
if triangles > 500:
    pi.fail("wheat : budget de triangles depasse")
pi.export_glb("assets/models/props/wheat.glb")
pi.render_views("props", "wheat")
