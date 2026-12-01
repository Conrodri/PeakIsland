"""PeakIsland - bibliotheque Blender commune (ARCHI 17). Executee DANS Blender 5.2 en ligne de commande.

Usage dans un script de lot (tools/blender/<categorie>/<nom>.py) :
    import sys, os
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
    import pi_common as pi
    pi.reset_scene()
    ...construire, animer...
    pi.export_glb("assets/models/<categorie>/<nom>.glb")
    pi.render_views("<categorie>", "<nom>")

Conventions : 1 unite = 1 m, +Z haut (Blender), avant du modele = -Y Blender, origine au sol au centre.
Tous les chemins passes aux fonctions sont RELATIFS A LA RACINE DU DEPOT.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
FPS = 24

# Palette commune : nom -> (r, g, b) en 0-1. Le materiau s'appelle "mat_<nom>".
PALETTE = {
    "white": (0.92, 0.92, 0.90), "black": (0.06, 0.06, 0.07), "grey": (0.45, 0.45, 0.47),
    "dark_grey": (0.22, 0.22, 0.25), "stone": (0.55, 0.53, 0.50), "brown": (0.36, 0.22, 0.12),
    "dark_brown": (0.20, 0.12, 0.07), "wood": (0.55, 0.36, 0.18), "tan": (0.80, 0.66, 0.46),
    "red": (0.78, 0.15, 0.12), "dark_red": (0.45, 0.07, 0.07), "orange": (0.95, 0.52, 0.12),
    "yellow": (0.95, 0.82, 0.20), "green": (0.28, 0.62, 0.22), "dark_green": (0.12, 0.35, 0.14),
    "lime": (0.62, 0.85, 0.25), "teal": (0.15, 0.58, 0.55), "cyan": (0.40, 0.85, 0.95),
    "blue": (0.18, 0.35, 0.80), "dark_blue": (0.08, 0.14, 0.40), "purple": (0.45, 0.22, 0.65),
    "pink": (0.92, 0.50, 0.65), "skin": (0.90, 0.70, 0.55), "gold": (0.90, 0.70, 0.15),
    "glow": (1.00, 0.95, 0.60),
    # Teintes de nature (ajoutees apres coup, les precedentes sont inchangees).
    "moss": (0.30, 0.48, 0.16), "birch": (0.90, 0.88, 0.82), "straw": (0.86, 0.80, 0.52),
    "bleached": (0.80, 0.76, 0.68),
}


def repo_path(rel):
    """Chemin absolu d'un chemin relatif au depot ; cree le dossier parent."""
    p = os.path.join(REPO_ROOT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    return p


def script_args():
    """Arguments passes apres '--' sur la ligne de commande Blender."""
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def fail(msg):
    """Erreur franche : le script s'arrete avec un code non nul (build.ps1 le detecte)."""
    print("PI_ERROR: " + msg, file=sys.stderr)
    raise SystemExit(2)


# --- Scene -------------------------------------------------------------------------------------

def reset_scene():
    """Scene vide, metres, 24 i/s, Cycles processeur. A appeler en premier."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = 'METRIC'
    sc.unit_settings.scale_length = 1.0
    sc.render.fps = FPS
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 16
    return sc


def material(color):
    """Materiau plat 'mat_<color>' (cree une fois). color = cle de PALETTE."""
    if color not in PALETTE:
        fail("couleur hors palette : %s (palette : %s)" % (color, ", ".join(sorted(PALETTE))))
    name = "mat_" + color
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        r, g, b = PALETTE[color]
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Roughness"].default_value = 1.0
        mat.diffuse_color = (r, g, b, 1.0)
    return mat


# --- Primitives (centre = loc, en metres ; rot en degres) --------------------------------------

def _finish(obj, name, color, rot):
    obj.name = name
    obj.data.name = name
    if rot:
        obj.rotation_euler = tuple(math.radians(a) for a in rot)
    obj.data.materials.append(material(color))
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)
    return obj


def box(name, size, loc, color, rot=None):
    """Boite de dimensions size=(x, y, z) centree en loc."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.scale = size
    return _finish(o, name, color, rot)


def cylinder(name, radius, depth, loc, color, vertices=8, rot=None):
    """Cylindre d'axe Z, centre en loc."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=vertices, location=loc)
    return _finish(bpy.context.active_object, name, color, rot)


def cone(name, radius, depth, loc, color, vertices=8, rot=None, radius_top=0.0):
    """Cone (ou tronc de cone) d'axe Z, centre en loc."""
    bpy.ops.mesh.primitive_cone_add(radius1=radius, radius2=radius_top, depth=depth, vertices=vertices, location=loc)
    return _finish(bpy.context.active_object, name, color, rot)


def sphere(name, radius, loc, color, segments=8, rings=6, scale=(1, 1, 1), rot=None):
    """Sphere (ou ellipsoide via scale) centree en loc."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, segments=segments, ring_count=rings, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    return _finish(o, name, color, rot)


def empty(name, loc):
    """Objet vide (ex. zone_eye, ARCHI 17.1)."""
    o = bpy.data.objects.new(name, None)
    o.empty_display_type = 'PLAIN_AXES'
    o.empty_display_size = 0.2
    o.location = loc
    bpy.context.collection.objects.link(o)
    return o


def join(objs, name):
    """Joint plusieurs maillages en un seul objet 'name' (les groupes de sommets de meme nom fusionnent)."""
    for o in list(bpy.context.selected_objects):
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = name
    res.data.name = name
    res.select_set(False)
    return res


def count_triangles(objs=None):
    """Nombre de triangles des maillages ; tous les maillages de la scene si objs est None."""
    total = 0
    for o in (objs if objs is not None else [x for x in bpy.data.objects if x.type == 'MESH']):
        if o.type != 'MESH':
            continue
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
    return total


# --- Armature rigide ---------------------------------------------------------------------------

def make_armature(name, bones):
    """Cree l'armature. bones = liste de (nom, tete(x,y,z), queue(x,y,z), parent_ou_None). Coordonnees monde, repos."""
    arm_data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    made = {}
    for bname, head, tail, parent in bones:
        b = arm_data.edit_bones.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = made[parent]
        made[bname] = b
    bpy.ops.object.mode_set(mode='OBJECT')
    arm.select_set(False)
    for pb in arm.pose.bones:
        pb.rotation_mode = 'XYZ'
    return arm


def assign_part(obj, bone):
    """Pese TOUT l'objet a 100 % sur un seul os (liaison rigide). A faire AVANT join."""
    vg = obj.vertex_groups.new(name=bone)
    vg.add([v.index for v in obj.data.vertices], 1.0, 'REPLACE')


def bind(mesh, arm):
    """Rattache le maillage joint a l'armature (modificateur Armature, sans poids automatiques)."""
    mesh.parent = arm
    mod = mesh.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm


# --- Animation ---------------------------------------------------------------------------------

def new_action(arm, name):
    """Cree l'action 'name' (une par animation), la rend active sur l'armature, la retourne."""
    if arm.animation_data is None:
        arm.animation_data_create()
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    return act


def key_pose(arm, frame, pose):
    """Pose des cles a 'frame'. pose = {os: {"loc": (x,y,z), "rot": (rx,ry,rz en degres), "scale": (x,y,z)}}.
    ATTENTION : "loc" et "rot" sont dans les axes LOCAUX de l'os. Pour un os vertical (tete en bas, queue en haut,
    cree par make_armature) : monter = loc (0, +d, 0) (l'axe Y de l'os suit sa longueur), tourner autour de X monde
    = rot (a, 0, 0) ; rot (+a, 0, 0) envoie une partie pendante (-Z) vers +Y (l'arriere), (-a) vers -Y (l'avant).
    Une cle absente d'un os reste a sa valeur de repos (0 / 0 / 1). Un os absent de pose n'est pas cle."""
    for bname, v in pose.items():
        pb = arm.pose.bones[bname]
        pb.location = v.get("loc", (0, 0, 0))
        pb.rotation_euler = tuple(math.radians(a) for a in v.get("rot", (0, 0, 0)))
        pb.scale = v.get("scale", (1, 1, 1))
        pb.keyframe_insert("location", frame=frame)
        pb.keyframe_insert("rotation_euler", frame=frame)
        pb.keyframe_insert("scale", frame=frame)


def reset_pose(arm):
    """Remet tous les os a la pose de repos (evite les poses residuelles entre animations et dans les rendus)."""
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)


