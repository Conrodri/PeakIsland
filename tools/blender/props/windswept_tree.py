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
o, t1 = seg("t0", (0, 0, 0), -90, 8, 1.5, "brown", r=0.24, r_top=0.19, verts=7)
parts.append(o)
o, t2 = seg("t1", (t1[0], t1[1], t1[2] - 0.05), -90, 22, 1.4, "brown", r=0.19, r_top=0.14, verts=7)
parts.append(o)
o, t3 = seg("t2", (t2[0], t2[1], t2[2] - 0.05), -90, 42, 1.3, "brown", r=0.14, r_top=0.09, verts=7)
parts.append(o)
o, t4 = seg("t3", (t3[0], t3[1], t3[2] - 0.05), -90, 62, 1.0, "dark_brown", r=0.09, r_top=0.04, verts=6)
parts.append(o)
o, b1 = seg("br0", (t2[0], t2[1], t2[2]), -90, 70, 1.0, "dark_brown", r=0.06, r_top=0.025, verts=5)
parts.append(o)
o, b2 = seg("br1", (t1[0], t1[1], t1[2]), 90, 60, 0.7, "dark_brown", r=0.05, r_top=0.02, verts=5)
parts.append(o)
parts.append(ball("c0", 0.8, (t4[0] + 0.5, 0, t4[2] + 0.05), "dark_green", (1.5, 1, 0.55), seg_=7, rings=5))
parts.append(ball("c1", 0.55, (b1[0] + 0.3, 0.1, b1[2] + 0.1), "green", (1.4, 1, 0.55), seg_=7, rings=5))
parts.append(ball("c2", 0.4, (b2[0] - 0.1, 0.1, b2[2] + 0.15), "dark_green", (1.2, 1, 0.6), seg_=6, rings=4))
finish(parts, "windswept_tree")
