import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy


def build():
    pi.reset_scene()
    parts = [
        pi.box("walls", (12, 9, 7), (0, 0, 3.5), "white"),
        pi.box("base", (12.2, 9.2, 0.4), (0, 0, 0.2), "stone"),
    ]
    for z in (2.5, 4.8):
        parts.append(pi.box("cornice", (12.2, 9.2, 0.2), (0, 0, z), "grey"))

    # Closed gable roof with its ridge parallel to X.
    mesh = bpy.data.meshes.new("roof")
    mesh.from_pydata(
        [(-6.4, -4.9, 7), (6.4, -4.9, 7), (6.4, 4.9, 7),
         (-6.4, 4.9, 7), (-6.4, 0, 10), (6.4, 0, 10)],
        [], [(0, 3, 2, 1), (0, 1, 5, 4), (3, 4, 5, 2),
             (0, 4, 3), (1, 2, 5)])
    mesh.materials.append(pi.material("blue"))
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

    parts.extend([
        pi.box("door", (2, 0.15, 2.3), (0, -4.55, 1.55), "dark_brown"),
        pi.box("canopy", (3.2, 1.2, 0.15), (0, -5, 3), "dark_blue"),
        # The specified 1.4 m depth would extend to y=-5.9.
        pi.box("step", (3.4, 0.8, 0.2), (0, -5.2, 0.1), "stone"),
    ])
    for x in (-1.4, 1.4):
        parts.append(pi.box("canopy_post", (0.15, 0.15, 2.9), (x, -5.5, 1.45), "dark_brown"))
    for y in (-4.55, 4.55):
        for z, xs in ((1.6, (-4.5, -3, 3, 4.5)),
                      (3.6, (-4.5, -1.5, 1.5, 4.5)),
                      (5.9, (-4.5, -1.5, 1.5, 4.5))):
            for x in xs:
                parts.append(pi.box("window", (1, 0.12, 1.1), (x, y, z), "cyan"))
    for x in (-6.05, 6.05):
        for z in (3.6, 5.9):
            for y in (-2.5, 0, 2.5):
                parts.append(pi.box("side_window", (0.12, 1, 1.1), (x, y, z), "cyan"))
    parts.extend([
        pi.cylinder("flagpole", 0.06, 1.6, (0, 0, 10.8), "dark_grey"),
        pi.box("flag", (0.05, 0.9, 0.5), (0, -0.5, 11.3), "red"),
        pi.box("chimney", (0.8, 0.8, 1.6), (4, 2, 9.6), "stone"),
    ])
    visual = pi.join(parts, "hotel")
    bpy.context.scene.cursor.location = (0, 0, 0)
    visual.select_set(True)
    bpy.context.view_layer.objects.active = visual
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    visual.select_set(False)
    collision = pi.box("hotel_a-colonly", (12, 9, 7), (0, 0, 3.5), "white")
    triangles = pi.count_triangles([visual, collision])
    print("Triangles:", triangles)
    if triangles > 3000:
        pi.fail("budget de 3000 triangles depasse : %d" % triangles)
    pi.export_glb("assets/models/buildings/hotel.glb")
    collision.hide_render = True
    collision.hide_viewport = True
    pi.render_views("buildings", "hotel")


try:
    build()
except Exception as exc:
    pi.fail("construction de hotel : %s" % exc)
