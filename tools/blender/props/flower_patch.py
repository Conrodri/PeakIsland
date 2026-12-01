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

cols = ["red", "yellow", "pink", "white", "purple", "orange", "yellow", "pink", "red"]
parts = []
for i in range(5):
    az = i * 72 + 10
    o, _ = seg("leaf%d" % i, (0.04 * math.cos(i), 0.04 * math.sin(i), 0), az, 55, 0.2, "green", size=(0.07, 0.01))
    parts.append(o)
for i, c in enumerate(cols):
    ang = math.radians(i * 40 + 5)
    rad = 0.06 + 0.07 * (i % 3)
    base = (rad * math.cos(ang), rad * math.sin(ang), 0)
    h = 0.22 + 0.04 * (i % 4)
    o, tip = seg("stem%d" % i, base, math.degrees(ang) + 90, 8 + (i % 3) * 4, h, "green", r=0.012, r_top=0.008, verts=4)
    parts.append(o)
    parts.append(ball("flower%d" % i, 0.045, (tip[0], tip[1], tip[2]), c, (1, 1, 0.7), seg_=6, rings=3))
finish(parts, "flower_patch")
