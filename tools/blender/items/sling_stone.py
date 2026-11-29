import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

try:
    pi.reset_scene()
    parts = [
        pi.sphere("stone", 0.04, (0, 0, 0.04), "white", segments=14, rings=9),
        pi.box("rotation_mark", (0.02, 0.012, 0.012), (0.035, 0, 0.04), "dark_grey"),
    ]
    obj = pi.join(parts, "sling_stone")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("sling_stone: budget de triangles depasse")
    pi.export_glb("assets/models/items/sling_stone.glb")
    pi.render_views("items", "sling_stone")
except Exception as exc:
    pi.fail("sling_stone: %s" % exc)
