import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy


def main():
    pi.reset_scene()
    parts = [
        pi.box("walls", (7, 6, 3.2), (0, 0, 1.6), "tan"),
        pi.box("foundation", (7.2, 6.2, 0.3), (0, 0, 0.15), "stone"),
        pi.box("door", (1.2, 0.15, 2), (0, -3.05, 1), "dark_brown"),
        pi.box("step", (1.8, 0.8, 0.15), (0, -3.4, 0.075), "stone"),
    ]
    vertices = [(-3.9, -3.4, 3.2), (3.9, -3.4, 3.2), (0, -3.4, 5.4),
                (-3.9, 3.4, 3.2), (3.9, 3.4, 3.2), (0, 3.4, 5.4)]
    faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (0, 2, 5, 3), (1, 4, 5, 2)]
    mesh = bpy.data.meshes.new("roof")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(pi.material("red"))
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
    for x in (-1.75, 1.75):
        parts.append(pi.box("front_window", (1, 0.12, 1), (x, -3.03, 1.8), "cyan"))
        for offset in (-0.625, 0.625):
            parts.append(pi.box("shutter", (0.25, 0.14, 1), (x + offset, -3.05, 1.8), "dark_brown"))
    for x in (-3.5, 3.5):
        parts.append(pi.box("side_window", (0.12, 1, 1), (x, 0, 1.8), "cyan"))
    parts.append(pi.box("chimney", (0.8, 0.8, 2.6), (-2.2, 1.5, 4.5), "stone"))
    parts.append(pi.box("chimney_cap", (1, 1, 0.15), (-2.2, 1.5, 5.875), "dark_grey"))
    house = pi.join(parts, "house")
    bpy.context.scene.cursor.location = (0, 0, 0)
    house.select_set(True)
    bpy.context.view_layer.objects.active = house
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    house.select_set(False)
    collision = pi.box("house_a-colonly", (7, 6, 4.8), (0, 0, 2.4), "stone")
    triangles = pi.count_triangles([house, collision])
    print("Triangles:", triangles)
    if triangles > 3000:
        pi.fail("Budget de 3000 triangles depasse : %d" % triangles)
    pi.export_glb("assets/models/buildings/house.glb")
    collision.hide_render = True
    collision.hide_viewport = True
    pi.render_views("buildings", "house")


try:
    main()
except Exception as exc:
    pi.fail("Construction de house echouee : %s" % exc)
