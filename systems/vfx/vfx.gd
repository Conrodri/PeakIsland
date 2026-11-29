# Rôle : utilitaires partagés des effets visuels (affichage disponible ?, pose d'un effet sous le monde, matériaux) — ARCHI §11.2.
# Exécution : les deux (local à chaque pair, aucun effet sur le jeu). Sur un serveur sans affichage, rien n'est créé.
class_name Vfx
extends RefCounted

## Les tests (headless) forcent l'affichage des effets pour les vérifier ; toujours remis à false après.
static var force_display: bool = false


## Faux sur un serveur sans affichage : les effets ne créent alors aucun nœud.
static func has_display() -> bool:
	return force_display or DisplayServer.get_name() != "headless"


## Racine où poser les effets : la scène courante (le monde), à défaut la racine de l'arbre.
static func world_root(tree: SceneTree) -> Node:
	return tree.current_scene if tree.current_scene != null else tree.root


## Joue une scène d'effet ponctuel à `xform`, sous le monde (jamais sous le projectile qui disparaît).
## `radius` > 0 : taille de l'effet (explosion). Ajout différé : l'appelant peut être en train de quitter l'arbre.
static func play(tree: SceneTree, scene: PackedScene, xform: Transform3D, radius: float = 0.0) -> void:
	if scene == null or tree == null:
		return
	var fx := scene.instantiate() as Node3D
	if fx == null:
		push_error("Vfx.play : la scène %s n'a pas de racine Node3D" % scene.resource_path)
		return
	var one_shot := fx as OneShotFx
	if one_shot != null:
		one_shot.radius = radius
	elif radius > 0.0:
		push_warning("Vfx.play : %s n'est pas un OneShotFx, rayon %.2f ignoré" % [scene.resource_path, radius])
	attach(tree, fx, xform)


## Ajoute `fx` sous le monde à `xform` au prochain repos ; libère `fx` si le monde a disparu entre-temps.
static func attach(tree: SceneTree, fx: Node3D, xform: Transform3D) -> void:
	_attach_now.bind(world_root(tree), fx, xform).call_deferred()


static func _attach_now(parent: Node, fx: Node3D, xform: Transform3D) -> void:
	if not is_instance_valid(fx):
		return
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		fx.free()
		return
	var parent_3d := parent as Node3D
	fx.transform = (parent_3d.global_transform.affine_inverse() * xform) if parent_3d != null else xform   # avant add_child : l'effet naît à sa place
	parent.add_child(fx)


## Matériau lumineux sans ombrage ; particules en couleur de sommet (fondu par color_ramp) si `vertex_color`.
static func glow_material(color: Color, energy: float = 2.0, vertex_color: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, color.a) if vertex_color else color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.vertex_color_use_as_albedo = vertex_color
	return m


## Dégradé couleur → même couleur transparente (fondu des particules).
static func fade_ramp(color: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, 0.0)])
	return g


## Courbe d'échelle 1 → 0 (les particules rétrécissent).
static func shrink_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	return c
