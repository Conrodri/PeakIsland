import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

def profile(name, points, thickness, color):
    # Extrusion d'un contour dans le plan YZ.
    obj = pi.box(name, (thickness, 1, 1), (0, 0, 0), color)
    mesh = obj.data
    verts = [(-thickness / 2, y, z) for y, z in points]
    verts += [(thickness / 2, y, z) for y, z in points]
    n = len(points)
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    mesh.clear_geometry()
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    return obj

NAME = "pickaxe"

def main():
    pi.reset_scene()
    parts = [
        pi.cylinder("manche", 0.03, 0.9, (0, 0, 0.45), "wood"),
        profile("tete", [(-0.35, 0.82), (-0.20, 0.86), (-0.08, 0.85),
                         (0.08, 0.85), (0.20, 0.86), (0.35, 0.82),
                         (0.22, 0.91), (0.08, 0.92), (-0.08, 0.92), (-0.22, 0.91)], 0.04, "dark_grey"),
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
