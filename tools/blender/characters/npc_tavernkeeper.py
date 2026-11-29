import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi
import base_body as bb


def main():
    pi.reset_scene()
    extras = [
        (pi.box("apron", (0.42, 0.03, 0.60), (0, -0.145, 0.99), "white"), "body"),
        (pi.cylinder("mug", 0.05, 0.11, (-0.30, -0.07, 0.85), "gold"), "hand_r"),
        (pi.box("mug_handle", (0.02, 0.05, 0.07), (-0.30, -0.005, 0.85), "gold"), "hand_r"),
        (pi.box("apron_belt", (0.48, 0.28, 0.04), (0, 0, 0.84), "brown"), "body"),
    ]
    mesh, arm = bb.build_character("npc_tavernkeeper", shirt="red", pants="dark_brown",
                                   boots="dark_brown", hair="brown", extras=extras)
    bb.add_idle(arm)
    n = pi.count_triangles([mesh])
    print("PI_TRIANGLES: %d" % n)
    pi.export_glb("assets/models/characters/npc_tavernkeeper.glb", animated=True)
    pi.render_views("characters", "npc_tavernkeeper")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        pi.fail("construction de npc_tavernkeeper : %s" % exc)
