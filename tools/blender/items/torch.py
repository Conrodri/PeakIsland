import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

NAME = "torch"

def main():
    pi.reset_scene()
    parts = [
        pi.cylinder("manche", 0.025, 0.5, (0, 0, 0.25), "brown"),
        pi.cone("chiffon", 0.03, 0.08, (0, 0, 0.48), "dark_brown", radius_top=0.045),
        pi.sphere("flamme", 0.07, (0, 0, 0.58), "orange", scale=(1, 1, 0.09/0.07)),
        pi.sphere("coeur", 0.035, (0, 0, 0.625), "yellow", scale=(1, 1, 2)),
    ]
    for obj, color in ((parts[2], "orange"), (parts[3], "yellow")):
        mat = pi.material(color)
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Emission Color"].default_value = (*pi.PALETTE[color], 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.0
        obj.data.materials[0] = mat

    obj = pi.join(parts, NAME)
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("budget de 300 triangles depasse")
    pi.export_glb("assets/models/items/" + NAME + ".glb")
    pi.render_views("items", NAME)

try:
    main()
except Exception as exc:
    pi.fail(str(exc))
