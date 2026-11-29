import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import pi_common as pi

pi.reset_scene()

parts = []
def part(obj, bone):
    pi.assign_part(obj, bone)
    parts.append(obj)

for side, x in (("g", 0.3), ("d", -0.3)):
    for end, y in (("av", -0.45), ("ar", 0.45)):
        name = "patte_%s_%s" % (end, side)
        part(pi.box(name, (0.15, 0.15, 0.5), (x, y, 0.25), "grey"), name)
part(pi.box("torse", (0.55, 1.3, 0.45), (0, 0, 0.725), "grey"), "corps")
part(pi.box("tete", (0.4, 0.45, 0.4), (0, -0.85, 0.75), "grey"), "tete")
part(pi.box("museau", (0.2, 0.3, 0.15), (0, -1.2, 0.69), "dark_grey"), "tete")
part(pi.box("truffe", (0.1, 0.06, 0.07), (0, -1.36, 0.71), "black"), "tete")
for side, sign in (("g", 1), ("d", -1)):
    part(pi.box("oreille_" + side, (0.1, 0.1, 0.14), (sign * 0.12, -0.8, 1.0), "dark_grey"), "tete")
    part(pi.box("oeil_" + side, (0.05, 0.05, 0.05), (sign * 0.15, -1.06, 0.83), "yellow"), "tete")
    part(pi.sphere("pupille_" + side, 0.012, (sign * 0.15, -1.088, 0.83), "black", segments=8, rings=6, scale=(1, 0.5, 1)), "tete")
    part(pi.cone("croc_" + side, 0.018, 0.06, (sign * 0.07, -1.25, 0.59), "white", vertices=6, rot=(180, 0, 0), radius_top=0), "tete")
part(pi.box("machoire", (0.16, 0.28, 0.06), (0, -1.17, 0.6), "dark_grey"), "machoire")
part(pi.box("queue", (0.12, 0.5, 0.12), (0, 0.85, 0.86), "grey", rot=(30, 0, 0)), "queue")
part(pi.cylinder("bout_truffe", 0.025, 0.01, (0, -1.395, 0.71), "black", vertices=8, rot=(90, 0, 0)), "tete")
pi.empty("zone_morsure", (0, -1.36, 0.69))
mesh = pi.join(parts, "wolf")

def bone(name, head, parent):
    return (name, head, (head[0], head[1], head[2] + 0.3), parent)

bones = [bone("corps", (0, 0, 0.725), None),
         bone("tete", (0, -0.65, 0.75), "corps"),
         bone("machoire", (0, -1.0, 0.66), "tete"),
         bone("queue", (0, 0.65, 0.8), "corps")]
for side, x in (("g", 0.3), ("d", -0.3)):
    for end, y in (("av", -0.45), ("ar", 0.45)):
        bones.append(bone("patte_%s_%s" % (end, side), (x, y, 0.5), "corps"))
arm = pi.make_armature("wolf_arm", bones)
pi.bind(mesh, arm)

names = [b[0] for b in bones]
def pose(**changes):
    return {name: changes.get(name, {}) for name in names}

pi.make_animation(arm, "idle", {
    0: pose(),
    6: pose(tete={"rot": (3, 14, 0)}, queue={"rot": (0, 12, 0)}),
    12: pose(corps={"scale": (1.02, 1.03, 1.02)}, machoire={"rot": (6, 0, 0)}),
    18: pose(tete={"rot": (3, -14, 0)}, queue={"rot": (0, -12, 0)}),
    24: pose(),
})
extension = pose(corps={"loc": (0, 0.03, 0), "rot": (-4, 0, 0)}, tete={"rot": (4, 0, 0)}, queue={"rot": (-20, 0, 0)}, patte_av_g={"rot": (-40, 0, 0)}, patte_av_d={"rot": (-40, 0, 0)}, patte_ar_g={"rot": (40, 0, 0)}, patte_ar_d={"rot": (40, 0, 0)})
ramasse = pose(corps={"loc": (0, -0.02, 0), "rot": (5, 0, 0)}, tete={"rot": (-4, 0, 0)}, queue={"rot": (-10, 0, 0)}, patte_av_g={"rot": (40, 0, 0)}, patte_av_d={"rot": (40, 0, 0)}, patte_ar_g={"rot": (-35, 0, 0)}, patte_ar_d={"rot": (-35, 0, 0)})
pi.make_animation(arm, "run", {0: extension, 4: ramasse, 8: extension})
pi.make_animation(arm, "attack", {
    0: pose(),
    5: pose(corps={"loc": (0, -0.07, -0.1), "rot": (-8, 0, 0)}, tete={"rot": (-10, 0, 0)}, machoire={"rot": (10, 0, 0)}, queue={"rot": (10, 0, 0)}, patte_av_g={"rot": (10, 0, 0)}, patte_av_d={"rot": (10, 0, 0)}, patte_ar_g={"rot": (-15, 0, 0)}, patte_ar_d={"rot": (-15, 0, 0)}),
    8: pose(corps={"loc": (0, 0.05, 0.25), "rot": (8, 0, 0)}, tete={"rot": (-6, 0, 0)}, machoire={"rot": (38, 0, 0)}, patte_av_g={"rot": (-45, 0, 0)}, patte_av_d={"rot": (-45, 0, 0)}, patte_ar_g={"rot": (35, 0, 0)}, patte_ar_d={"rot": (35, 0, 0)}),
    10: pose(corps={"loc": (0, 0, 0.4), "rot": (12, 0, 0)}, tete={"rot": (14, 0, 0)}, patte_av_g={"rot": (-35, 0, 0)}, patte_av_d={"rot": (-35, 0, 0)}, patte_ar_g={"rot": (25, 0, 0)}, patte_ar_d={"rot": (25, 0, 0)}),
    14: pose(corps={"loc": (0, -0.05, 0.25), "rot": (4, 0, 0)}, patte_av_g={"rot": (-10, 0, 0)}, patte_av_d={"rot": (-10, 0, 0)}, patte_ar_g={"rot": (10, 0, 0)}, patte_ar_d={"rot": (10, 0, 0)}),
    20: pose(),
})
pi.make_animation(arm, "hit", {0: pose(), 3: pose(corps={"loc": (0, 0, -0.12), "rot": (-10, 0, 0)}, tete={"rot": (-14, 0, 0)}, queue={"rot": (20, 0, 0)}), 8: pose()})

triangles = pi.count_triangles([mesh])
print("PI_TRIANGLES: %d" % triangles)
if triangles > 1500:
    pi.fail("budget de 1500 triangles depasse")
pi.export_glb("assets/models/monsters/wolf.glb", animated=True)
pi.render_views("monsters", "wolf")
pi.render_animation_frames("monsters", "wolf", "idle", [0, 6, 12])
pi.render_animation_frames("monsters", "wolf", "run", [0, 2, 4, 8])
pi.render_animation_frames("monsters", "wolf", "attack", [0, 5, 8, 10, 20])
pi.render_animation_frames("monsters", "wolf", "hit", [0, 3, 8])
