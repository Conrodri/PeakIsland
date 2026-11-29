import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pi_common as pi

import bpy

pi.reset_scene()
parts = [
    pi.cylinder("body", 0.33, 0.9, (0, 0, 0.5), "wood", vertices=12),
    pi.cylinder("belly", 0.35, 0.5, (0, 0, 0.5), "wood", vertices=12),
    pi.cylinder("lower_hoop", 0.355, 0.06, (0, 0, 0.25), "dark_grey", vertices=12),
    pi.cylinder("upper_hoop", 0.355, 0.06, (0, 0, 0.75), "dark_grey", vertices=12),
    pi.cylinder("lid", 0.30, 0.03, (0, 0, 0.985), "brown", vertices=12),
]
prop = pi.join(parts, "proof_prop")
bpy.context.scene.cursor.location = (0, 0, 0)
prop.select_set(True)
bpy.context.view_layer.objects.active = prop
bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
prop.select_set(False)
triangles = pi.count_triangles([prop])
print("Triangles:", triangles)
if triangles > 300:
    raise RuntimeError("Triangle budget exceeded")
pi.export_glb("assets/models/_proof/proof_prop.glb")
pi.render_views("_proof", "proof_prop")
