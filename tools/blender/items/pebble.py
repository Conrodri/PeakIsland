import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

try:
    pi.reset_scene()
    parts = [pi.sphere("rock", 1, (0, 0, 0.04), "stone", segments=6, rings=4,
                       scale=(0.05, 0.045, 0.04))]
    obj = pi.join(parts, "pebble")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("pebble: budget de triangles depasse")
    pi.export_glb("assets/models/items/pebble.glb")
    pi.render_views("items", "pebble")
except Exception as exc:
    pi.fail("pebble: %s" % exc)
