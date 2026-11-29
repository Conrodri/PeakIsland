import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
parts = [
    pi.box("furnace", (1.6, 1.2, 1.4), (0, 0, 0.7), "grey"),
    pi.box("fire", (1.0, 0.1, 0.8), (0, -0.6, 0.6), "orange"),
    pi.box("chimney", (0.5, 0.5, 1.2), (-0.4, 0.3, 2.0), "dark_grey"),
    pi.box("chimney_cap", (0.65, 0.65, 0.12), (-0.4, 0.3, 2.62), "black"),
    pi.box("anvil_base", (0.6, 0.9, 0.5), (1.5, 0, 0.25), "black"),
    pi.box("anvil_top", (0.5, 0.9, 0.2), (1.5, 0, 0.6), "dark_grey"),
    pi.cone("anvil_horn", 0.1, 0.35, (1.5, -0.6, 0.6), "dark_grey", vertices=6, rot=(90, 0, 0)),
    pi.cylinder("logs", 0.08, 0.5, (-1.0, -0.4, 0.08), "brown", vertices=6, rot=(0, 90, 0)),
]
bsdf = bpy.data.materials["mat_orange"].node_tree.nodes["Principled BSDF"]
bsdf.inputs["Emission Color"].default_value = (*pi.PALETTE["orange"], 1.0)
bsdf.inputs["Emission Strength"].default_value = 2.0
prop = pi.join(parts, "forge")
triangles = pi.count_triangles([prop])
print("Triangles: ", triangles)
if triangles > 500:
    pi.fail("Budget de 500 triangles depasse : %d" % triangles)
pi.export_glb("assets/models/props/forge.glb")
pi.render_views("props", "forge")
