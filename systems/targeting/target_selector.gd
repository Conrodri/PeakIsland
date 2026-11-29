# Rôle : ciblage du joueur local (état local du client, validé par le serveur à chaque demande) — ARCHI §11.1.
# Exécution : CLIENT, actif chez le propriétaire. Aucune RPC : la cible voyage dans les demandes des autres systèmes.
class_name TargetSelector
extends Node

const RANGE_M := 30.0
const FOV_DEG := 120.0                         # cône centré sur la direction de la caméra
const LOSE_RANGE_FACTOR := 1.5                 # cible perdue au-delà de RANGE_M × ce facteur
const RING_NAME := &"TargetRing"

signal target_changed(target: Monster)         # null = plus de cible ; relayé par Events.target_changed

var _target: Monster
var _monsters: Array[Monster] = []             # tous les monstres de l'arbre (suivis par node_added)
var _ui_blocked: bool = false
var _ring: MeshInstance3D


func _ready() -> void:
	_scan(get_tree().root)
	get_tree().node_added.connect(_on_node_added)
	_ui_blocked = Events.is_ui_blocking()
	Events.ui_blocking_changed.connect(_on_ui_blocking_changed)


func _exit_tree() -> void:
	_drop_target_links()
	if get_tree() != null and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


## null si aucune.
func get_target() -> Monster:
	if _target != null and not is_instance_valid(_target):
		_target = null
	return _target


## 0 si aucune. Identifiant attribué par Game.spawn_entity (Game.net_id_of), pas Monster.net_id.
func get_target_net_id() -> int:
	var t := get_target()
	return Game.net_id_of(t) if t != null else 0


## Tab (+1) / Maj+Tab (-1).
func select_next(step: int = 1) -> void:
	var list := get_candidates()
	if list.is_empty():
		return
	var idx := list.find(get_target())
	if idx < 0:
		select(list[0] if step >= 0 else list[list.size() - 1])
		return
	select(list[posmod(idx + step, list.size())])


func select(monster: Monster) -> void:
	if monster == null:
		clear()
		return
	if not is_instance_valid(monster) or not monster.is_inside_tree():
		push_warning("TargetSelector.select : monstre invalide ou hors de l'arbre")
		return
	if monster == get_target():
		return
	_drop_target_links()
	_target = monster
	if monster.health != null:
		monster.health.died.connect(_on_target_died)
	monster.tree_exiting.connect(_on_target_exiting)
	_show_ring(monster)
	_emit_changed(monster)


## target_pick : monstre sous le réticule ou sous le curseur (curseur libre).
func pick_under_aim() -> void:
	var ray := _pick_ray()
	if ray.is_empty():
		return
	var origin: Vector3 = ray["origin"]
	var space := _space_state()
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(origin, origin + (ray["dir"] as Vector3) * RANGE_M)
	query.collision_mask = Layers.WORLD | Layers.MONSTER | Layers.HURTBOX
	query.collide_with_areas = true
	var parent := get_parent()
	if parent is CollisionObject3D:
		query.exclude = [(parent as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var monster := _monster_of(hit["collider"] as Node)
	if monster != null and not _is_dead(monster):
		select(monster)


func clear() -> void:
	if get_target() == null:
		_target = null
		return
	_drop_target_links()
	_target = null
	_emit_changed(null)


## Monstres vivants à portée dans le cône de la caméra : ceux qui visent le joueur local d'abord, puis par distance.
func get_candidates() -> Array[Monster]:
	var out: Array[Monster] = []
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return out
	var cam_pos := cam.global_position
	var forward := -cam.global_basis.z
	var origin := _origin(cam)
	var cos_half := cos(deg_to_rad(FOV_DEG * 0.5))
	var keyed: Array[Dictionary] = []
	var me := Net.local_id()
	for m in _monsters:
		if not is_instance_valid(m) or not m.is_inside_tree() or _is_dead(m):
			continue
		var p := m.get_aim_point()
		var dist := origin.distance_to(p)
		if dist > RANGE_M:
			continue
		var to := p - cam_pos
		if to.length_squared() > 0.0001 and forward.dot(to.normalized()) < cos_half:
			continue
		keyed.append({"m": m, "mine": 0 if m.target_peer == me else 1, "d": dist})
	keyed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["mine"] != b["mine"]:
			return a["mine"] < b["mine"]
		return a["d"] < b["d"])
	for k in keyed:
		out.append(k["m"])
	return out


func _process(_delta: float) -> void:
	var t := get_target()
	if t == null or not _is_active():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _is_dead(t) or _origin(cam).distance_to(t.get_aim_point()) > RANGE_M * LOSE_RANGE_FACTOR:
		clear()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_active():
		return
	if _ui_blocked:
		# Curseur libre (un panneau bloque, Events.is_ui_blocking) : clic gauche sur un monstre = le cibler, si un
		# panneau n'a pas pris le clic. Le mode de la souris n'est pas consulté : CameraRig le dérive de ce même état.
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				pick_under_aim()
				get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"target_prev", false, true):
		select_next(-1)
	elif event.is_action_pressed(&"target_next", false, true):
		select_next(1)
	elif event.is_action_pressed(&"target_pick", false, true):
		pick_under_aim()
	else:
		return
	get_viewport().set_input_as_handled()


