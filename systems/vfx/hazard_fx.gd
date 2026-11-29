# Rôle : habille un danger tombant (rocher) — repère au sol dès l'apparition, matérialisation, poussière et anneau à l'atterrissage — ARCHI §11.2.
# Exécution : les deux (local à chaque pair, sans effet sur le jeu). Enfant d'une scène FallingHazard ; anime son nœud frère « Visual ».
# Sur un serveur sans affichage (Vfx.has_display() faux), ne crée aucun nœud.
class_name HazardFx
extends Node3D

const GROUND_RAY_M := 300.0          # portée du rayon vers le bas qui trouve le sol
const MARKER_LIFT_M := 0.02          # repère légèrement au-dessus du sol (pas de scintillement)
const LAND_TOLERANCE_M := 0.15       # rocher à moins de cette hauteur du sol = posé
const STALL_NEAR_S := 0.12           # immobile ce temps près du sol (ou sans sol connu) = posé
const STALL_ANY_S := 0.3             # immobile ce temps après être tombé, n'importe où (posé sur un monstre) = posé
const NEAR_GROUND_M := 0.6

@export var marker_scene: PackedScene       # repère au sol sous le point de chute, pendant l'attente et la chute
@export var appear_s: float = 0.3           # matérialisation : échelle 0 → 1
@export var impact_scene: PackedScene       # poussière et secousse à l'atterrissage
@export var marker_radius: float = 1.5      # taille du repère si le danger ne publie pas son rayon d'impact

var _hazard: Node3D
var _visual: Node3D
var _tree: SceneTree
var _marker: Node3D
var _impact_radius: float = 0.0
var _has_ground: bool = false
var _ground_y: float = 0.0
var _ground_normal: Vector3 = Vector3.UP
var _last_y: float = 0.0
var _falling: bool = false
var _stall_s: float = 0.0
var _landed: bool = false


func _ready() -> void:
	set_process(false)
	if not Vfx.has_display():
		return
	_hazard = get_parent() as Node3D
	if _hazard == null:
		push_error("HazardFx : le parent doit être un Node3D (scène FallingHazard)")
		return
	_tree = get_tree()
	_visual = _hazard.get_node_or_null("Visual") as Node3D
	if _visual == null:
		push_warning("HazardFx : nœud frère « Visual » absent dans %s ; pas de matérialisation" % _hazard.name)
	var published: Variant = _hazard.get(&"_impact_radius")   # rayon d'impact de la carte, posé par net_setup
	_impact_radius = float(published) if published != null else 0.0
	if _impact_radius <= 0.0:
		push_warning("HazardFx : rayon d'impact de %s inconnu, repère de %.1f m" % [_hazard.name, marker_radius])
		_impact_radius = marker_radius
	if _visual != null and appear_s > 0.0:
		_visual.scale = Vector3.ZERO
		create_tween().tween_property(_visual, "scale", Vector3.ONE, appear_s) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_find_ground()
	_last_y = _hazard.global_position.y
	_hazard.tree_exiting.connect(_remove_marker)
	set_process(true)


func _process(delta: float) -> void:
	if _landed:
		return
	var y := _hazard.global_position.y
	if y < _last_y - 0.001:
		_falling = true
		_stall_s = 0.0
	elif _falling:
		_stall_s += delta
	_last_y = y
	if not _falling:
		return
	var near := not _has_ground or y - _ground_y <= NEAR_GROUND_M
	if (_has_ground and y - _ground_y <= LAND_TOLERANCE_M) \
			or (near and _stall_s >= STALL_NEAR_S) or _stall_s >= STALL_ANY_S:
		_land()


## Rayon vers le bas depuis le danger : le repère se pose sur ce sol, à la verticale du rocher.
func _find_ground() -> void:
	var from := _hazard.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * GROUND_RAY_M, Layers.WORLD)
	var res := _hazard.get_world_3d().direct_space_state.intersect_ray(q)
	if res.is_empty():
		push_warning("HazardFx : aucun sol sous %s à %.1f m, pas de repère" % [_hazard.name, GROUND_RAY_M])
		return
	_has_ground = true
	var pos: Vector3 = res["position"]
	_ground_y = pos.y
	_ground_normal = res["normal"]
	if marker_scene == null:
		return
	_marker = marker_scene.instantiate() as Node3D
	if _marker == null:
		push_error("HazardFx : le repère %s n'a pas de racine Node3D" % marker_scene.resource_path)
		return
	var marker_fx := _marker as OneShotFx
	if marker_fx != null:
		marker_fx.radius = _impact_radius
	Vfx.attach(_tree, _marker, Transform3D(Basis.IDENTITY, pos + Vector3.UP * MARKER_LIFT_M))


func _land() -> void:
	_landed = true
	set_process(false)
	_remove_marker()
	if impact_scene == null:
		return
	var pos := _hazard.global_position
	if _has_ground:
		pos.y = _ground_y
	Vfx.play(_tree, impact_scene, Transform3D(Basis.IDENTITY, pos), _impact_radius)


func _remove_marker() -> void:
	if is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null
