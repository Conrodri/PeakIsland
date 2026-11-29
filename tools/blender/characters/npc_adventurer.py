import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import pi_common as pi
import base_body as bb


def main():
    pi.reset_scene()
    extras = [
        (pi.box("cape", (0.52, 0.04, 0.86), (0, 0.15, 1.00), "blue"), "body"),
        (pi.box("shoulders", (0.56, 0.30, 0.06), (0, 0, 1.43), "blue"), "body"),
        (pi.box("backpack", (0.32, 0.16, 0.42), (0, 0.26, 1.05), "wood"), "body"),
        (pi.cylinder("bedroll", 0.07, 0.34, (0, 0.26, 1.34), "green", rot=(0, 90, 0)), "body"),
    ]
    mesh, arm = bb.build_character("npc_adventurer", shirt="tan", pants="brown",
                                   boots="dark_brown", hair="dark_brown", extras=extras)
    bb.add_idle(arm)
    n = pi.count_triangles([mesh])
    print("PI_TRIANGLES: %d" % n)
    pi.export_glb("assets/models/characters/npc_adventurer.glb", animated=True)
    pi.render_views("characters", "npc_adventurer")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        pi.fail("construction de npc_adventurer : %s" % exc)
