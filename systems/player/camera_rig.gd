# Rôle : caméra 3e personne par-dessus l'épaule droite (SpringArm3D + Camera3D), active pour le joueur local seulement — ARCHI §8.
# Le pivot est à hauteur des yeux ; la caméra est décalée vers la droite (épaule) puis reculée : le joueur est à gauche
# de l'écran et le réticule, au centre, reste libre. Le décalage latéral est raccourci par un rayon contre le décor, le
# recul par le SpringArm3D (sphère) : la caméra ne traverse ni mur ni bâtiment.
# Rayon de visée = rayon du centre de l'écran (origine = caméra, direction = avant de la caméra).
# Réglages lus (Settings, à l'activation et à chaud) : fov, mouse_sensitivity (multiplicateur de l'export), invert_y.
# Exécution : client (inerte tant que activate() n'a pas été appelé, donc inerte pour les joueurs distants et sur le serveur).
class_name CameraRig
extends Node3D

@export var mouse_sensitivity: float = 0.003      # radians par pixel
@export var pitch_min_deg: float = -70.0
@export var pitch_max_deg: float = 60.0
@export var shoulder_offset: float = 0.85         # m vers la droite du pivot (épaule libre)
@export var shoulder_height: float = 0.15         # m au-dessus du pivot
@export var collision_margin: float = 0.25        # m gardés entre la caméra et le décor

var yaw: float = 0.0                              # radians, autour de Y ; 0 = regarde vers -Z
var pitch: float = 0.0                            # radians ; négatif = regarde vers le bas

var _active: bool = false
var _look_blocked: bool = false
var _ui_blocking: bool = false
var _offset: Vector3 = Vector3.ZERO               # position locale du rig dans le joueur (hauteur des yeux)
var _follow: Node3D
var _excluded: Array[RID] = []
var _sensitivity_scale: float = 1.0               # réglage « mouse_sensitivity » (1.0 = export tel quel)
var _invert_y: bool = false

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D


func _exit_tree() -> void:
	if Settings.value_changed.is_connected(_on_setting_changed):
		Settings.value_changed.disconnect(_on_setting_changed)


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
	_excluded.clear()
	if _follow is CollisionObject3D:
		_excluded.append((_follow as CollisionObject3D).get_rid())
		_arm.add_excluded_object((_follow as CollisionObject3D).get_rid())
	_camera.make_current()
	_ui_blocking = Events.is_ui_blocking()
	if not Events.ui_blocking_changed.is_connected(_on_ui_blocking_changed):
		Events.ui_blocking_changed.connect(_on_ui_blocking_changed)
	for key: StringName in [&"fov", &"mouse_sensitivity", &"invert_y"]:
		_apply_setting(key)
	if not Settings.value_changed.is_connected(_on_setting_changed):
		Settings.value_changed.connect(_on_setting_changed)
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


## Rayon du réticule (centre de l'écran) : origine = position de la caméra, direction normalisée = avant de la caméra.
## Le rig est d'abord recalé sur yaw / pitch courants : le rayon correspond toujours à l'image affichée.
func get_aim_ray() -> Dictionary:
	if _active and is_inside_tree():
		_apply_transform()
	var basis_cam := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var dir := (-basis_cam.z).normalized()
	var origin := _camera.global_position if _camera.is_inside_tree() else global_position
	return {"origin": origin, "dir": dir}


## Base de lacet seul (sans inclinaison), pour le déplacement relatif à la caméra.
func get_yaw_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


## Caméra du rig (tests, projection du réticule).
func get_camera() -> Camera3D:
	return _camera


func _process(_delta: float) -> void:
	_apply_transform()


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _look_blocked or _ui_blocking:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_by((event as InputEventMouseMotion).relative)


## Tourne la caméra d'un mouvement de souris (pixels), sensibilité et inversion du réglage comprises.
func look_by(relative: Vector2) -> void:
	var k := mouse_sensitivity * _sensitivity_scale
	yaw = wrapf(yaw - relative.x * k, -PI, PI)
	pitch = clampf(pitch - relative.y * k * (-1.0 if _invert_y else 1.0),
			deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))


func _apply_transform() -> void:
	if _follow == null:
		return
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var pivot := _follow.global_position + _offset
	global_transform = Transform3D(b, pivot)
	_arm.position = Vector3(_free_shoulder(pivot, b), shoulder_height, 0.0)


## Décalage latéral (m) disponible entre le pivot et l'épaule, raccourci si un décor est sur le côté.
func _free_shoulder(pivot: Vector3, b: Basis) -> float:
	if not _active or not is_inside_tree():
		return shoulder_offset
	var target := pivot + b * Vector3(shoulder_offset, shoulder_height, 0.0)
	var q := PhysicsRayQueryParameters3D.create(pivot, target, _arm.collision_mask, _excluded)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return shoulder_offset
	var free := pivot.distance_to(hit["position"]) - collision_margin
	return clampf(free, 0.0, shoulder_offset)


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	_apply_setting(key)


func _apply_setting(key: StringName) -> void:
	match key:
		&"fov":
			_camera.fov = Settings.get_value(key)
		&"mouse_sensitivity":
			_sensitivity_scale = Settings.get_value(key)
		&"invert_y":
			_invert_y = Settings.get_value(key)


func _on_ui_blocking_changed(blocking: bool) -> void:
	_ui_blocking = blocking
	_update_mouse_mode()


func _update_mouse_mode() -> void:
	if not _active:
		return
	var captured := not _ui_blocking and not _look_blocked
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
