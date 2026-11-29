# Rôle : danger qui apparaît immobile, tombe après delay_s et blesse à l'impact (rocher) — ARCHI §11.
# Exécution : simulation SERVEUR ; position synchronisée aux clients (MultiplayerSynchronizer de la scène).
class_name FallingHazard
extends Node3D

const DEFAULT_GRAVITY := 25.0
const DEFAULT_IMPACT_RADIUS_M := 1.5
const DEFAULT_LINGER_S := 3.0          # temps pendant lequel le rocher reste posé avant de disparaître
const MAX_FALL_S := 10.0               # filet de sécurité : un rocher qui ne touche rien disparaît
const MAX_IMPACT_HITS := 64

enum Phase { WAITING, FALLING, LANDED }

var _delay_s: float = 0.5
var _damage: float = 0.0
var _tags: Array[StringName] = []
var _peer: int = 0
var _card: StringName = &""
var _gravity: float = DEFAULT_GRAVITY
var _impact_radius: float = DEFAULT_IMPACT_RADIUS_M
var _linger_s: float = DEFAULT_LINGER_S
var _phase: Phase = Phase.WAITING
var _timer: float = 0.0
var _fall_speed: float = 0.0


## params : {"delay_s": float, "damage": float, "tags": Array, "peer": int, "card": StringName}
## Facultatifs : "gravity", "radius" (rayon d'impact), "linger_s" (durée posé).
func net_setup(params: Dictionary) -> void:
	_delay_s = float(params.get("delay_s", 0.5))
	_damage = float(params.get("damage", 0.0))
	_tags.clear()
	for t: Variant in params.get("tags", []):
		_tags.append(StringName(str(t)))
	_peer = int(params.get("peer", 0))
	_card = StringName(str(params.get("card", "")))
	_gravity = float(params.get("gravity", DEFAULT_GRAVITY))
	_impact_radius = float(params.get("radius", DEFAULT_IMPACT_RADIUS_M))
	_linger_s = float(params.get("linger_s", DEFAULT_LINGER_S))
	if not params.has("delay_s"):
		push_error("FallingHazard.net_setup : delay_s absent (carte %s)" % _card)


func _ready() -> void:
	set_physics_process(Net.is_server())


func _physics_process(delta: float) -> void:
	_timer += delta
	match _phase:
		Phase.WAITING:
			if _timer >= _delay_s:
				_phase = Phase.FALLING
				_timer = 0.0
		Phase.FALLING:
			_fall(delta)
		Phase.LANDED:
			if _timer >= _linger_s:
				_despawn()


func _fall(delta: float) -> void:
	if _timer > MAX_FALL_S:
		push_warning("FallingHazard : aucune surface touchée en %s s, disparition (carte %s)" % [MAX_FALL_S, _card])
		_despawn()
		return
	_fall_speed += _gravity * delta
	var from := global_position
	var to := from + Vector3.DOWN * _fall_speed * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.HURTBOX)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	if res.is_empty():
		global_position = to
		return
	global_position = res["position"]
	_land()


## Impact : une zone par entité touchée (la plus proche du point d'impact).
func _land() -> void:
	_phase = Phase.LANDED
	_timer = 0.0
	var center := global_position
	var shape := SphereShape3D.new()
	shape.radius = _impact_radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var best: Dictionary = {}    # entité (Node) → Hurtbox la plus proche
	for r: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, MAX_IMPACT_HITS):
		var hb := r["collider"] as Hurtbox
		if hb == null:
			continue
		var entity := hb.get_entity()
		if entity == null:
			continue
		var cur := best.get(entity) as Hurtbox
		if cur == null or hb.global_position.distance_to(center) < cur.global_position.distance_to(center):
			best[entity] = hb
	for entity: Node in best:
		var info := DamageInfo.new()
		info.amount = _damage
		info.tags = _tags.duplicate()
		info.source_peer = _peer
		info.source_card = _card
		info.position = center
		(best[entity] as Hurtbox).receive_hit(info)


func _despawn() -> void:
	set_physics_process(false)
	# Créé par Game.spawn_entity (cas réel) → disparition répliquée ; sinon (tests, instanciation directe) → libération locale.
	if has_meta(Game.NET_ID_META):
		Game.despawn_entity(self)
	else:
		queue_free()
