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
specs = [(0, 0, 0, 2.0, 4, True), (0.15, 0.1, 140, 1.7, 7, True), (-0.15, 0.08, 250, 1.9, 6, False), (0.05, -0.18, 40, 1.5, 8, True),
         (-0.1, -0.1, 300, 1.35, 10, False), (0.22, -0.05, 90, 1.6, 9, False)]
for i, (x, y, az, h, t, head) in enumerate(specs):
    o, tip = seg("st%d" % i, (x, y, 0), az, t, h, "lime" if i % 2 else "green", r=0.022, r_top=0.012, verts=5)
    parts.append(o)
    if head:
        o, _ = seg("hd%d" % i, (tip[0], tip[1], tip[2] - 0.22), az, t, 0.25, "dark_brown", r=0.04, r_top=0.035, verts=6)
        parts.append(o)
        o, _ = seg("tp%d" % i, (tip[0], tip[1], tip[2] + 0.02), az, t, 0.1, "brown", r=0.012, r_top=0.0, verts=4)
        parts.append(o)
for i in range(4):
    o, _ = seg("lf%d" % i, (0.05 * i - 0.08, 0.06, 0), i * 95 + 30, 14 + 5 * i, 1.3 - 0.1 * i, "green", size=(0.06, 0.012))
    parts.append(o)
finish(parts, "reeds")
