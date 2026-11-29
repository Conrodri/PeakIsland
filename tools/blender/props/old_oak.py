import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.cone("trunk", 0.6, 3.5, (0, 0, 1.75), "dark_brown", vertices=8, radius_top=0.45),
    pi.cone("root_1", 0.25, 0.7, (0.55, 0, 0.3), "dark_brown", vertices=6, rot=(0, 60, 0)),
    pi.cone("root_2", 0.25, 0.7, (-0.3, -0.5, 0.3), "dark_brown", vertices=6, rot=(30, -30, 0)),
    pi.cone("root_3", 0.25, 0.7, (-0.3, 0.5, 0.3), "dark_brown", vertices=6, rot=(-30, -30, 0)),
    pi.sphere("crown_main", 2.6, (0, 0, 6.6), "dark_green", segments=8, rings=6, scale=(1, 1, 1.1)),
    pi.sphere("crown_side_a", 1.8, (1.7, -0.6, 5.6), "green", segments=8, rings=6),
    pi.sphere("crown_side_b", 1.6, (-1.7, 0.5, 5.7), "dark_green", segments=8, rings=6),
    pi.cylinder("branch", 0.14, 1.6, (1.0, 0, 3.9), "dark_brown", vertices=6, rot=(0, 55, 0)),
]
for root in parts[1:4]:
    for vertex in root.data.vertices:
        vertex.co.z = max(vertex.co.z, -root.location.z)
prop = pi.join(parts, "old_oak")
triangles = pi.count_triangles([prop])
print("Triangles:", triangles)
if triangles > 500:
    pi.fail("old_oak : budget de triangles depasse")
pi.export_glb("assets/models/props/old_oak.glb")
pi.render_views("props", "old_oak")
