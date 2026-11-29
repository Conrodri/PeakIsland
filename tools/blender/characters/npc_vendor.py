import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi
import base_body as bb


def main():
    pi.reset_scene()
    extras = [
        (pi.box("satchel", (0.12, 0.30, 0.28), (0.37, 0, 0.92), "pink"), "body"),
        (pi.box("strap", (0.06, 0.29, 0.75), (0.055, 0, 1.165), "yellow", rot=(0, -50, 0)), "body"),
        (pi.box("cap", (0.30, 0.30, 0.10), (0, 0.01, 1.81), "pink"), "head"),
    ]
    mesh, arm = bb.build_character("npc_vendor", shirt="orange", pants="purple",
                                   boots="yellow", hair="black", extras=extras)
    bb.add_idle(arm)
    n = pi.count_triangles([mesh])
    print("PI_TRIANGLES: %d" % n)
    pi.export_glb("assets/models/characters/npc_vendor.glb", animated=True)
    pi.render_views("characters", "npc_vendor")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        pi.fail("construction de npc_vendor : %s" % exc)
