import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy
import math

pi.reset_scene()
blades = [
    (0.9, -0.2, 0.0, 0, 8), (1.0, 0.1, 0.1, -6, -4),
    (0.8, 0.25, -0.1, 5, -10), (0.95, -0.1, -0.2, 8, 5),
    (0.85, 0.0, 0.2, -8, 0), (0.9, -0.3, 0.15, 0, 12),
    (1.0, 0.0, 0.0, 0, 0),
]
parts = []
for i, (depth, x, y, rx, ry) in enumerate(blades, 1):
    ax, ay = math.radians(rx), math.radians(ry)
    direction = (math.sin(ay) * math.cos(ax), -math.sin(ax), math.cos(ay) * math.cos(ax))
    center = (x + direction[0] * depth / 2, y + direction[1] * depth / 2, direction[2] * depth / 2)
    blade = pi.cone("blade_%d" % i, 0.1, depth, center, "green" if i % 2 else "lime", vertices=5, rot=(rx, ry, 0))
    for vertex in blade.data.vertices:
        vertex.co.z = max(vertex.co.z, -blade.location.z)
    parts.append(blade)
prop = pi.join(parts, "tall_grass")
triangles = pi.count_triangles([prop])
print("Triangles:", triangles)
if triangles > 500:
    pi.fail("tall_grass : budget de triangles depasse")
pi.export_glb("assets/models/props/tall_grass.glb")
pi.render_views("props", "tall_grass")
