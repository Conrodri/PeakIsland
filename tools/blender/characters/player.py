import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi
import base_body as bb


def pose(bones, **values):
    """Include every animated bone at each key, defaulting to rest."""
    return {bone: values.get(bone, {}) for bone in bones}


def rot(x=0, y=0, z=0):
    return {"rot": (x, y, z)}


def loc(y):
    return {"loc": (0, y, 0)}


def main():
    pi.reset_scene()
    mesh, arm = bb.build_character("player")
    n = pi.count_triangles([mesh])
    print("PI_TRIANGLES: %d" % n)
    if n > 1500:
        pi.fail("budget de 1500 triangles depasse")
    bb.add_idle(arm)

    bones = ("leg_l", "leg_r", "arm_l", "arm_r", "root", "body")
    p0 = pose(bones, leg_l=rot(-28), leg_r=rot(28), arm_l=rot(25),
              arm_r=rot(-25), root=loc(-0.02), body=rot(z=4))
    pi.make_animation(arm, "walk", {
        0: p0,
        4: pose(bones, leg_r=rot(-8), root=loc(0.02)),
        8: pose(bones, leg_l=rot(28), leg_r=rot(-28), arm_l=rot(-25),
                arm_r=rot(25), root=loc(-0.02), body=rot(z=-4)),
        12: pose(bones, leg_l=rot(-8), root=loc(0.02)),
        16: p0,
    })

    bones = ("leg_l", "leg_r", "arm_l", "arm_r", "root", "body", "head")
    def sprint(ll, lr, al, ar, height):
        return pose(bones, leg_l=rot(ll), leg_r=rot(lr), arm_l=rot(al),
                    arm_r=rot(ar), root=loc(height), body=rot(16), head=rot(-10))
    s0 = sprint(-55, 50, 60, -60, -0.04)
    pi.make_animation(arm, "sprint", {
        0: s0, 3: sprint(-15, 0, 0, 0, 0.05),
        6: sprint(50, -55, -60, 60, -0.04),
        9: sprint(0, -15, 0, 0, 0.05), 12: s0,
    })

    bones = ("leg_l", "leg_r", "arm_l", "arm_r", "root", "body")
    airborne = pose(bones, leg_l=rot(-40), leg_r=rot(-25),
                    arm_l=rot(z=-55), arm_r=rot(z=55), root=loc(0.12), body=rot(-4))
    pi.make_animation(arm, "jump", {0: pose(bones), 3: airborne, 6: airborne})

    bones = ("arm_r", "arm_l", "leg_l", "leg_r", "body", "head")
    pi.make_animation(arm, "cast", {
        0: pose(bones),
        1: pose(bones, arm_r=rot(75), body=rot(-6, 0, -10)),
        3: pose(bones, arm_r=rot(-90), body=rot(8, 0, 6), head=rot(-4)),
        6: pose(bones, arm_r=rot(-80), body=rot(6, 0, 4)),
        12: pose(bones),
    })
    pi.make_animation(arm, "attack", {
        0: pose(bones),
        1: pose(bones, arm_r=rot(160), body=rot(-10), leg_l=rot(-10)),
        3: pose(bones, arm_r=rot(-85), body=rot(18), leg_l=rot(-22), leg_r=rot(10)),
        6: pose(bones, arm_r=rot(-60), body=rot(10), leg_l=rot(-12)),
        12: pose(bones),
    })

    bones = ("root", "arm_l", "arm_r", "leg_l", "leg_r", "head")
    pi.make_animation(arm, "death", {
        0: pose(bones),
        6: pose(bones, root={"rot": (-35, 0, 0), "loc": (0, -0.15, 0)},
                arm_l=rot(z=-15), arm_r=rot(z=15)),
        12: pose(bones, root={"rot": (-80, 0, 0), "loc": (0, -0.6, 0)}),
        18: pose(bones, root={"rot": (-90, 0, 0), "loc": (0, -0.68, 0)},
                 arm_l=rot(z=-25), arm_r=rot(z=25), leg_l=rot(z=-6),
                 leg_r=rot(z=6), head=rot(-8)),
    })

    pi.export_glb("assets/models/characters/player.glb", animated=True)
    pi.render_views("characters", "player")
    for anim, frames in (
        ("idle", [0, 12, 24]), ("walk", [0, 4, 8]),
        ("sprint", [0, 3, 6]), ("jump", [0, 3, 6]),
        ("cast", [0, 1, 3, 12]), ("attack", [0, 1, 3, 12]),
        ("death", [0, 6, 12, 18]),
    ):
        pi.render_animation_frames("characters", "player", anim, frames)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        pi.fail("construction du joueur : %s" % exc)
