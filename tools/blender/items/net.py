import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy
import math

try:
    pi.reset_scene()
    # A 16-sided annulus, with flat front and back faces and 0.03 m depth.
    verts = []
    for y in (-0.015, 0.015):
        for radius in (0.3, 0.26):
            for i in range(16):
                a = 2 * math.pi * i / 16
                verts.append((radius * math.sin(a), y, 0.35 + radius * math.cos(a)))
    faces = []
    for i in range(16):
        j = (i + 1) % 16
        faces.extend(((i, j, 16+j, 16+i), (32+j, 32+i, 48+i, 48+j),
                      (j, i, 32+i, 32+j), (16+i, 16+j, 48+j, 48+i)))
    mesh = bpy.data.meshes.new("rim")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    rim = bpy.data.objects.new("rim", mesh)
    bpy.context.collection.objects.link(rim)
    rim.data.materials.append(pi.material("tan"))
    parts = [rim, pi.cylinder("handle", 0.025, 0.1, (0, 0, 0.05), "wood", vertices=8)]
    for i, offset in enumerate((-0.12, 0, 0.12)):
        length = 2 * math.sqrt(0.265**2 - offset**2)
        parts.append(pi.box("horizontal_%d" % i, (length, 0.01, 0.01), (0, 0, 0.35 + offset), "tan"))
        parts.append(pi.box("vertical_%d" % i, (0.01, 0.01, length), (offset, 0, 0.35), "tan"))
    obj = pi.join(parts, "net")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("net : budget de triangles depasse")
    pi.export_glb("assets/models/items/net.glb")
    pi.render_views("items", "net")
except Exception as exc:
    pi.fail("net : %s" % exc)
