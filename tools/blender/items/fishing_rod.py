import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

NAME = "fishing_rod"

def main():
    pi.reset_scene()
    parts = [
        pi.cone("canne", 0.02, 1.4, (0, 0, 0.7), "wood", radius_top=0.006),
        pi.cylinder("poignee", 0.022, 0.3, (0, 0, 0.15), "tan"),
        pi.box("moulinet", (0.04, 0.05, 0.08), (0.04, 0, 0.32), "dark_grey"),
        pi.cylinder("fil", 0.004, 0.1, (0, 0, 1.45), "white", vertices=6),
        pi.sphere("flotteur", 0.025, (0, 0, 1.53), "red"),
    ]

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
