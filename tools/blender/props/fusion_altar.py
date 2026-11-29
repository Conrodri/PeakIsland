import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("base", (1.4, 1.4, 0.25), (0, 0, 0.125), "grey"),
    pi.box("step", (1.1, 1.1, 0.15), (0, 0, 0.325), "stone"),
    pi.box("pillar", (0.8, 0.55, 1.9), (0, 0, 1.35), "stone"),
    pi.box("cap", (1.0, 0.75, 0.15), (0, 0, 2.375), "grey"),
    pi.box("rune", (0.3, 0.05, 0.5), (0, -0.3, 1.5), "purple"),
    pi.cone("gem", 0.18, 0.3, (0, 0, 2.6), "purple", vertices=4),
]
bsdf = bpy.data.materials["mat_purple"].node_tree.nodes["Principled BSDF"]
bsdf.inputs["Emission Color"].default_value = (*pi.PALETTE["purple"], 1.0)
bsdf.inputs["Emission Strength"].default_value = 2.0
prop = pi.join(parts, "fusion_altar")
triangles = pi.count_triangles([prop])
print("Triangles: ", triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse : %d" % triangles)
pi.export_glb("assets/models/props/fusion_altar.glb")
pi.render_views("props", "fusion_altar")
