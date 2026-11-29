import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy
import bmesh


def build():
    pi.reset_scene()
    parts = [
        pi.box("walls", (11, 8, 4.2), (0, 0, 2.1), "wood"),
        pi.box("foundation", (11.2, 8.2, 0.3), (0, 0, 0.15), "stone"),
    ]
    for y in (-4.05, 4.05):
        for x in (-5.25, -1.75, 1.75, 5.25):
            parts.append(pi.box("timber_post", (0.25, 0.12, 4.2), (x, y, 2.1), "dark_brown"))
    parts.append(pi.box("front_beam", (11.2, 0.12, 0.25), (0, -4.05, 2.2), "dark_brown"))

    mesh = bpy.data.meshes.new("roof")
    mesh.from_pydata(
        [(-5.9, -4.4, 4.2), (-5.9, 4.4, 4.2), (-5.9, 0, 7.2),
         (5.9, -4.4, 4.2), (5.9, 4.4, 4.2), (5.9, 0, 7.2)],
        [], [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (0, 2, 5, 3), (1, 4, 5, 2)])
    mesh.materials.append(pi.material("dark_green"))
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    roof = bpy.data.objects.new("roof", mesh)
    bpy.context.collection.objects.link(roof)
    parts.append(roof)

    parts.extend([
        pi.box("door", (1.4, 0.15, 2.2), (0, -4.05, 1.1), "dark_brown"),
        pi.box("awning", (2.2, 0.6, 0.12), (0, -4.3, 2.5), "dark_brown"),
    ])
    for x in (-2.75, 2.75, -4.5, 4.5):
        parts.append(pi.box("window", (1, 0.12, 1), (x, -4.05, 2.2), "glow"))
    parts.extend([
        pi.box("sign_bracket", (0.12, 1.2, 0.12), (3, -4.6, 3.6), "dark_brown"),
        pi.box("sign", (0.15, 1, 0.8), (3, -5, 3.1), "gold"),
        pi.box("sign_hanger", (0.06, 0.06, 0.2), (3, -4.65, 3.6), "dark_brown"),
        pi.box("sign_hanger", (0.06, 0.06, 0.2), (3, -5.35, 3.6), "dark_brown"),
        pi.box("chimney", (0.6, 0.6, 2.4), (-3.5, 1.5, 6.2), "stone"),
        pi.box("chimney_cap", (0.8, 0.8, 0.2), (-3.5, 1.5, 7.5), "dark_grey"),
    ])
    visual = pi.join(parts, "tavern")
    bpy.context.scene.cursor.location = (0, 0, 0)
    visual.select_set(True)
    bpy.context.view_layer.objects.active = visual
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    visual.select_set(False)
    collision = pi.box("tavern_a-colonly", (11, 8, 4.5), (0, 0, 2.25), "stone")
    triangles = pi.count_triangles([visual, collision])
    print("Triangles:", triangles)
    if triangles > 3000:
        pi.fail("Budget de 3000 triangles depasse : %d" % triangles)
    pi.export_glb("assets/models/buildings/tavern.glb")
    collision.hide_render = True
    collision.hide_viewport = True
    pi.render_views("buildings", "tavern")


try:
    build()
except Exception as exc:
    pi.fail("Construction de tavern impossible : %s" % exc)
