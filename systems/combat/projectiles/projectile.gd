# Rôle : projectile simulé par le serveur, balayage par rayon à chaque pas physique (caillou, boule de feu) — ARCHI §11, §11.1.
# Exécution : simulation SERVEUR ; position synchronisée aux clients (MultiplayerSynchronizer de la scène).
class_name Projectile
extends Node3D

const DEFAULT_LIFE_S := 5.0
const MAX_SWEEP_STEPS := 16        # bornes des rayons successifs par pas (zones ignorées traversées)
const MAX_EXPLOSION_HITS := 64

## Résout un net_id en entité ; remplaçable par les tests (Game.get_entity par défaut).
var entity_resolver: Callable = Callable()

var _velocity: Vector3 = Vector3.ZERO
var _gravity: float = 0.0
var _damage: float = 0.0
var _tags: Array[StringName] = []
var _peer: int = 0
var _card: StringName = &""
var _life_s: float = DEFAULT_LIFE_S
var _target_net_id: int = 0
var _explosion_radius: float = 0.0
var _explosion_damage: float = 0.0
var _age: float = 0.0
var _done: bool = false


## params : {"velocity": Vector3, "gravity": float, "damage": float, "tags": Array, "peer": int, "card": StringName, "life_s": float,
##           "target_net_id": int (0 = tir libre), "explosion_radius": float (0 = aucune), "explosion_damage": float}
func net_setup(params: Dictionary) -> void:
	_velocity = params.get("velocity", Vector3.ZERO)
	_gravity = float(params.get("gravity", 0.0))
	_damage = float(params.get("damage", 0.0))
	_tags.clear()
	for t: Variant in params.get("tags", []):
		_tags.append(StringName(str(t)))
	if not _tags.has(&"projectile"):
		_tags.append(&"projectile")
	_peer = int(params.get("peer", 0))
	_card = StringName(str(params.get("card", "")))
	_life_s = float(params.get("life_s", DEFAULT_LIFE_S))
	_target_net_id = int(params.get("target_net_id", 0))
	_explosion_radius = float(params.get("explosion_radius", 0.0))
	_explosion_damage = float(params.get("explosion_damage", 0.0))
	if not params.has("velocity"):
		push_error("Projectile.net_setup : velocity absente (carte %s)" % _card)


func _ready() -> void:
	set_physics_process(Net.is_server())


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age > _life_s:
		_finish()
		return
	var target := _locked_target()
	if target != null:
		# Tir verrouillé : cap constant vers le centre du corps de la cible, sans pesanteur.
		var speed := _velocity.length()
		var to_aim := target.get_aim_point() - global_position
		if to_aim.length() > 0.0001 and speed > 0.0:
			_velocity = to_aim.normalized() * speed
	else:
		_velocity.y -= _gravity * delta
	var from := global_position
	var to := from + _velocity * delta
	var hit := _sweep(from, to, target)
	if hit.is_empty():
		global_position = to
		return
	global_position = hit["position"]
	_impact(hit, target)


## La cible d'un tir verrouillé si elle existe encore et vit, sinon null (le tir devient libre).
func _locked_target() -> Monster:
	if _target_net_id == 0:
		return null
	var node: Node
	if entity_resolver.is_valid():
		node = entity_resolver.call(_target_net_id) as Node
	else:
		node = Game.get_entity(_target_net_id)
	var monster := node as Monster
	if monster == null or not is_instance_valid(monster):
		return null
	if monster.health != null and monster.health.is_dead():
		return null
	return monster


## Premier obstacle valide entre from et to : {"position", "hurtbox": Hurtbox ou null}, vide si rien.
func _sweep(from: Vector3, to: Vector3, target: Monster) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var info := _make_info(_damage, _tags, from)
	var exclude: Array[RID] = []
	for i in MAX_SWEEP_STEPS:
		var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.HURTBOX, exclude)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		var res := space.intersect_ray(q)
		if res.is_empty():
			return {}
		var collider := res["collider"] as Object
		if collider is Hurtbox:
			var hb := collider as Hurtbox
			if _ignores(hb, target, info):
				exclude.append(res["rid"])
				continue
			return {"position": res["position"], "hurtbox": hb}
		return {"position": res["position"], "hurtbox": null}
	push_warning("Projectile : %d zones ignorées consécutives, balayage interrompu (carte %s)" % [MAX_SWEEP_STEPS, _card])
	return {}


## Zone traversée sans impact : entité invalide, tireur, tir ami (CombatRules.can_hit), zone non-corps d'une cible verrouillée.
func _ignores(hb: Hurtbox, target: Monster, info: DamageInfo) -> bool:
	var entity := hb.get_entity()
	if entity == null:
		return true
	if _peer != 0 and entity.get(&"peer_id") == _peer:
		return true
	if not CombatRules.can_hit(info, hb):
		return true
	if target != null and entity == target and hb.zone != &"body":   # tir verrouillé : corps seulement (§11.1)
		return true
	return false


func _impact(hit: Dictionary, target: Monster) -> void:
	_done = true
	var pos: Vector3 = hit["position"]
	var direct_entity: Node = null
	var hb := hit["hurtbox"] as Hurtbox
	if hb != null:
		direct_entity = hb.get_entity()
		hb.receive_hit(_make_info(_damage, _tags, pos))
	if _explosion_radius > 0.0:
		_explode(pos, direct_entity)
	_finish()


func _make_info(amount: float, tags: Array[StringName], pos: Vector3) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = amount
	info.tags = tags.duplicate()
	info.source_peer = _peer
	info.source_card = _card
	info.position = pos
	return info


## Explosion : la zone body de chaque entité dans le rayon, sauf le coup direct ; pour un monstre, le centre du corps
## (get_aim_point) doit être dans le rayon. Tir ami écarté par CombatRules.can_hit (un joueur n'est jamais touché par
## l'explosion d'un autre joueur).
func _explode(center: Vector3, direct_entity: Node) -> void:
	var shape := SphereShape3D.new()
	shape.radius = _explosion_radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var results := get_world_3d().direct_space_state.intersect_shape(q, MAX_EXPLOSION_HITS)
	var tags: Array[StringName] = _tags.duplicate()
	if not tags.has(&"explosion"):
		tags.append(&"explosion")
	for body: Hurtbox in CombatRules.body_hurtboxes(results):
		var entity := body.get_entity()
		if entity == direct_entity:
			continue
		var monster := entity as Monster
		if monster != null and monster.get_aim_point().distance_to(center) > _explosion_radius:
			continue
		var info := _make_info(_explosion_damage, tags, center)
		if CombatRules.can_hit(info, body):
			body.receive_hit(info)


func _finish() -> void:
	_done = true
	set_physics_process(false)
	# Créé par Game.spawn_entity (cas réel) → disparition répliquée ; sinon (tests, instanciation directe) → libération locale.
	if has_meta(Game.NET_ID_META):
		Game.despawn_entity(self)
	else:
		queue_free()
