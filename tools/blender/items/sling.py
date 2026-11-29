import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

try:
    pi.reset_scene()
    parts = [pi.sphere("pouch", 1, (0, 0, 0.025), "dark_brown", segments=10, rings=6,
                       scale=(0.05, 0.04, 0.025))]
    for side in (-1, 1):
        parts.append(pi.box("strap", (0.015, 0.03, 0.34), (side * 0.06, 0, 0.22), "brown"))
        parts.append(pi.box("bend", (0.015, 0.03, 0.043), (side * 0.047, 0, 0.043),
                            "brown", rot=(0, side * 38, 0)))
        parts.append(pi.box("knot", (0.03, 0.03, 0.03), (side * 0.06, 0, 0.385), "dark_brown"))
    obj = pi.join(parts, "sling")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("sling: budget de triangles depasse")
    pi.export_glb("assets/models/items/sling.glb")
    pi.render_views("items", "sling")
except Exception as exc:
    pi.fail("sling: %s" % exc)
