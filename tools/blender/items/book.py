import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

try:
    pi.reset_scene()
    parts = [
        pi.box("lower_cover", (0.22, 0.30, 0.012), (0, 0, 0.006), "dark_red"),
        pi.box("pages", (0.20, 0.285, 0.046), (-0.01, -0.0075, 0.035), "white"),
        pi.box("upper_cover", (0.22, 0.30, 0.012), (0, 0, 0.064), "dark_red"),
        pi.box("spine", (0.014, 0.30, 0.07), (-0.103, 0, 0.035), "dark_red"),
        pi.box("emblem", (0.0707, 0.0707, 0.004), (0, 0, 0.072), "gold", rot=(0, 0, 45)),
        pi.box("clasp", (0.025, 0.018, 0.004), (0.0975, 0, 0.072), "gold"),
    ]
    for x in (-0.09, 0.09):
        for y in (-0.13, 0.13):
            parts.append(pi.box("corner", (0.03, 0.03, 0.004), (x, y, 0.072), "gold"))
    obj = pi.join(parts, "book")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("book: budget de triangles depasse")
    pi.export_glb("assets/models/items/book.glb")
    pi.render_views("items", "book")
except Exception as exc:
    pi.fail("book: %s" % exc)