# --- Interne -------------------------------------------------------------------------------------

## Vrai chez le propriétaire (ou hors d'un Player, ex. tests).
func _is_active() -> bool:
	var parent := get_parent()
	if parent is Player:
		return (parent as Player).is_local()
	return true


func _origin(cam: Camera3D) -> Vector3:
	var parent := get_parent()
	if parent is Node3D and parent.is_inside_tree():
		return (parent as Node3D).global_position
	return cam.global_position


func _is_dead(m: Monster) -> bool:
	return m.health != null and m.health.is_dead()


func _scan(node: Node) -> void:
	if node is Monster:
		_track(node as Monster)
	for child in node.get_children():
		_scan(child)


func _on_node_added(node: Node) -> void:
	if node is Monster:
		_track(node as Monster)


func _track(m: Monster) -> void:
	if _monsters.has(m):
		return
	_monsters.append(m)
	m.tree_exiting.connect(_untrack.bind(m), CONNECT_ONE_SHOT)


func _untrack(m: Monster) -> void:
	_monsters.erase(m)


func _on_ui_blocking_changed(blocking: bool) -> void:
	_ui_blocked = blocking


func _on_target_died(_info: DamageInfo) -> void:
	clear()


func _on_target_exiting() -> void:
	clear()


func _emit_changed(monster: Monster) -> void:
	target_changed.emit(monster)
	Events.target_changed.emit(monster)


func _drop_target_links() -> void:
	_hide_ring()
	var t := _target
	if t == null or not is_instance_valid(t):
		return
	if t.health != null and t.health.died.is_connected(_on_target_died):
		t.health.died.disconnect(_on_target_died)
	if t.tree_exiting.is_connected(_on_target_exiting):
		t.tree_exiting.disconnect(_on_target_exiting)


func _space_state() -> PhysicsDirectSpaceState3D:
	var parent := get_parent()
	var world: World3D = (parent as Node3D).get_world_3d() if parent is Node3D else get_viewport().find_world_3d()
	return world.direct_space_state if world != null else null


## Rayon de visée : réticule (Player.get_aim ou centre de la caméra) ou, en curseur libre, position du curseur.
func _pick_ray() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		push_warning("TargetSelector.pick_under_aim : aucune caméra active")
		return {}
	if _ui_blocked or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var mp := get_viewport().get_mouse_position()
		return {"origin": cam.project_ray_origin(mp), "dir": cam.project_ray_normal(mp)}
	var parent := get_parent()
	if parent is Player:
		var aim: Dictionary = (parent as Player).get_aim()
		if aim.has("origin") and aim.has("dir"):
			return aim
	var center := get_viewport().get_visible_rect().size * 0.5
	return {"origin": cam.project_ray_origin(center), "dir": cam.project_ray_normal(center)}


func _monster_of(node: Node) -> Monster:
	var n := node
	while n != null:
		if n is Monster:
			return n as Monster
		n = n.get_parent()
	return null


## Anneau au sol sous la cible : local au joueur (n'existe que chez le propriétaire), aucune scène de monstre modifiée.
func _show_ring(monster: Monster) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.25, 0.15)
	torus.material = mat
	_ring = MeshInstance3D.new()
	_ring.name = RING_NAME
	_ring.mesh = torus
	_ring.scale = Vector3(1.0, 0.05, 1.0)
	_ring.position = Vector3(0.0, 0.05, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	monster.add_child(_ring)


func _hide_ring() -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
