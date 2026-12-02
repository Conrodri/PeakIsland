# Rôle : projectile simulé par le serveur, balayage par rayon à chaque pas physique (caillou, boule de feu) — ARCHI §11, §11.1.
# Exécution : simulation SERVEUR ; position synchronisée aux clients (MultiplayerSynchronizer de la scène).
class_name Projectile
extends Node3D

const DEFAULT_LIFE_S := 5.0
const MAX_SWEEP_STEPS := 16        # bornes des rayons successifs par pas (zones ignorées traversées)
const MAX_EXPLOSION_HITS := 64
## Retour au tireur (Game.notify → bandeau) quand un coup direct touche une zone spéciale avec effet.
const ZONE_HIT_TEXT := {&"eye": "Dans l'œil !"}
const ZONE_HIT_DEFAULT_TEXT := "Point faible touché !"

## Résout un net_id en entité ; remplaçable par les tests (Game.get_entity par défaut ; passé à CombatRules.resolve_locked).
var entity_resolver: Callable = Callable()

var _velocity: Vector3 = Vector3.ZERO
var _gravity: float = 0.0
var _damage: float = 0.0
var _tags: Array[StringName] = []
var _peer: int = 0
var _card: StringName = &""
var _life_s: float = DEFAULT_LIFE_S
var _target_net_id: int = 0
var _locked: bool = false          # tir verrouillé (target_net_id ≠ 0) : corps seulement, même si la cible meurt en vol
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
	_tags = DamageInfo.tags_from(params.get("tags", []))
	if not _tags.has(&"projectile"):
		_tags.append(&"projectile")
	_peer = int(params.get("peer", 0))
	_card = StringName(str(params.get("card", "")))
	_life_s = float(params.get("life_s", DEFAULT_LIFE_S))
	_target_net_id = int(params.get("target_net_id", 0))
	_locked = _target_net_id != 0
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
	var target: Node3D = CombatRules.resolve_locked(_target_net_id, entity_resolver) if _locked else null
	if target != null:
		# Tir verrouillé : cap constant vers le centre du corps de la cible, sans pesanteur.
		var speed := _velocity.length()
		var to_aim: Vector3 = target.call(&"get_aim_point") - global_position
		if to_aim.length() > 0.0001 and speed > 0.0:
			_velocity = to_aim.normalized() * speed
	var from := global_position
	var to := from + _velocity * delta
	if target == null:
		# Pesanteur intégrée exactement (vitesse moyenne du pas) : la parabole passe par le point visé que
		# SpawnProjectileEffect a calculé, sans la dérive d'Euler (~9 cm vers le bas à 30 m en 60 Hz).
		to.y -= 0.5 * _gravity * delta * delta
		_velocity.y -= _gravity * delta
	var hit := _sweep(from, to)
	if hit.is_empty():
		global_position = to
		return
	global_position = hit["position"]
	_impact(hit)


## Premier obstacle valide entre from et to : {"position", "hurtbox": Hurtbox ou null}, vide si rien.
func _sweep(from: Vector3, to: Vector3) -> Dictionary:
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
			if _ignores(hb, info):
				exclude.append(res["rid"])
				continue
			return {"position": res["position"], "hurtbox": hb}
		return {"position": res["position"], "hurtbox": null}
	push_warning("Projectile : %d zones ignorées consécutives, balayage interrompu (carte %s)" % [MAX_SWEEP_STEPS, _card])
	return {}


## Zone traversée sans impact : entité invalide, tireur, tir ami (CombatRules.can_hit), toute zone non-corps d'un tir
## verrouillé (de la cible comme de toute autre entité : il ne tue jamais l'œil d'un autre cyclope au passage).
func _ignores(hb: Hurtbox, info: DamageInfo) -> bool:
	var entity := hb.get_entity()
	if entity == null:
		return true
	if _peer != 0 and entity.get(&"peer_id") == _peer:
		return true
	if not CombatRules.can_hit(info, hb):
		return true
	if _locked and hb.zone != &"body":   # tir verrouillé : corps seulement (§11.1)
		return true
	return false


func _impact(hit: Dictionary) -> void:
	_done = true
	var pos: Vector3 = hit["position"]
	var direct_entity: Node = null
	var hb := hit["hurtbox"] as Hurtbox
	if hb != null:
		direct_entity = hb.get_entity()
		var info := _make_info(_damage, _tags, pos)
		_notify_shooter(hb, info, hb.receive_hit(info))
	if _explosion_radius > 0.0:
		_explode(pos, direct_entity)
	_finish()


## Coup direct d'un joueur : « Dans l'œil ! » sur une zone spéciale qui a pris des dégâts ; « Aucun effet : … est
## insensible à ce coup » (même texte que la mêlée, Health.is_immune_to) sur une entité vivante que ce coup ne peut pas
## blesser (corps du cyclope). Rien pour un coup de monstre ou un tireur qui n'est plus en jeu.
func _notify_shooter(hb: Hurtbox, info: DamageInfo, applied: float) -> void:
	if _peer == 0 or Game.get_player(_peer) == null:
		return
	if hb.zone != &"body" and applied > 0.0:
		Game.notify(_peer, ZONE_HIT_TEXT.get(hb.zone, ZONE_HIT_DEFAULT_TEXT))
		return
	var entity := hb.get_entity()
	var health := entity.get(&"health") as Health if entity != null else null
	if health == null or health.is_dead() or not health.is_immune_to(info):
		return
	var def: Variant = entity.get(&"def")
	Game.notify(_peer, MeleeAttack.NO_EFFECT_TEXT % ((def as MonsterDef).display_name if def is MonsterDef else String(entity.name)))


func _make_info(amount: float, tags: Array[StringName], pos: Vector3) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = amount
	info.tags = tags.duplicate()
	info.source_peer = _peer
	info.source_card = _card
	info.position = pos
	return info


## Explosion : la zone body de chaque entité dans le rayon, sauf le coup direct ; pour une entité qui expose
## get_aim_point (monstre), le centre du corps doit être dans le rayon. Tir ami écarté par CombatRules.can_hit (un joueur
## n'est jamais touché par l'explosion d'un autre joueur). Les coups reçoivent le tag &"explosion" en plus de ceux
## du projectile (§11), pour que les DamageRule puissent distinguer le souffle du coup direct.
func _explode(center: Vector3, direct_entity: Node) -> void:
	var results := CombatRules.hurtboxes_in_sphere(get_world_3d(), center, _explosion_radius, MAX_EXPLOSION_HITS)
	var tags: Array[StringName] = _tags.duplicate()
	if not tags.has(&"explosion"):
		tags.append(&"explosion")
	for body: Hurtbox in CombatRules.body_hurtboxes(results):
		var entity := body.get_entity()
		if entity == direct_entity:
			continue
		if entity.has_method(&"get_aim_point"):
			var aim: Vector3 = entity.call(&"get_aim_point")
			if aim.distance_to(center) > _explosion_radius:
				continue
		var info := _make_info(_explosion_damage, tags, center)
		if CombatRules.can_hit(info, body):
			body.receive_hit(info)


func _finish() -> void:
	_done = true
	set_physics_process(false)
	Game.despawn_or_free(self)
