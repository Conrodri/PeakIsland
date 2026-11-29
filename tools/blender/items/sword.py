import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

NAME = "sword"

def main():
    pi.reset_scene()
    parts = [
        pi.cylinder("poignee", 0.02, 0.18, (0, 0, 0.09), "dark_brown"),
        pi.sphere("pommeau", 0.03, (0, 0, 0.02), "gold", scale=(1, 1, 2/3)),
        pi.box("garde", (0.22, 0.04, 0.04), (0, 0, 0.2), "gold"),
        pi.box("lame", (0.05, 0.015, 0.68), (0, 0, 0.55), "white"),
        pi.cone("pointe", 0.025, 0.06, (0, 0, 0.92), "white", vertices=4, rot=(0, 0, 45)),
    ]
    # Aplatissement de la pointe pour suivre l'epaisseur de la lame.
    for v in parts[-1].data.vertices:
        v.co.y *= 0.3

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
