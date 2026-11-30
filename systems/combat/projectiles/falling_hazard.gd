# Rôle : danger qui apparaît immobile, tombe après delay_s et blesse à l'impact (rocher) — ARCHI §11.
# Exécution : simulation SERVEUR ; position synchronisée aux clients (MultiplayerSynchronizer de la scène).
# Paramètres de net_setup (fournis par SpawnAtTargetEffect : params de la carte + peer, card, tags) :
#   obligatoires (valeurs de jeu, dans la donnée de la carte) :
#     "delay_s" (float, s)        attente immobile avant la chute
#     "damage" (float)            dégâts à l'impact, zone body
#     "gravity" (float, m/s²)     accélération de la chute
#     "impact_radius" (float, m)  rayon de la sphère d'impact
#     "linger_s" (float, s)       temps posé au sol avant de disparaître
#   ajoutés par l'effet : "tags" (Array), "peer" (int, 0 = monstre/environnement), "card" (StringName).
# Une clé obligatoire absente : push_error et le danger disparaît sans être simulé (aucune valeur de repli).
class_name FallingHazard
extends Node3D

const REQUIRED_PARAMS: Array[String] = ["delay_s", "damage", "gravity", "impact_radius", "linger_s"]
const MAX_FALL_S := 10.0               # filet de sécurité technique : un rocher qui ne touche rien disparaît
const MAX_IMPACT_HITS := 64

enum Phase { WAITING, FALLING, LANDED }

var _delay_s: float = 0.0
var _damage: float = 0.0
var _tags: Array[StringName] = []
var _peer: int = 0
var _card: StringName = &""
var _gravity: float = 0.0
var _impact_radius: float = 0.0
var _linger_s: float = 0.0
var _valid: bool = false               # net_setup a reçu toutes les clés obligatoires
var _phase: Phase = Phase.WAITING
var _timer: float = 0.0
var _fall_speed: float = 0.0


## params : {"delay_s", "damage", "gravity", "impact_radius", "linger_s", "tags", "peer", "card"} — voir l'en-tête.
func net_setup(params: Dictionary) -> void:
	_card = StringName(str(params.get("card", "")))
	var missing: Array[String] = []
	for key: String in REQUIRED_PARAMS:
		if not params.has(key):
			missing.append(key)
	if not missing.is_empty():
		push_error("FallingHazard.net_setup : paramètre(s) obligatoire(s) absent(s) %s (carte %s) ; danger non simulé"
			% [missing, _card])
		_valid = false
		return
	_delay_s = float(params["delay_s"])
	_damage = float(params["damage"])
	_gravity = float(params["gravity"])
	_impact_radius = float(params["impact_radius"])
	_linger_s = float(params["linger_s"])
	_tags.clear()
	for t: Variant in params.get("tags", []):
		_tags.append(StringName(str(t)))
	_peer = int(params.get("peer", 0))
	_valid = true


## Rayon de la sphère d'impact (m) reçu par net_setup (« impact_radius » de la carte) ; 0 avant net_setup ou si
## net_setup était incomplet. Lu par les visuels (repère au sol, poussière : HazardFx, §11.2) chez tous les pairs.
func get_impact_radius() -> float:
	return _impact_radius


func _ready() -> void:
	if not Net.is_server():
		set_physics_process(false)
		return
	if not _valid:
		push_error("FallingHazard %s : net_setup absent ou incomplet (carte %s), disparition" % [name, _card])
		set_physics_process(false)
		_despawn.call_deferred()
		return
	set_physics_process(true)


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


## Impact : la zone &"body" de chaque entité dans le rayon, jamais une zone spéciale (§11.1 : seul un
## projectile direct visé à la main touche l'œil du cyclope). Tir ami : CombatRules.can_hit.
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
	var hits := get_world_3d().direct_space_state.intersect_shape(q, MAX_IMPACT_HITS)
	for body: Hurtbox in CombatRules.body_hurtboxes(hits):
		var info := DamageInfo.new()
		info.amount = _damage
		info.tags = _tags.duplicate()
		info.source_peer = _peer
		info.source_card = _card
		info.position = center
		if CombatRules.can_hit(info, body):
			body.receive_hit(info)


func _despawn() -> void:
	set_physics_process(false)
	# Créé par Game.spawn_entity (cas réel) → disparition répliquée ; sinon (tests, instanciation directe) → libération locale.
	if has_meta(Game.NET_ID_META):
		Game.despawn_entity(self)
	else:
		queue_free()