def finish_action(arm, name):
    """Pousse l'action active sur une piste NLA 'name' (c'est ce nom que Godot verra), puis vide l'action active."""
    ad = arm.animation_data
    act = ad.action
    if act is None:
        fail("finish_action(%s) : aucune action active" % name)
    start = int(act.frame_range[0])
    track = ad.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, start, act)
    strip.name = name
    ad.action = None
    reset_pose(arm)
    return track


def make_animation(arm, name, keys):
    """Une animation complete. keys = {image: pose} ; cree l'action, pose les cles, cree la piste NLA 'name'."""
    new_action(arm, name)
    for frame in sorted(keys):
        key_pose(arm, frame, keys[frame])
    bpy.context.scene.frame_end = max(bpy.context.scene.frame_end, max(keys))
    return finish_action(arm, name)


# --- Export ------------------------------------------------------------------------------------

def export_glb(rel_path, animated=False):
    """Exporte toute la scene en .glb (+Y haut ; pistes NLA si animated). rel_path relatif au depot.
    A appeler AVANT les rendus (qui ajoutent sol et lumiere)."""
    path = repo_path(rel_path)
    kwargs = dict(filepath=path, export_format='GLB', export_yup=True, use_selection=False,
                  export_apply=False, export_cameras=False, export_lights=False)
    if animated:
        kwargs.update(export_animations=True, export_animation_mode='NLA_TRACKS',
                      export_force_sampling=True, export_frame_step=1)
    else:
        kwargs.update(export_animations=False)
    bpy.ops.export_scene.gltf(**kwargs)
    if not os.path.isfile(path):
        fail("export .glb absent : " + rel_path)
    print("PI_EXPORT: %s (%d octets)" % (rel_path, os.path.getsize(path)))
    return path


