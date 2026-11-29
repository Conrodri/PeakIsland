import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.cylinder("stem", 0.06, 0.3, (0, 0, 0.15), "white", vertices=6),
    pi.sphere("cap", 0.25, (0, 0, 0.35), "cyan", segments=8, rings=5, scale=(1, 1, 0.55)),
    pi.cylinder("stem_small", 0.035, 0.16, (0.3, -0.1, 0.08), "white", vertices=6),
    pi.sphere("cap_small", 0.13, (0.3, -0.1, 0.18), "cyan", segments=8, rings=5, scale=(1, 1, 0.55)),
]
bsdf = bpy.data.materials["mat_cyan"].node_tree.nodes["Principled BSDF"]
bsdf.inputs["Emission Color"].default_value = (*pi.PALETTE["cyan"], 1.0)
bsdf.inputs["Emission Strength"].default_value = 2.0
prop = pi.join(parts, "moon_mushroom")
triangles = pi.count_triangles([prop])
print("Triangles:", triangles)
if triangles > 500:
    pi.fail("moon_mushroom : budget de triangles depasse")
pi.export_glb("assets/models/props/moon_mushroom.glb")
pi.render_views("props", "moon_mushroom")
