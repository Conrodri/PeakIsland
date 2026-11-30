# Rôle : attaque de mêlée avec l'arme équipée (demande client, balayage serveur) — ARCHI §11, §11.1.
# Exécution : demande CLIENT, résolution SERVEUR. Le parent est le Player ; il est lu par ses méthodes
# publiques (peer_id, health, equipment, get_eye_position, get_stat) sans dépendre de sa classe.
class_name MeleeAttack
extends Node3D

const SWEEP_HALF_ANGLE_DEG := 60.0      # demi-angle du cône de balayage devant le joueur
const TARGET_REACH_SLACK_M := 0.6       # marge de portée pour une cible verrouillée (corps étendu)
const MAX_SWEEP_HITS := 32
const NO_WEAPON_TEXT := "Aucune arme équipée"

## Résout un net_id en entité ; remplaçable par les tests (Game.get_entity par défaut ; passé à CombatRules.resolve_locked).
var entity_resolver: Callable = Callable()

var _next_swing_ms: int = 0


## CLIENT ; le serveur balaie devant le joueur avec l'arme équipée. target_net_id ≠ 0 : cible sélectionnée (§11.1).
## Sans arme équipée (copie locale de l'Equipment) : ni geste ni demande, un message l'explique ; le serveur
## refuse de toute façon (&"no_weapon"), c'est lui qui fait foi.
func request_attack(aim_dir: Vector3, target_net_id: int = 0) -> void:
	if not _has_weapon_locally():
		Events.toast.emit(NO_WEAPON_TEXT)
		return
	_req_attack.rpc_id(1, aim_dir, target_net_id)
	if get_parent().has_method(&"play_action"):
		get_parent().call(&"play_action", &"attack")


func _has_weapon_locally() -> bool:
	var equipment: Object = get_parent().get(&"equipment") if get_parent() != null else null
	if equipment == null:
		return true   # pas d'Equipment lisible : on laisse le serveur trancher
	# Donnée répliquée d'abord : la copie locale du livre peut être en retard.
	var id: Variant = equipment.get(&"weapon_card_id")
	if id != null and StringName(id) != &"":
		var replicated := Db.card(StringName(id))
		return replicated == null or replicated.weapon != null   # inconnu : on laisse le serveur trancher
	var card: CardDef = equipment.call(&"get_weapon")
	return card != null and card.weapon != null


@rpc("any_peer", "call_local", "reliable")
func _req_attack(aim_dir: Vector3, target_net_id: int) -> void:
	if not Net.is_server():
		return
	var result := server_attack(Net.sender_id(), aim_dir, target_net_id)
	if result != &"ok" and result != &"miss":
		push_warning("MeleeAttack : coup refusé (%s) pour le pair %d" % [result, Net.sender_id()])


## SERVEUR. Valide et résout un coup. Renvoie &"ok" (cible touchée), &"miss" (rien devant) ou la raison du refus :
## &"not_owner", &"dead", &"no_weapon", &"cooldown", &"bad_dir" (aim_dir nul ou non fini, œil non fini).
func server_attack(sender: int, aim_dir: Vector3, target_net_id: int) -> StringName:
	var player := get_parent() as Node3D
	if player == null:
		push_error("MeleeAttack : parent absent ou non Node3D (%s)" % get_path())
		return &"not_owner"
	if sender != int(player.get(&"peer_id")):
		return &"not_owner"
	var health := player.get(&"health") as Health
	if health == null or health.is_dead():
		return &"dead"
	var equipment: Object = player.get(&"equipment")
	var card: CardDef = equipment.call(&"get_weapon") if equipment != null else null
	if card == null or card.weapon == null:
		return &"no_weapon"
	var weapon := card.weapon
	var now := Time.get_ticks_msec()
	if now < _next_swing_ms:
		return &"cooldown"
	# Visée venue du client (direction) et position du joueur (crue du client, §7.1) : NaN/INF passent le test de
	# longueur et faussent le cône et la sphère de balayage. Refus avant d'armer la cadence.
	var eye: Vector3 = player.call(&"get_eye_position")
	if not aim_dir.is_finite() or aim_dir.length() < 0.001 or not eye.is_finite():
		return &"bad_dir"
	_next_swing_ms = now + int(weapon.swing_s * 1000.0)
	var dir := aim_dir.normalized()
	var info := DamageInfo.new()
	info.amount = float(player.call(&"get_stat", &"melee_damage", weapon.damage))
	var tags: Array[StringName] = card.tags.duplicate()
	if not tags.has(&"melee"):
		tags.append(&"melee")
	info.tags = tags
	info.source_peer = sender
	info.source_card = card.id
	var hb := _locked_hurtbox(eye, weapon.reach_m, target_net_id)
	if hb != null and not CombatRules.can_hit(info, hb):
		hb = null
	if hb == null:
		hb = _sweep(player, eye, dir, weapon.reach_m, info)
	if hb == null:
		return &"miss"
	info.position = hb.global_position
	hb.receive_hit(info)
	return &"ok"


## Cible verrouillée valide (CombatRules.resolve_locked, puis à portée d'arme et en ligne de vue) → sa Hurtbox
## de corps (get_body_hurtbox) ; sinon null.
func _locked_hurtbox(eye: Vector3, reach: float, target_net_id: int) -> Hurtbox:
	var target := CombatRules.resolve_locked(target_net_id, entity_resolver)
	if target == null:
		return null
	var aim: Vector3 = target.call(&"get_aim_point")
	if eye.distance_to(aim) > reach + TARGET_REACH_SLACK_M:
		return null
	if not _line_of_sight(eye, aim):
		return null
	if not target.has_method(&"get_body_hurtbox"):
		push_warning("MeleeAttack : la cible %d (%s) n'a pas de get_body_hurtbox" % [target_net_id, target.name])
		return null
	return target.call(&"get_body_hurtbox") as Hurtbox


## Zone la plus proche dans un cône devant le joueur, hors joueur lui-même et hors tir ami (CombatRules.can_hit),
## sans obstacle du monde entre les deux.
func _sweep(player: Node3D, eye: Vector3, dir: Vector3, reach: float, info: DamageInfo) -> Hurtbox:
	var shape := SphereShape3D.new()
	shape.radius = reach + TARGET_REACH_SLACK_M
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, eye)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var cos_limit := cos(deg_to_rad(SWEEP_HALF_ANGLE_DEG))
	var best: Hurtbox = null
	var best_dist := INF
	for r: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, MAX_SWEEP_HITS):
		var hb := r["collider"] as Hurtbox
		if hb == null or hb.get_entity() == player or not CombatRules.can_hit(info, hb):
			continue
		var to_hb := hb.global_position - eye
		var dist := to_hb.length()
		if dist > reach + TARGET_REACH_SLACK_M or dist >= best_dist:
			continue
		if dist > 0.001 and to_hb.normalized().dot(dir) < cos_limit:
			continue
		if not _line_of_sight(eye, hb.global_position):
			continue
		best = hb
		best_dist = dist
	return best


func _line_of_sight(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
