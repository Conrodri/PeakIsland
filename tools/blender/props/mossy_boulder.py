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

a = ball("rock_a", 0.8, (0, 0, 0.45), "stone", (1.2, 1.0, 0.8), seg_=8, rings=6)
jitter(a, 0.05, 1)
b = ball("rock_b", 0.5, (0.65, -0.3, 0.3), "grey", (1.1, 1, 0.8), seg_=7, rings=5)
jitter(b, 0.04, 2)
parts = [a, b,
    ball("moss_top", 0.75, (-0.1, 0.05, 0.62), "moss", (1.2, 1.1, 0.7), seg_=8, rings=5),
    ball("moss_b", 0.3, (0.65, -0.3, 0.52), "moss", (1, 1, 0.45), seg_=6, rings=4),
    ball("moss_side", 0.22, (-0.7, -0.35, 0.3), "moss", (1, 1, 0.8), seg_=6, rings=4),
]
finish(parts, "mossy_boulder")
