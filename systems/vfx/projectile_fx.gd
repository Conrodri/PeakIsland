# Rôle : habille un projectile — départ, rotation en vol, ouverture, traînée, lueur, impact là où il disparaît — ARCHI §11.2.
# Exécution : les deux (local à chaque pair, sans effet sur le jeu). Enfant d'une scène de projectile ; anime son nœud frère « Visual ».
# Sur un serveur sans affichage (Vfx.has_display() faux), ne crée aucun nœud et ne connecte rien.
class_name ProjectileFx
extends Node3D

@export var spin_deg_s: Vector3 = Vector3.ZERO     # rotation en vol
@export var face_motion: bool = false               # le visuel présente son axe Z (face du filet) dans le sens du déplacement
@export var grow_from: float = 1.0                  # échelle de départ → 1 (filet qui s'ouvre : 0,2)
@export var grow_s: float = 0.0
@export var trail: bool = false                     # traînée (ruban qui s'efface)
@export var cast_scene: PackedScene                 # joué une fois au point de départ
@export var impact_scene: PackedScene               # joué une fois là où le projectile disparaît
@export var impact_radius: float = 0.0              # > 0 : l'effet d'impact est mis à cette taille (explosion)
@export_group("Traînée et lueur")
@export var trail_color: Color = Color(1.0, 0.5, 0.12, 0.9)
@export var trail_size: float = 0.12                # demi-largeur du ruban à la tête
@export var trail_s: float = 0.35                   # durée de vie d'un point de la traînée
@export var glow_energy: float = 0.0                # > 0 : lumière ponctuelle qui suit le projectile
@export var glow_color: Color = Color(1.0, 0.55, 0.2)
@export var glow_range: float = 4.0

const MIN_POINT_GAP_M := 0.02
const MIN_FACE_STEP_M := 0.001

var _proj: Node3D
var _visual: Node3D
var _tree: SceneTree
var _center: Vector3 = Vector3.ZERO      # centre du visuel dans le repère du projectile
var _scale: float = 1.0
var _spin: Vector3 = Vector3.ZERO        # radians cumulés
var _face: Basis = Basis.IDENTITY
var _last_pos: Vector3 = Vector3.ZERO
var _clock: float = 0.0
var _points: Array[Vector3] = []
var _times: Array[float] = []
var _ribbon: ImmediateMesh


func _ready() -> void:
	set_process(false)
	if not Vfx.has_display():
		return
	_proj = get_parent() as Node3D
	if _proj == null:
		push_error("ProjectileFx : le parent doit être un Node3D (scène de projectile)")
		return
	_tree = get_tree()
	_visual = _proj.get_node_or_null("Visual") as Node3D
	if _visual == null:
		push_warning("ProjectileFx : nœud frère « Visual » absent dans %s ; ni rotation ni ouverture" % _proj.name)
	_center = _visual_center()
	_last_pos = _proj.global_position
	if trail:
		_make_ribbon()
	if glow_energy > 0.0:
		_make_glow()
	if _visual != null and grow_s > 0.0 and not is_equal_approx(grow_from, 1.0):
		_scale = grow_from
		_apply_visual()
		create_tween().tween_method(_set_scale, grow_from, 1.0, grow_s) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if cast_scene != null:
		Vfx.play(_tree, cast_scene, Transform3D(Basis.IDENTITY, _proj.to_global(_center)))
	_proj.tree_exiting.connect(_on_projectile_exiting)
	set_process(true)


func _process(delta: float) -> void:
	_clock += delta
	var pos := _proj.global_position
	if face_motion and pos.distance_to(_last_pos) > MIN_FACE_STEP_M:
		_face = Basis.looking_at((pos - _last_pos).normalized(), Vector3.UP)
	_last_pos = pos
	if _visual != null:
		_spin += Vector3(deg_to_rad(spin_deg_s.x), deg_to_rad(spin_deg_s.y), deg_to_rad(spin_deg_s.z)) * delta
		_apply_visual()
	if _ribbon != null:
		_update_ribbon(pos + _proj.global_basis * _center)


func _set_scale(s: float) -> void:
	_scale = s
	_apply_visual()


func _apply_visual() -> void:
	_visual.basis = (_face * Basis.from_euler(_spin)).scaled(Vector3.ONE * _scale)


## Le projectile quitte l'arbre : l'effet d'impact naît à sa dernière position, sous le monde.
func _on_projectile_exiting() -> void:
	if impact_scene == null or _tree == null or not is_instance_valid(_proj):
		return
	var basis := Basis.IDENTITY      # gerbes et explosions restent d'aplomb ; seul un visuel orienté (filet) donne son orientation
	if face_motion and _visual != null:
		basis = (_proj.global_basis * _visual.basis).orthonormalized()   # le visuel a déjà quitté l'arbre : base locale
	Vfx.play(_tree, impact_scene, Transform3D(basis, _proj.global_position), impact_radius)


## Centre du visuel dans le repère du projectile (la boule de feu est posée au-dessus de son origine).
func _visual_center() -> Vector3:
	if _visual == null:
		return Vector3.ZERO
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in _visual.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var b: AABB = _visual.transform * (mi.transform * mi.mesh.get_aabb())
		box = b if first else box.merge(b)
		first = false
	return box.get_center() if not first else Vector3.ZERO


func _make_ribbon() -> void:
	_ribbon = ImmediateMesh.new()
	var mat := Vfx.glow_material(trail_color, 3.0, true)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon
	mi.material_override = mat
	mi.top_level = true          # points en coordonnées du monde
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Ruban de deux bandes croisées, de la queue (transparente, étroite) à la tête (opaque, large).
func _update_ribbon(head: Vector3) -> void:
	if _points.is_empty() or head.distance_to(_points[_points.size() - 1]) > MIN_POINT_GAP_M:
		_points.append(head)
		_times.append(_clock)
	while not _times.is_empty() and _clock - _times[0] > trail_s:
		_points.remove_at(0)
		_times.remove_at(0)
	_ribbon.clear_surfaces()
	if _points.size() < 2:
		return
	var tail := _points[0]
	var dir := head - tail
	if dir.length() < 0.0001:
		return
	dir = dir.normalized()
	var side_a := dir.cross(Vector3.UP)
	if side_a.length() < 0.01:
		side_a = dir.cross(Vector3.RIGHT)
	side_a = side_a.normalized()
	var side_b := dir.cross(side_a).normalized()
	for side: Vector3 in [side_a, side_b]:
		_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _points.size():
			var life := clampf(1.0 - (_clock - _times[i]) / trail_s, 0.0, 1.0)
			var c := Color(trail_color.r, trail_color.g, trail_color.b, trail_color.a * life)
			var p := _points[i] if i < _points.size() - 1 else head
			_ribbon.surface_set_color(c)
			_ribbon.surface_add_vertex(p + side * trail_size * life)
			_ribbon.surface_set_color(c)
			_ribbon.surface_add_vertex(p - side * trail_size * life)
		_ribbon.surface_end()


func _make_glow() -> void:
	var light := OmniLight3D.new()
	light.position = _center
	light.light_color = glow_color
	light.light_energy = glow_energy
	light.omni_range = glow_range
	add_child(light)
