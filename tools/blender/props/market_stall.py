import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("counter", (2.4, 0.7, 0.85), (0, -0.3, 0.425), "wood"),
    pi.box("counter_top", (2.6, 0.85, 0.07), (0, -0.3, 0.885), "tan"),
]
for name, x, y in (("post_fl", -1.3, -0.55), ("post_fr", 1.3, -0.55),
                   ("post_bl", -1.3, 0.55), ("post_br", 1.3, 0.55)):
    parts.append(pi.cylinder(name, 0.05, 2.5, (x, y, 1.25), "dark_brown", vertices=6))
parts.extend([
    pi.box("roof_front", (3.2, 1.3, 0.06), (0, -0.35, 2.7), "red", rot=(20, 0, 0)),
    pi.box("roof_back", (3.2, 1.3, 0.06), (0, 0.35, 2.7), "white", rot=(-20, 0, 0)),
])
for i, x in enumerate((-1.0, 0.0, 1.0), 1):
    parts.append(pi.box("stripe_%d" % i, (0.3, 1.3, 0.07), (x, -0.35, 2.7), "white", rot=(20, 0, 0)))
parts.extend([
    pi.box("crate_red", (0.5, 0.4, 0.2), (0.6, -0.3, 1.0), "red"),
    pi.box("crate_yellow", (0.45, 0.4, 0.2), (-0.5, -0.3, 1.0), "yellow"),
    pi.sphere("melon", 0.13, (-0.5, -0.3, 1.22), "green", segments=8, rings=5),
    pi.sphere("apple", 0.1, (0.6, -0.3, 1.2), "dark_red", segments=8, rings=5),
])
prop = pi.join(parts, "market_stall")
triangles = pi.count_triangles([prop])
print("market_stall triangles:", triangles)
if triangles > 500:
    pi.fail("market_stall depasse 500 triangles")
pi.export_glb("assets/models/props/market_stall.glb")
pi.render_views("props", "market_stall")
