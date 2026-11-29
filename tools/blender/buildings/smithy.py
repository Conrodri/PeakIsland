import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy


def main():
    pi.reset_scene()
    parts = [
        pi.box("back", (8, 0.5, 3.4), (0, 3.25, 1.7), "stone"),
        pi.box("left", (0.5, 7, 3.4), (-3.75, 0, 1.7), "stone"),
        pi.box("right", (0.5, 7, 3.4), (3.75, 0, 1.7), "stone"),
        pi.box("pillar_left", (0.6, 0.6, 3.4), (-3.5, -3.2, 1.7), "grey"),
        pi.box("pillar_right", (0.6, 0.6, 3.4), (3.5, -3.2, 1.7), "grey"),
        pi.box("beam", (8, 0.6, 0.6), (0, -3.2, 3.1), "dark_brown"),
        pi.box("floor", (7, 6.5, 0.15), (0, 0, 0.075), "dark_grey"),
        pi.box("hearth", (2.4, 1.2, 1), (-2, 2.4, 0.65), "grey"),
        pi.box("embers", (1.6, 0.8, 0.1), (-2, 2.4, 1.17), "orange"),
        pi.box("flue", (1.2, 0.6, 2.4), (-2, 2.8, 2.2), "grey"),
        pi.cylinder("stump", 0.4, 0.75, (1.2, -0.3, 0.525), "brown"),
        pi.box("anvil", (0.5, 1.2, 0.35), (1.2, -0.3, 0.95), "black"),
        pi.box("water_trough", (1.4, 0.8, 0.6), (2.6, 1.8, 0.45), "dark_blue"),
        pi.box("chimney", (0.9, 0.9, 2.6), (-2, 2.8, 4.7), "grey"),
        pi.box("chimney_cap", (1.1, 1.1, 0.16), (-2, 2.8, 6.08), "black"),
        pi.box("sign", (1.2, 0.12, 0.6), (0, -3.56, 3.1), "dark_brown"),
        pi.box("hammer_head", (0.35, 0.1, 0.2), (-0.3, -3.64, 3.1), "grey"),
        pi.box("hammer_handle", (0.1, 0.1, 0.32), (-0.3, -3.64, 2.9), "grey"),
    ]
    mesh = bpy.data.meshes.new("roof_mesh")
    mesh.from_pydata(
        [(-4.4, -3.9, 3.4), (-4.4, 3.9, 3.4), (-4.4, 0, 5.2),
         (4.4, -3.9, 3.4), (4.4, 3.9, 3.4), (4.4, 0, 5.2)],
        [], [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (0, 2, 5, 3), (1, 4, 5, 2)])
    mesh.materials.append(pi.material("dark_grey"))
    mesh.update()
    roof = bpy.data.objects.new("roof", mesh)
    bpy.context.collection.objects.link(roof)
    bpy.context.view_layer.objects.active = roof
    roof.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    roof.select_set(False)
    parts.append(roof)
    visual = pi.join(parts, "smithy")
    bpy.context.scene.cursor.location = (0, 0, 0)
    visual.select_set(True)
    bpy.context.view_layer.objects.active = visual
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    visual.select_set(False)
    collision = pi.box("smithy_a-colonly", (8, 7, 3.4), (0, 0, 1.7), "grey")
    triangles = pi.count_triangles([visual, collision])
    print("Triangles:", triangles)
    if triangles > 3000:
        pi.fail("budget de 3000 triangles depasse : %d" % triangles)
    pi.export_glb("assets/models/buildings/smithy.glb")
    collision.hide_render = True
    collision.hide_viewport = True
    pi.render_views("buildings", "smithy")


try:
    main()
except Exception as exc:
    pi.fail("construction smithy : %s" % exc)
