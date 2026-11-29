import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

import bpy

def emissive(color):
    mat = pi.material(color)
    rgba = (*pi.PALETTE[color], 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Emission Color"].default_value = rgba
    bsdf.inputs["Emission Strength"].default_value = 2.0
    return mat

try:
    pi.reset_scene()
    core = pi.sphere("core", 0.16, (0, 0, 0.2), "orange", segments=8, rings=6)
    core.data.materials[0] = emissive("orange")
    parts = [core]
    for i, (x, y, z) in enumerate(((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))):
        lobe = pi.sphere("lobe_%d" % i, 0.05, (x * 0.15, y * 0.15, 0.2 + z * 0.15), "yellow", segments=6, rings=4)
        lobe.data.materials[0] = emissive("yellow")
        parts.append(lobe)
    obj = pi.join(parts, "fireball")
    bpy.context.scene.cursor.location = (0, 0, 0)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    obj.select_set(False)
    n = pi.count_triangles([obj])
    print("PI_TRIANGLES: %d" % n)
    if n > 300:
        pi.fail("fireball : budget de triangles depasse")
    pi.export_glb("assets/models/items/fireball.glb")
    pi.render_views("items", "fireball")
except Exception as exc:
    pi.fail("fireball : %s" % exc)
