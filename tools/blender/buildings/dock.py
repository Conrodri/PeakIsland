import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy


def main():
    pi.reset_scene()
    parts = []
    for i in range(10):
        parts.append(pi.box("plank_%d" % i, (3, 0.96, 0.25),
                            (0, -4.5 + i, 0.675), "wood" if i % 2 == 0 else "tan"))
    for x in (-1.2, 1.2):
        parts.append(pi.box("stringer", (0.2, 10, 0.2), (x, 0, 0.45), "brown"))
    for x in (-1.3, 1.3):
        for y in (-4.5, -1.5, 1.5, 4.5):
            parts.append(pi.cylinder("pile", 0.14, 1.1, (x, y, 0.55),
                                     "dark_brown", vertices=8))
        parts.append(pi.cylinder("bollard", 0.12, 0.5, (x, -4.7, 1.05),
                                 "dark_brown", vertices=8))
    parts.append(pi.box("crate", (0.6, 0.6, 0.5), (-0.8, 3, 1.05), "wood"))
    parts.append(pi.cylinder("rope", 0.25, 0.12, (0.9, -2, 0.86), "tan", vertices=8))
    dock = pi.join(parts, "dock")
    bpy.context.scene.cursor.location = (0, 0, 0)
    dock.select_set(True)
    bpy.context.view_layer.objects.active = dock
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    dock.select_set(False)
    collision = pi.box("dock_a-colonly", (3, 10, 0.25), (0, 0, 0.675), "wood")
    triangles = pi.count_triangles([dock, collision])
    print("Triangles:", triangles)
    if triangles > 3000:
        pi.fail("budget de 3000 triangles depasse : %d" % triangles)
    pi.export_glb("assets/models/buildings/dock.glb")
    collision.hide_render = True
    collision.hide_viewport = True
    pi.render_views("buildings", "dock")


try:
    main()
except Exception as exc:
    pi.fail("construction du dock : %s" % exc)
