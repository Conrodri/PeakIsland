import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy
import bmesh


def build():
    pi.reset_scene()
    parts = [
        pi.box("walls", (7, 6, 3.2), (0, 0, 1.6), "white"),
        pi.box("foundation", (7.2, 6.2, 0.3), (0, 0, 0.15), "stone"),
    ]

    mesh = bpy.data.meshes.new("roof")
    mesh.from_pydata(
        [(-3.9, -3.4, 3.2), (3.9, -3.4, 3.2),
         (-3.9, 3.4, 3.2), (3.9, 3.4, 3.2),
         (-3.9, 0, 5.2), (3.9, 0, 5.2)],
        [], [(0, 2, 3, 1), (0, 1, 5, 4), (2, 4, 5, 3),
             (0, 4, 2), (1, 3, 5)])
    mesh.materials.append(pi.material("orange"))
    roof = bpy.data.objects.new("roof", mesh)
    bpy.context.collection.objects.link(roof)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    parts.append(roof)

    parts.extend([
        pi.box("door", (1.2, 0.15, 2), (1.8, -3.05, 1), "brown"),
        pi.box("window_frame", (2.9, 0.1, 1.6), (-1.2, -3, 1.6), "dark_brown"),
        pi.box("window", (2.6, 0.12, 1.3), (-1.2, -3.11, 1.6), "cyan"),
        pi.box("awning", (3.2, 1, 0.12), (-1.2, -3.5, 2.6), "red"),
    ])
    for x in (-2.4, -1.2, 0):
        parts.append(pi.box("awning_stripe", (0.4, 1.02, 0.13), (x, -3.5, 2.61), "white"))
    for x in (-2.75, 0.35):
        parts.append(pi.box("awning_post", (0.1, 0.1, 2.6), (x, -3.95, 1.3), "dark_brown"))
    parts.extend([
        pi.box("sign_bracket", (0.1, 0.5, 0.1), (1.8, -3.2, 2.95), "dark_brown"),
        pi.box("sign_hanger", (0.1, 0.1, 0.25), (1.8, -3.35, 2.85), "dark_brown"),
        pi.sphere("bread_sign", 1, (1.8, -3.3, 2.7), "tan", scale=(0.45, 0.2, 0.25)),
        pi.box("chimney", (0.9, 0.9, 3.4), (-2.2, 1.5, 4.4), "dark_red"),
        pi.box("chimney_cap", (1.1, 1.1, 0.15), (-2.2, 1.5, 6.175), "dark_grey"),
        pi.sphere("smoke_lower", 0.25, (-2.2, 1.5, 6.3), "white"),
        pi.sphere("smoke_upper", 0.2, (-2.1, 1.5, 6.6), "white"),
    ])
    visual = pi.join(parts, "bakery")
    bpy.context.scene.cursor.location = (0, 0, 0)
    visual.select_set(True)
    bpy.context.view_layer.objects.active = visual
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    visual.select_set(False)
    collision = pi.box("bakery_a-colonly", (7, 6, 3.2), (0, 0, 1.6), "white")
    triangles = pi.count_triangles([visual, collision])
    print("Triangles:", triangles)
    if triangles > 3000:
        pi.fail("budget de 3000 triangles depasse : %d" % triangles)
    pi.export_glb("assets/models/buildings/bakery.glb")
    collision.hide_render = True
    collision.hide_viewport = True
    pi.render_views("buildings", "bakery")


try:
    build()
except Exception as exc:
    pi.fail("echec de la construction de bakery : %s" % exc)
