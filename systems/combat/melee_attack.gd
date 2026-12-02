# Rôle : attaque de mêlée avec l'arme équipée (demande client, balayage serveur) — ARCHI §11, §11.1.
# Exécution : demande CLIENT, résolution SERVEUR. Le parent est le Player ; il est lu par ses méthodes
# publiques (peer_id, health, equipment, get_eye_position, get_stat) sans dépendre de sa classe.
class_name MeleeAttack
extends Node3D

const SWEEP_HALF_ANGLE_DEG := 60.0      # demi-angle du cône de balayage devant le joueur
const FLAT_CONTACT_M := 0.05            # zone à la verticale de l'œil (monstre bas au contact) : dans le cône
const MIN_FLAT_AIM := 0.1               # visée plus verticale (> ~84°) : cône jugé en 3D
const MAX_SWEEP_HITS := 32
const NO_WEAPON_TEXT := "Aucune arme équipée"
const NO_EFFECT_TEXT := "Aucun effet : %s est insensible à ce coup"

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
	info.position = CombatRules.closest_point_on_hurtbox(hb, eye)
	var applied := hb.receive_hit(info)
	if applied <= 0.0:
		_notify_no_effect(sender, hb, info)
	return &"ok"


## Cible verrouillée valide (CombatRules.resolve_locked, puis à portée d'arme et en ligne de vue) → sa Hurtbox
## de corps (get_body_hurtbox) ; sinon null. Portée mesurée jusqu'à la surface du corps (voir _sweep).
func _locked_hurtbox(eye: Vector3, reach: float, target_net_id: int) -> Hurtbox:
	var target := CombatRules.resolve_locked(target_net_id, entity_resolver)
	if target == null:
		return null
	if not target.has_method(&"get_body_hurtbox"):
		push_warning("MeleeAttack : la cible %d (%s) n'a pas de get_body_hurtbox" % [target_net_id, target.name])
		return null
	var hb := target.call(&"get_body_hurtbox") as Hurtbox
	if hb == null:
		return null
	var aim: Vector3 = target.call(&"get_aim_point")
	var near := CombatRules.closest_point_on_hurtbox(hb, eye)
	if eye.distance_to(near) > reach:
		return null
	if not (_line_of_sight(eye, near) or _line_of_sight(eye, aim)):
		return null
	return hb


## Zone la plus proche dans un cône devant le joueur, hors joueur lui-même et hors tir ami (CombatRules.can_hit),
## sans obstacle du monde entre les deux. Distance, cône et ligne de vue sont mesurés vers le point de la FORME de la
## zone le plus proche de l'œil (CombatRules.closest_point_on_hurtbox) : portée d'arme = jusqu'à la surface du corps,
## quelle que soit la taille du monstre. (Mesurés vers la position du nœud Area3D, aux pieds du monstre, le rayon de
## ligne de vue finissait au ras du terrain et le touchait : sans cible verrouillée, aucun coup ne portait.)
func _sweep(player: Node3D, eye: Vector3, dir: Vector3, reach: float, info: DamageInfo) -> Hurtbox:
	var cos_limit := cos(deg_to_rad(SWEEP_HALF_ANGLE_DEG))
	var best: Hurtbox = null
	var best_dist := INF
	for r: Dictionary in CombatRules.hurtboxes_in_sphere(get_world_3d(), eye, reach, MAX_SWEEP_HITS):
		var hb := r["collider"] as Hurtbox
		if hb == null or hb.get_entity() == player or not CombatRules.can_hit(info, hb):
			continue
		var near := CombatRules.closest_point_on_hurtbox(hb, eye)
		var to_hb := near - eye
		var dist := to_hb.length()
		if dist > reach or dist >= best_dist:
			continue
		if not _in_cone(to_hb, dir, cos_limit):
			continue
		if not _line_of_sight(eye, near):
			continue
		best = hb
		best_dist = dist
	return best


## Le coup balaie à l'horizontale : le cône se juge au CAP (directions aplaties), pas à l'inclinaison de la caméra.
## Au contact, un monstre bas (crabe, loup) est sous l'œil : vers le bas à 60-90°, hors de tout cône en 3D, mais droit
## devant au cap ; un point de la zone à la verticale de l'œil (moins de FLAT_CONTACT_M à l'horizontale) est accepté.
## Visée quasi verticale (jamais envoyée par la caméra, bornée à ±70°) : cône en 3D, pas de balayage à 360°.
func _in_cone(to_hb: Vector3, dir: Vector3, cos_limit: float) -> bool:
	var flat_dir := Vector2(dir.x, dir.z)
	if flat_dir.length() < MIN_FLAT_AIM:
		return to_hb.length() <= 0.001 or to_hb.normalized().dot(dir) >= cos_limit
	var flat_to := Vector2(to_hb.x, to_hb.z)
	if flat_to.length() <= FLAT_CONTACT_M:
		return true
	return flat_to.normalized().dot(flat_dir.normalized()) >= cos_limit


func _line_of_sight(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## SERVEUR. Coup porté sans effet (monstre insensible à cette arme : multiplicateur 0, docs/CARDS.md §7) : le joueur
## en est informé par un message, pas seulement par le « 0 » flottant. Un plancher de PV atteint (pantin) n'est pas une
## insensibilité : pas de message.
func _notify_no_effect(sender: int, hb: Hurtbox, info: DamageInfo) -> void:
	var entity := hb.get_entity()
	var health := entity.get(&"health") as Health if entity != null else null
	if health == null or health.is_dead() or not health.is_immune_to(info):
		return
	var def: Variant = entity.get(&"def")
	var label := (def as MonsterDef).display_name if def is MonsterDef else String(entity.name)
	_cl_no_effect.rpc_id(sender, NO_EFFECT_TEXT % label)


@rpc("authority", "call_local", "reliable")
func _cl_no_effect(text: String) -> void:
	Events.toast.emit(text)