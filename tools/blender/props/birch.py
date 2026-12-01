import os, sys, math, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi
import bpy

pi.reset_scene()
RNG = random.Random(7)


def tip_of(base, az, tilt, length):
    a, t = math.radians(az), math.radians(tilt)
    d = (-math.sin(t) * math.sin(a), math.sin(t) * math.cos(a), math.cos(t))
    return d, (base[0] + d[0] * length, base[1] + d[1] * length, base[2] + d[2] * length)


def seg(name, base, az, tilt, length, color, r=0.05, r_top=0.0, verts=5, size=None):
    """Segment de base `base`, cap az (0 = +Y), inclinaison tilt (0 = vertical, 90 = couche).
    Cone/tronc de cone, ou boite plate si size=(largeur, epaisseur). Retourne (objet, pointe)."""
    d, tip = tip_of(base, az, tilt, length)
    c = (base[0] + d[0] * length / 2, base[1] + d[1] * length / 2, base[2] + d[2] * length / 2)
    if size:
        o = pi.box(name, (size[0], size[1], length), c, color, rot=(-tilt, 0, az))
    else:
        o = pi.cone(name, r, length, c, color, vertices=verts, rot=(-tilt, 0, az), radius_top=r_top)
    return o, tip


def ball(name, r, loc, color, scale=(1, 1, 1), seg_=8, rings=6):
    return pi.sphere(name, r, loc, color, segments=seg_, rings=rings, scale=scale)


def jitter(o, amt, seed=3):
    rg = random.Random(seed)
    for v in o.data.vertices:
        v.co.x += rg.uniform(-amt, amt)
        v.co.y += rg.uniform(-amt, amt)
        v.co.z += rg.uniform(-amt, amt)


def finish(parts, name, budget=500):
    prop = pi.join(parts, name)
    bpy.context.view_layer.objects.active = prop
    prop.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    prop.select_set(False)
    lo = min(v.co.z for v in prop.data.vertices)
    for v in prop.data.vertices:
        v.co.z -= lo
    tris = pi.count_triangles([prop])
    print("Triangles:", tris)
    if tris > budget:
        pi.fail("%s : budget de triangles depasse" % name)
    pi.export_glb("assets/models/props/%s.glb" % name)
    pi.render_views("props", name)

parts = []
o, tip = seg("trunk0", (0, 0, 0), -90, 3, 2.6, "birch", r=0.14, r_top=0.1, verts=8)
parts.append(o)
o, tip = seg("trunk1", (tip[0], tip[1], tip[2] - 0.05), 90, 4, 2.6, "birch", r=0.1, r_top=0.05, verts=8)
parts.append(o)
for i, z in enumerate([0.5, 1.1, 1.8, 2.5, 3.2]):
    parts.append(pi.box("mark%d" % i, (0.12, 0.07, 0.07), (0.04 * (i % 2), -0.12 + 0.01 * i, z), "black", rot=(0, 0, 15 * i)))
for i, (dx, dy, dz) in enumerate([(0.8, 0.2, 4.4), (-0.7, -0.2, 4.0), (0.2, 0.7, 4.8), (-0.1, -0.7, 4.5)]):
    parts.append(ball("crown%d" % i, 0.85 - 0.08 * (i % 2), (tip[0] + dx * 0.8, tip[1] + dy, dz), "lime" if i % 2 else "green", (1, 1, 1.2), seg_=7, rings=5))
parts.append(ball("crown_top", 0.7, (tip[0], tip[1], 5.5), "lime", (1, 1, 1.2), seg_=7, rings=5))
finish(parts, "birch")
