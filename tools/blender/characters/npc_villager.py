import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi
import base_body as bb


def main():
    pi.reset_scene()
    extras = [
        (pi.cylinder("hat_brim", 0.28, 0.025, (0, 0, 1.79), "yellow", vertices=12), "head"),
        (pi.cylinder("hat_crown", 0.14, 0.10, (0, 0, 1.84), "yellow"), "head"),
    ]
    mesh, arm = bb.build_character("npc_villager", shirt="green", pants="tan",
                                   boots="brown", hair="dark_brown", extras=extras)
    bb.add_idle(arm)
    n = pi.count_triangles([mesh])
    print("PI_TRIANGLES: %d" % n)
    pi.export_glb("assets/models/characters/npc_villager.glb", animated=True)
    pi.render_views("characters", "npc_villager")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        pi.fail("construction de npc_villager : %s" % exc)
