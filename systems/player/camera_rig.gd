# Rôle : caméra 3e personne à bras ressort (SpringArm3D + Camera3D), active pour le joueur local seulement — ARCHI §8.
# Exécution : client (inerte tant que activate() n'a pas été appelé, donc inerte pour les joueurs distants et sur le serveur).
class_name CameraRig
extends Node3D

@export var mouse_sensitivity: float = 0.003      # radians par pixel
@export var pitch_min_deg: float = -70.0
@export var pitch_max_deg: float = 60.0

var yaw: float = 0.0                              # radians, autour de Y ; 0 = regarde vers -Z
var pitch: float = 0.0                            # radians ; négatif = regarde vers le bas

var _active: bool = false
var _look_blocked: bool = false
var _ui_blocking: bool = false
var _offset: Vector3 = Vector3.ZERO               # position locale du rig dans le joueur (hauteur des épaules)
var _follow: Node3D

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	_offset = position
	_follow = get_parent() as Node3D
	set_process(false)
	set_process_unhandled_input(false)


## Hauteur des yeux au-dessus du joueur : locale et fixe, lue avant que le rig ne devienne top_level
## (après quoi `position` est une position MONDE).
func get_eye_height() -> float:
	return _offset.y


## Active la caméra (joueur local) : souris capturée, caméra courante, suivi du joueur.
func activate() -> void:
	if _active:
		return
	if _follow == null:
		push_error("CameraRig.activate : le parent n'est pas un Node3D")
		return
	_active = true
	top_level = true
	if _follow is CollisionObject3D:
		_arm.add_excluded_object((_follow as CollisionObject3D).get_rid())
	_camera.make_current()
	_ui_blocking = Events.is_ui_blocking()
	if not Events.ui_blocking_changed.is_connected(_on_ui_blocking_changed):
		Events.ui_blocking_changed.connect(_on_ui_blocking_changed)
	_apply_transform()
	set_process(true)
	set_process_unhandled_input(true)
	_update_mouse_mode()


func is_active() -> bool:
	return _active


## Coupe la rotation de la caméra à la souris (mort, entrées bloquées par le jeu).
func set_look_blocked(blocked: bool) -> void:
	_look_blocked = blocked
	_update_mouse_mode()


## Rayon caméra : origine = position de la caméra, direction normalisée (vers l'avant de la caméra).
func get_aim_ray() -> Dictionary:
	var basis_cam := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var dir := (-basis_cam.z).normalized()
	var origin := _camera.global_position if _camera.is_inside_tree() else global_position
	return {"origin": origin, "dir": dir}


## Base de lacet seul (sans inclinaison), pour le déplacement relatif à la caméra.
func get_yaw_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func _process(_delta: float) -> void:
	_apply_transform()


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _look_blocked or _ui_blocking:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		yaw = wrapf(yaw - motion.relative.x * mouse_sensitivity, -PI, PI)
		pitch = clampf(pitch - motion.relative.y * mouse_sensitivity,
				deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))


func _apply_transform() -> void:
	if _follow == null:
		return
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), _follow.global_position + _offset)


func _on_ui_blocking_changed(blocking: bool) -> void:
	_ui_blocking = blocking
	_update_mouse_mode()


func _update_mouse_mode() -> void:
	if not _active:
		return
	var captured := not _ui_blocking and not _look_blocked
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
