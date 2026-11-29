import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi
import base_body as bb


def main():
    pi.reset_scene()
    extras = [
        (pi.box("hood_top", (0.34, 0.34, 0.08), (0, 0.01, 1.80), "dark_grey"), "head"),
        (pi.box("hood_back", (0.34, 0.10, 0.36), (0, 0.13, 1.63), "dark_grey"), "head"),
        (pi.box("hood_left", (0.05, 0.28, 0.34), (0.165, 0.02, 1.63), "dark_grey"), "head"),
        (pi.box("hood_right", (0.05, 0.28, 0.34), (-0.165, 0.02, 1.63), "dark_grey"), "head"),
        (pi.box("hood_tip", (0.12, 0.12, 0.10), (0, 0.14, 1.85), "dark_grey"), "head"),
        (pi.box("capelet", (0.58, 0.34, 0.10), (0, 0, 1.40), "dark_grey"), "body"),
        (pi.box("scarf", (0.30, 0.30, 0.05), (0, 0, 1.46), "dark_red"), "body"),
    ]
    mesh, arm = bb.build_character("npc_smuggler", shirt="dark_grey", pants="black",
                                   boots="black", hair="dark_grey", extras=extras)
    bb.add_idle(arm)
    n = pi.count_triangles([mesh])
    print("PI_TRIANGLES: %d" % n)
    pi.export_glb("assets/models/characters/npc_smuggler.glb", animated=True)
    pi.render_views("characters", "npc_smuggler")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        pi.fail("construction de npc_smuggler : %s" % exc)