# --- Rendus de controle ------------------------------------------------------------------------

def _scene_bounds():
    pts = []
    for o in bpy.data.objects:
        if o.type == 'MESH' and o.name != "pi_ground":
            pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    if not pts:
        fail("aucun maillage a cadrer")
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def _setup_render(size=512):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 16
    sc.render.resolution_x = size
    sc.render.resolution_y = size
    sc.render.image_settings.file_format = 'PNG'
    if sc.world is None:
        sc.world = bpy.data.worlds.new("pi_world")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.62, 0.68, 0.74, 1.0)
    bg.inputs["Strength"].default_value = 1.0
    lo, hi = _scene_bounds()
    for n in ("pi_sun", "pi_cam", "pi_ground"):
        old = bpy.data.objects.get(n)
        if old:
            bpy.data.objects.remove(old)
    ld = bpy.data.lights.new("pi_sun", 'SUN')
    ld.energy = 3.5
    sun = bpy.data.objects.new("pi_sun", ld)
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    bpy.context.collection.objects.link(sun)
    cd = bpy.data.cameras.new("pi_cam")
    cd.type = 'ORTHO'
    cam = bpy.data.objects.new("pi_cam", cd)
    bpy.context.collection.objects.link(cam)
    sc.camera = cam
    gs = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z) * 3.0
    bpy.ops.mesh.primitive_plane_add(size=gs, location=((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, -0.002))
    g = bpy.context.active_object
    g.name = "pi_ground"
    g.data.materials.append(material("tan"))
    return cam, lo, hi


def _aim(cam, lo, hi, direction):
    c = (lo + hi) / 2
    dim = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    d = Vector(direction).normalized()
    cam.location = c + d * (dim * 4.0 + 5.0)
    cam.data.ortho_scale = dim * 1.4
    cam.data.clip_end = 1000
    look = (c - cam.location).normalized()
    cam.rotation_euler = look.to_track_quat('-Z', 'Y').to_euler()


# direction = du modele vers la camera. L'avant du modele est -Y : la vue de face est a -Y.
VIEWS = {"front": (0, -1, 0.15), "side": (1, 0, 0.15), "threeq": (0.75, -0.75, 0.55)}


def render_views(category, name, views=("front", "side", "threeq")):
    """Rendus statiques .verify/renders/<category>/<name>_<vue>.png (512 px, Cycles CPU, 16 echantillons).
    A appeler APRES export_glb. Retourne la liste des chemins."""
    cam, lo, hi = _setup_render()
    for o in bpy.data.objects:
        if o.type == 'ARMATURE' and o.animation_data:
            for t in o.animation_data.nla_tracks:
                t.mute = True  # vues statiques : pose de repos
    out = []
    for v in views:
        _aim(cam, lo, hi, VIEWS[v])
        p = repo_path(".verify/renders/%s/%s_%s.png" % (category, name, v))
        bpy.context.scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        out.append(p)
        print("PI_RENDER: " + os.path.relpath(p, REPO_ROOT).replace("\\", "/"))
    return out


def render_animation_frames(category, name, anim, frames, view="side"):
    """Images d'une animation : .verify/renders/<category>/<name>_<anim>_f<image>.png.
    Joue la piste NLA 'anim' seule. A appeler APRES export_glb."""
    arm = next((o for o in bpy.data.objects if o.type == 'ARMATURE'), None)
    if arm is None or arm.animation_data is None:
        fail("render_animation_frames : pas d'armature animee")
    for t in arm.animation_data.nla_tracks:
        t.mute = (t.name != anim)
    cam, lo, hi = _setup_render()
    out = []
    sc = bpy.context.scene
    for f in frames:
        reset_pose(arm)  # les os non animes par cette piste restent au repos
        sc.frame_set(f)
        bpy.context.view_layer.update()
        _aim(cam, lo, hi, VIEWS[view])
        p = repo_path(".verify/renders/%s/%s_%s_f%d.png" % (category, name, anim, f))
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        out.append(p)
        print("PI_RENDER: " + os.path.relpath(p, REPO_ROOT).replace("\\", "/"))
    for t in arm.animation_data.nla_tracks:
        t.mute = False
    return out
