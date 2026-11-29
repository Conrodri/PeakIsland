import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy
import math

try:
    pi.reset_scene()
    rock = pi.sphere("rock", 0.8, (0, 0, 0.8), "stone", segments=10, rings=6)
    # Irregular facets while preserving the poles and the specified bounds.
    for v in rock.data.vertices:
        if abs(v.co.z) < 0.79:
            factor = 0.92 + 0.08 * math.sin(v.index * 2.4)
            v.co.x *= factor
            v.co.y *= factor
    parts = [rock,
        pi.sphere("grey_bump_a", 0.19, (0.59, 0.02, 0.94), "grey", segments=6, rings=4),
        pi.sphere("grey_bump_b", 0.16, (-0.23, -0.59, 1.03), "grey", segments=6, rings=4)]
    obj = pi.join(parts, "boulder")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("boulder : budget de triangles depasse")
    pi.export_glb("assets/models/items/boulder.glb")
    pi.render_views("items", "boulder")
except Exception as exc:
    pi.fail("boulder : %s" % exc)
