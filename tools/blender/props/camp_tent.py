import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
vertices = [
    (-1.6, -1.5, 0), (1.6, -1.5, 0), (0, -1.5, 2.2),
    (-1.6, 1.5, 0), (1.6, 1.5, 0), (0, 1.5, 2.2),
]
faces = [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)]
mesh = bpy.data.meshes.new("canvas")
mesh.from_pydata(vertices, [], faces)
mesh.update()
canvas = bpy.data.objects.new("canvas", mesh)
bpy.context.collection.objects.link(canvas)
mesh.materials.append(pi.material("tan"))
parts = [
    canvas,
    pi.box("door", (0.9, 0.04, 1.5), (0, -1.52, 0.75), "dark_brown"),
    pi.box("door_flap", (0.45, 0.04, 1.5), (0.55, -1.54, 0.75), "orange"),
    pi.cylinder("ridge_pole", 0.04, 3.5, (0, 0, 2.22), "dark_brown", vertices=6, rot=(90, 0, 0)),
    pi.cylinder("peg_l", 0.03, 0.2, (-1.72, -1.5, 0.1), "wood", vertices=5),
    pi.cylinder("peg_r", 0.03, 0.2, (1.72, -1.5, 0.1), "wood", vertices=5),
]
prop = pi.join(parts, "camp_tent")
triangles = pi.count_triangles([prop])
print("camp_tent triangles:", triangles)
if triangles > 500:
    pi.fail("camp_tent depasse 500 triangles")
pi.export_glb("assets/models/props/camp_tent.glb")
pi.render_views("props", "camp_tent")
