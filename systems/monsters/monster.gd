# Rôle : monstre (couche MONSTER) piloté par une IA serveur et un MonsterDef — ARCHI §14 (IA, menace, butin
# personnel, mise à l'échelle des PV, animation calée sur l'attaque).
# Exécution : IA, menace, dégâts, butin = SERVEUR. Tous les pairs : net_setup, animation (anim_state répliqué),
# retour « coup reçu ». Position, rotation, target_peer, anim_state, Health.hp et Health.max_hp sont répliqués par
# le MultiplayerSynchronizer « Sync » de monster_base.tscn.
# Aucune règle propre à un monstre ici : tout vient du MonsterDef (règles de dégâts, butin, comportement, rayons).
class_name Monster
extends CharacterBody3D

## Instant d'impact de l'animation d'attaque, en secondes (§14.4).
const ATTACK_IMPACT_T := 0.4

# --- Constantes nommées d'IA et de menace (§14.1 à §14.4) -----------------------------------------
const THREAT_MIN_GAIN := 1.0                 # menace minimale par coup reçu, même à 0 dégât
const PROXIMITY_BONUS := 5.0                 # bonus de proximité du score de cible (borné à 0)
const TARGET_SWITCH_MARGIN := 0.10           # changement de cible seulement au-delà de +10 %
const ATTACK_RANGE_TOLERANCE := 1.2          # la cible doit rester à attack_range × 1,2 à l'impact
const ATTACK_STOP_FACTOR := 0.9              # la poursuite s'arrête à attack_range × 0,9
const ATTACK_ANIM_REFERENCE_S := 1.0         # durée de référence de l'animation attack (0,7 à 1,2 s, §14.4)
const KEEP_CLEAR_PASSES := 3                 # passes max de correction hors des joueurs
const ARRIVE_DIST_M := 0.6                   # distance à partir de laquelle un but est atteint
const STALL_PROGRESS_M := 0.3                # progrès minimal vers le but pour ne pas être « bloqué »
const STALL_GIVE_UP_S := 1.0                 # durée sans progrès (errance / retour) avant d'abandonner le but
const WANDER_GOAL_TRIES := 6                 # tirages d'un but d'errance avant de retourner au repos
const WANDER_MIN_GOAL_M := 1.0               # un but plus proche n'est pas une errance visible
const WANDER_SHORE_MARGIN_M := 0.5           # hauteur minimale du but au-dessus de sea_level
const WANDER_LAKE_MARGIN_M := 2.0            # distance minimale à la rive d'un lac (m)
const WANDER_PATH_STEP_M := 2.0              # pas d'échantillonnage du terrain le long du trajet d'errance
const WANDER_DECOR_STEP_M := 0.5             # pas de la recherche d'obstacles solides le long du trajet d'errance
const WANDER_DECOR_PROBE_MAX_M := 0.6        # rayon maximal de la sonde d'obstacle (World.solid_at)
const LOOK_TURN_SPEED := 1.4                 # vitesse du regard autour pendant le repos (rad/s)
const LOOK_MIN_TURN_RAD := 0.5               # écart minimal d'un regard autour
const TURN_RATE := 10.0                      # vitesse de rotation vers la direction voulue (1/s)
const LOOT_SOURCE := &"loot"                 # source de card_obtained (§6)
const GROUP := &"monsters"                   # groupe de tous les monstres (meute)
const REQUIRED_ANIMS: Array[StringName] = [&"idle", &"run", &"attack"]
const LOOPED_ANIMS: Array[StringName] = [&"idle", &"run", &"walk"]   # walk : facultative, sinon run ralenti (§14.4)
const HIT_SQUASH := Vector3(1.0, 0.85, 1.0)  # retour minimal d'un coup reçu sans animation hit
const HIT_SQUASH_S := 0.08
const DEATH_SINK_S := 0.6                    # retour minimal de la mort sans animation death
const DEATH_TILT_RAD := 1.2
# Alerte d'attaque (G2) : « ! » rouge au-dessus du monstre pendant l'armement, chez le joueur visé seulement. Dessinée
# par-dessus tout (le corps du joueur cache souvent un monstre au contact avec la caméra d'épaule) et de taille fixe
# à l'écran : on voit venir le coup et on peut s'écarter.
const WARN_TEXT := "!"
const WARN_COLOR := Color(1.0, 0.2, 0.1)
const WARN_FONT_SIZE := 96
const WARN_PIXEL_SIZE := 0.0012              # taille fixe à l'écran (Label3D.fixed_size)
const WARN_HEAD_MARGIN_M := 0.5              # au-dessus du haut du corps (2 × hauteur du centre de Body)

enum State { REST, WANDER, CHASE, ATTACK, RETURN, DEAD }

var def: MonsterDef
var net_id: int                                # identifiant réseau (params["net_id"]) ; pour le réseau : Game.net_id_of
var target_peer: int                           # répliqué : joueur actuellement visé (0 = aucun)
## Répliqué : le setter joue l'animation chez tous les pairs (§14.4).
var anim_state: StringName = &"idle":
	set(value):
		anim_state = value
		_play_anim(value)

## Nombre d'avertissements d'animation émis (au plus un par monstre) ; lu par les tests.
var anim_warning_count: int = 0

@onready var health: Health = $Health

var _spawner_id: StringName = &""
var _state: State = State.REST
var _home: Vector3 = Vector3.ZERO
var _ai_ready: bool = false
var _dead: bool = false
var _threat: Dictionary = {}                   # SERVEUR : peer_id (int) → menace (float)
var _contrib: Dictionary = {}                  # SERVEUR : peer_id (int) → dégâts appliqués cumulés (float)
var _cooldown_left: float = 0.0
var _strike_pending: bool = false
var _windup_left: float = 0.0
var _hold_left: float = 0.0
var _attack_peer: int = 0
var _rest_left: float = 0.0
var _look_left: float = 0.0                    # SERVEUR : secondes avant le prochain regard autour (repos)
var _look_yaw: float = 0.0
var _looking: bool = false
var _side_sign: float = 1.0                    # SERVEUR : côté de la marche latérale (wander_sideways)
var _goal: Vector3 = Vector3.ZERO
var _stall_s: float = 0.0                      # SERVEUR : secondes sans progrès vers le but (errance / retour)
var _stall_dist: float = -1.0                  # SERVEUR : meilleure distance au but depuis le dernier progrès (< 0 = à relancer)
var _rng := RandomNumberGenerator.new()
var _last_hp: float = 0.0
var _anim_player: AnimationPlayer
var _body_radius_m := -1.0                  # cache de body_radius()
var _anim_located: bool = false
var _no_world_warned: bool = false
var _since_hit: float = 0.0                    # SERVEUR : secondes depuis le dernier coup reçu (heal_after_s)
var _warn_label: Label3D
var _warn_tween: Tween
var _invalid: bool = false                     # net_setup a échoué : pas de définition exploitable (despawn serveur)
var _despawn_left: float = -1.0                # SERVEUR : secondes avant la disparition du cadavre (< 0 = pas mort)


func _enter_tree() -> void:
	# Configuration de réplication posée ICI, avant l'entrée du synchroniseur enfant dans l'arbre (voir Player).
	var sync := get_node_or_null("Sync") as MultiplayerSynchronizer
	if sync == null:
		# Avertissement : les doublures de test qui étendent Monster n'ont pas de Sync (monster_base.tscn en a un).
		push_warning("Monster %s : nœud Sync (MultiplayerSynchronizer) absent, rien n'est répliqué" % name)
		return
	if sync.replication_config != null:
		return
	var cfg := SceneReplicationConfig.new()
	for path: NodePath in [^":position", ^":rotation", ^":target_peer", ^":anim_state", ^"Health:hp", ^"Health:max_hp"]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	sync.replication_config = cfg


## {"monster_id": StringName, "spawner_id": StringName, "net_id": int} — tous les pairs, avant _ready.
func net_setup(params: Dictionary) -> void:
	net_id = int(params.get("net_id", 0))
	_spawner_id = StringName(str(params.get("spawner_id", "")))
	var monster_id := StringName(str(params.get("monster_id", "")))
	if monster_id == &"":
		# Scène nue posée sans monster_id (doublures et scènes d'essai) : pas de définition, pas d'IA, pas de retrait.
		push_warning("Monster.net_setup : params sans monster_id (%s), monstre sans définition" % params)
		return
	def = Db.monster(monster_id)
	if def == null:
		_invalid = true
		push_error("Monster.net_setup : MonsterDef « %s » introuvable (params %s), monstre retiré par le serveur" % [monster_id, params])
		return
	var h := get_node_or_null("Health") as Health
	if h == null:
		def = null
		_invalid = true
		push_error("Monster.net_setup : nœud Health absent (%s), monstre retiré par le serveur" % name)
		return
	h.default_multiplier = def.default_multiplier
	h.rules = def.damage_rules
	h.min_hp = def.min_hp
	h.max_hp = def.max_hp
	h.hp = def.max_hp


func _ready() -> void:
	if def == null:
		if _invalid:
			# net_setup a déjà journalisé l'erreur : un monstre apparu sans définition ne reste pas en jeu (fantôme).
			if Net.is_server():
				_despawn.call_deferred()
			return
		# Avertissement : une doublure de test qui étend Monster sans passer par net_setup n'a pas de définition.
		push_warning("Monster %s : aucun MonsterDef (net_setup non appelé ou monster_id inconnu), IA inactive" % name)
		return
	add_to_group(GROUP)
	_last_hp = health.hp
	health.hp_changed.connect(_on_hp_changed)
	_align_zone_hurtboxes()
	_play_anim(anim_state)
	if not Net.is_server():
		return
	_rng.randomize()
	_home = global_position
	_enter_rest()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	_ai_ready = true


# --- Contrat public ---------------------------------------------------------------------------------

## Centre du corps (visée des cibles sélectionnées) : centre de la première forme de la Hurtbox body.
func get_aim_point() -> Vector3:
	var body := get_body_hurtbox()
	if body == null:
		return global_position
	for c: Node in body.get_children():
		if c is CollisionShape3D:
			return (c as CollisionShape3D).global_position
	push_error("Monster %s : Body sans forme, visée au pied du monstre" % name)
	return global_position


## La Hurtbox de zone &"body" (le nœud Body de monster_base.tscn).
func get_body_hurtbox() -> Hurtbox:
	var body := get_node_or_null("Body") as Hurtbox
	if body == null:
		push_error("Monster %s : nœud Body (Hurtbox) absent" % name)
	return body


## SERVEUR. Ajoute de la menace ; inscrit le joueur dans la table s'il n'y était pas (meute, mise à l'échelle).
func add_threat(peer_id: int, amount: float) -> void:
	if not Net.is_server():
		push_error("Monster.add_threat appelé hors serveur (%s)" % name)
		return
	if def == null or _dead:
		return
	if Game.get_player(peer_id) == null:
		push_warning("Monster.add_threat : joueur %d absent (%s)" % [peer_id, name])
		return
	if not _threat.has(peer_id):
		_engage(peer_id, true)
	_threat[peer_id] = float(_threat[peer_id]) + maxf(amount, 0.0)


func get_threat(peer_id: int) -> float:
	return float(_threat.get(peer_id, 0.0))


## Joueurs présents dans la table de menace.
func get_engaged_peers() -> Array[int]:
	var out: Array[int] = []
	for k: Variant in _threat.keys():
		out.append(int(k))
	return out


# --- Menace, meute, mise à l'échelle (§14.1, §14.3) ------------------------------------------------

## Inscrit un joueur (menace 0), met les PV à l'échelle, puis propage à la meute.
func _engage(peer_id: int, propagate: bool) -> void:
	_threat[peer_id] = 0.0
	var engaged := _threat.size()
	if engaged > 1:
		var scaled := def.max_hp * (1.0 + def.hp_per_extra_player * float(engaged - 1))
		if scaled > health.max_hp + 0.0001:
			health.set_max_hp(scaled, true)
	if not propagate or def.pack_radius <= 0.0:
		return
	for other: Node in get_tree().get_nodes_in_group(GROUP):
		var m := other as Monster
		if m == null or m == self or m.def == null or m.def.id != def.id:
			continue
		if _flat_dist(m.global_position) <= def.pack_radius:
			m._join_pack(peer_id)


func _join_pack(peer_id: int) -> void:
	if not Net.is_server() or _dead or _threat.has(peer_id) or Game.get_player(peer_id) == null:
		return
	_engage(peer_id, false)


func _on_damaged(info: DamageInfo, applied: float) -> void:
	_since_hit = 0.0
	if info.source_peer <= 0:
		return
	if Game.get_player(info.source_peer) == null:
		push_warning("Monster %s : coup d'un joueur inconnu (%d), ignoré pour la menace" % [name, info.source_peer])
		return
	if applied > 0.0:
		_contrib[info.source_peer] = float(_contrib.get(info.source_peer, 0.0)) + applied
	# Tout coup d'un joueur, même à 0 dégât (catalogue §6) : sert aux quêtes « toucher tel monstre ».
	Events.emit_game(&"monster_hit", info.source_peer, {
		"monster_id": def.id,
		"card_id": info.source_card,
		"tags": info.tags.duplicate(),
		"zone": info.zone,
		"applied": applied,
	})
	if health.is_dead():
		return
	add_threat(info.source_peer, maxf(applied, THREAT_MIN_GAIN))


## Score de cible : menace + bonus de proximité (borné à 0).
func _score(peer_id: int, player: Player) -> float:
	var bonus := 0.0
	if def.aggro_range > 0.0:
		bonus = PROXIMITY_BONUS * maxf(0.0, 1.0 - _flat_dist(player.global_position) / def.aggro_range)
	return float(_threat[peer_id]) + bonus


func _update_target() -> void:
	var best := 0
	var best_score := -1.0
	var current_score := -1.0
	for k: Variant in _threat.keys():
		var peer := int(k)
		var p := Game.get_player(peer)
		if p == null or p.health.is_dead():
			continue
		var s := _score(peer, p)
		if peer == target_peer:
			current_score = s
		if s > best_score:
			best_score = s
			best = peer
	if best == 0:
		_set_target(0)
	elif target_peer == 0 or current_score < 0.0:
		_set_target(best)
	elif best != target_peer and best_score > current_score * (1.0 + TARGET_SWITCH_MARGIN):
		_set_target(best)


func _set_target(peer_id: int) -> void:
	if target_peer != peer_id:
		target_peer = peer_id


## Retire de la table les joueurs partis ; table vidée par des départs → abandon.
func _prune_table() -> void:
	var gone: Array[int] = []
	for k: Variant in _threat.keys():
		if Game.get_player(int(k)) == null:
			gone.append(int(k))
	for peer in gone:
		_threat.erase(peer)
		_contrib.erase(peer)
	if not gone.is_empty() and _threat.is_empty():
		_abandon()


func _leash_exceeded() -> bool:
	if _flat_dist(_home) > def.leash_range:
		return true
	for k: Variant in _threat.keys():
		var p := Game.get_player(int(k))
		if p != null and not p.health.is_dead() and _flat_dist(p.global_position) <= def.leash_range:
			return false
	return true


## Laisse : table et contributions vidées, PV max de base, soin complet, retour au point d'origine.
func _abandon() -> void:
	_threat.clear()
	_contrib.clear()
	_set_target(0)
	_strike_pending = false
	if not is_equal_approx(health.max_hp, def.max_hp):
		health.set_max_hp(def.max_hp, true)
	health.heal(health.max_hp)
	_state = State.RETURN
	_stall_dist = -1.0


## Joueur vivant le plus proche dans aggro_range, inscrit avec une menace 0 (monstre AGGRESSIVE, table vide).
func _acquire_nearby() -> void:
	if def.aggro_range <= 0.0:
		return
	var best := 0
	var best_d := def.aggro_range
	for p: Player in Game.get_players():
		if p.health.is_dead():
			continue
		var d := _flat_dist(p.global_position)
		if d <= best_d:
			best_d = d
			best = p.peer_id
	if best != 0:
		add_threat(best, 0.0)


# --- IA (SERVEUR) ----------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _ai_ready or not Net.is_server():
		return
	if _dead:
		_tick_corpse(delta)
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	_tick_heal(delta)
	if not _player_within(def.active_range_m):
		_go_dormant()
		return
	if _state == State.ATTACK:
		_tick_attack(delta)
		return
	_prune_table()
	if not _threat.is_empty() and _leash_exceeded():
		_abandon()
	if _threat.is_empty() and _state != State.RETURN and def.behavior == MonsterDef.Behavior.AGGRESSIVE:
		_acquire_nearby()
	_update_target()
	if target_peer != 0 and can_attack():
		_tick_combat(delta)
	else:
		_tick_idle(delta)


## Aucun joueur à moins de def.active_range_m : plus personne de la table n'est dans la laisse (abandon), et un monstre
## en retour est replacé à son origine (personne ne le voit).
func _go_dormant() -> void:
	if not _threat.is_empty():
		_abandon()
	if _state == State.RETURN or _state == State.ATTACK:
		_strike_pending = false
		global_position = _home
		_state = State.REST
	_set_anim(&"idle")


## heal_after_s > 0 : PV remis au maximum après heal_after_s sans coup reçu (un seul soin, une seule diffusion).
func _tick_heal(delta: float) -> void:
	if def.heal_after_s <= 0.0 or health.hp >= health.max_hp:
		return
	_since_hit += delta
	if _since_hit >= def.heal_after_s:
		health.heal(health.max_hp)


## Vrai si les données du monstre lui permettent d'attaquer (dégâts et portée > 0) ; faux pour le pantin.
func can_attack() -> bool:
	return def.attack_damage > 0.0 and def.attack_range > 0.0


func _player_within(radius: float) -> bool:
	for p: Player in Game.get_players():
		if _flat_dist(p.global_position) <= radius:
			return true
	return false


func _tick_combat(delta: float) -> void:
	var p := Game.get_player(target_peer)
	if p == null:
		return
	var flat := _flat(p.global_position - global_position)
	var dist := flat.length()
	_face(flat, delta)
	if dist <= def.attack_range and _cooldown_left <= 0.0:
		_begin_attack(target_peer)
	elif dist > def.attack_range * ATTACK_STOP_FACTOR and def.behavior != MonsterDef.Behavior.STATIONARY:
		_state = State.CHASE
		_move_toward(p.global_position, def.move_speed, delta)
		_set_anim(&"run")
	else:
		_state = State.CHASE
		_set_anim(&"idle")


func _begin_attack(peer_id: int) -> void:
	_state = State.ATTACK
	_attack_peer = peer_id
	_strike_pending = true
	_windup_left = maxf(def.attack_windup_s, 0.0)
	var anim_s := ATTACK_ANIM_REFERENCE_S * _windup_for_anim() / ATTACK_IMPACT_T
	_hold_left = maxf(minf(anim_s, def.attack_cooldown_s * 0.9), _windup_left)
	_cooldown_left = def.attack_cooldown_s
	_set_anim(&"attack")


func _tick_attack(delta: float) -> void:
	var p := Game.get_player(_attack_peer)
	if p != null:
		_face(_flat(p.global_position - global_position), delta)
	if _strike_pending:
		_windup_left -= delta
		if _windup_left <= 0.0:
			_strike_pending = false
			_strike()
	_hold_left -= delta
	if _hold_left <= 0.0 and not _strike_pending:
		_state = State.CHASE
		_set_anim(&"idle")


## Impact : blesse seulement si la cible est encore à attack_range × 1,2 (on peut esquiver en s'écartant).
func _strike() -> void:
	var p := Game.get_player(_attack_peer)
	if p == null or p.health.is_dead():
		return
	if _flat(p.global_position - global_position).length() > def.attack_range * ATTACK_RANGE_TOLERANCE:
		return
	var hurtbox := p.hurtbox
	if hurtbox == null:
		push_error("Monster %s : le joueur %d n'a pas de Hurtbox" % [name, _attack_peer])
		return
	var info := DamageInfo.new()
	info.amount = def.attack_damage
	info.tags = [&"melee"]
	info.source_peer = 0
	info.position = hurtbox.global_position
	if CombatRules.can_hit(info, hurtbox):
		hurtbox.receive_hit(info)


func _tick_idle(delta: float) -> void:
	if _state == State.RETURN:
		if _goal_reached(_home) or _stalled(_home, delta):
			_enter_rest()
		else:
			_move_toward(_home, def.move_speed, delta)
			_set_anim(&"run")
		return
	if def.behavior == MonsterDef.Behavior.STATIONARY:
		_state = State.REST
		_set_anim(&"idle")
		return
	if _state == State.WANDER:
		if _goal_reached(_goal) or _stalled(_goal, delta):
			_enter_rest()
		else:
			_move_toward(_goal, def.move_speed * def.wander_speed_factor, delta, def.wander_sideways)
			_set_anim(&"walk")
		return
	_state = State.REST
	_set_anim(&"idle")
	_tick_look(delta)
	_rest_left -= delta
	if _rest_left <= 0.0:
		if _pick_wander_goal():
			_looking = false
			_side_sign = 1.0 if _rng.randf() < 0.5 else -1.0
			_state = State.WANDER
		else:
			_enter_rest()
	_stall_dist = -1.0


## Repos : durée tirée dans [rest_min_s, rest_max_s], prochain regard autour planifié.
func _enter_rest() -> void:
	_state = State.REST
	_rest_left = _rng.randf_range(def.rest_min_s, maxf(def.rest_min_s, def.rest_max_s))
	_looking = false
	_look_left = _rng.randf_range(def.look_min_s, maxf(def.look_min_s, def.look_max_s))
	_set_anim(&"idle")


## Repos vivant : de temps en temps le monstre se tourne lentement vers une autre direction (rotation répliquée).
func _tick_look(delta: float) -> void:
	if def.look_max_s <= 0.0 or def.look_turn_deg <= 0.0:
		return
	if _looking:
		var diff := angle_difference(rotation.y, _look_yaw)
		var step := LOOK_TURN_SPEED * delta
		if absf(diff) <= step:
			rotation.y = _look_yaw
			_looking = false
		else:
			rotation.y += signf(diff) * step
		return
	_look_left -= delta
	if _look_left > 0.0:
		return
	var turn := _rng.randf_range(minf(LOOK_MIN_TURN_RAD, deg_to_rad(def.look_turn_deg)), deg_to_rad(def.look_turn_deg))
	_look_yaw = rotation.y + (turn if _rng.randf() < 0.5 else -turn)
	_looking = true
	_look_left = _rng.randf_range(def.look_min_s, maxf(def.look_min_s, def.look_max_s))


## Tire un but d'errance dans le disque wander_radius_m autour de _home, sur la terre ferme (voir wander_goal_ok).
## Quelques essais ; faux si aucun n'est valable (le monstre reste au repos).
func _pick_wander_goal() -> bool:
	if def.wander_radius_m <= 0.0 or def.wander_speed_factor <= 0.0 or def.move_speed <= 0.0:
		return false
	for _i in WANDER_GOAL_TRIES:
		var angle := _rng.randf_range(0.0, TAU)
		var radius := def.wander_radius_m * sqrt(_rng.randf())
		var goal := _home + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		if _flat_dist(goal) < minf(WANDER_MIN_GOAL_M, def.wander_radius_m):
			continue
		if wander_goal_ok(goal):
			_goal = goal
			return true
	return false


## But d'errance acceptable : dans la zone, hors mer et lac (avec marge), trajet sans pente excessive.
## Sans monde chargé, tout but de la zone est accepté.
func wander_goal_ok(goal: Vector3) -> bool:
	if _flat(goal - _home).length() > def.wander_radius_m + 0.001:
		return false
	var world := Game.get_world()
	if world == null:
		return true
	var wdef := Db.world()
	var sea := wdef.sea_level if wdef != null else -INF
	var from := global_position
	var dist := _flat(goal - from).length()
	var steps := maxi(1, ceili(dist / WANDER_PATH_STEP_M))
	var prev_h := from.y
	var step_len := dist / float(steps)
	for i in range(1, steps + 1):
		var p := from.lerp(goal, float(i) / float(steps))
		var h := world.height_at(p.x, p.z)
		if h < sea + WANDER_SHORE_MARGIN_M:
			return false
		if world.lake_edge_distance(p.x, p.z) < WANDER_LAKE_MARGIN_M:
			return false
		if absf(h - prev_h) > def.wander_max_slope * maxf(step_len, 0.5):
			return false
		prev_h = h
	return not _decor_on_path(world, from, goal)


## Un obstacle solide (tronc, rocher, bâtiment : World.solid_at) sur le trajet d'errance ? Les monstres se déplacent par
## position directe (pas de move_and_slide) : sans ce tri, ils traverseraient les décors solides en errant. Points tous
## les WANDER_DECOR_STEP_M, sonde de rayon ≤ WANDER_DECOR_PROBE_MAX_M (corps long du loup : sa largeur compte, pas sa
## longueur). Départ déjà dans un obstacle (apparu dans un tronc) : ignoré, pour pouvoir en sortir. La poursuite d'un
## joueur, elle, va droit (elle peut frôler un tronc).
func _decor_on_path(world: World, from: Vector3, goal: Vector3) -> bool:
	var r := clampf(body_radius() * 0.6, 0.2, WANDER_DECOR_PROBE_MAX_M)
	var dist := _flat(goal - from).length()
	var steps := maxi(1, ceili(dist / WANDER_DECOR_STEP_M))
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := from.lerp(goal, t)
		if _flat(p - from).length() <= r + body_radius():
			continue   # au départ (corps déjà là)
		if world.solid_at(p, r):
			return true
	return false


## Errance / retour : vrai quand le monstre n'avance plus vers son but (un joueur sur le trajet le plaque) depuis
## STALL_GIVE_UP_S ; le but est alors abandonné (repos). Jamais appelé en poursuite : un agressif colle sa cible.
func _stalled(goal: Vector3, delta: float) -> bool:
	var d := _flat_dist(goal)
	# Seuil plafonné à la moitié du chemin parcouru en errance pendant STALL_GIVE_UP_S : un monstre lent n'est pas « bloqué ».
	var progress := minf(STALL_PROGRESS_M, def.move_speed * def.wander_speed_factor * STALL_GIVE_UP_S * 0.5)
	if _stall_dist < 0.0 or d < _stall_dist - progress:
		_stall_dist = d
		_stall_s = 0.0
		return false
	_stall_s += delta
	if _stall_s < STALL_GIVE_UP_S:
		return false
	_stall_dist = -1.0
	return true


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Distance horizontale entre ce monstre et un point (les écarts de hauteur du terrain ne comptent pas).
func _flat_dist(pos: Vector3) -> float:
	return _flat(pos - global_position).length()


## Avance vers un but (à l'horizontale), reste posé sur le terrain, se tourne vers sa direction.
func _move_toward(goal: Vector3, speed: float, delta: float, sideways: bool = false) -> void:
	var to := _flat(goal - global_position)
	var d := to.length()
	if d < 0.001:
		return
	var dir := to / d
	var pos := global_position + dir * minf(speed * delta, d)
	pos = _keep_clear_of_players(pos)
	pos.y = _ground_y(pos)
	global_position = pos
	# Marche latérale (crabe) : le corps reste perpendiculaire à la direction du déplacement.
	_face(dir.rotated(Vector3.UP, _side_sign * PI * 0.5) if sideways else dir, delta)


## Les monstres se déplacent par position directe (pas de move_and_slide) : le blocage mutuel avec les joueurs est
## explicite. Une position qui entre dans le corps d'un joueur vivant est ramenée à la distance de contact, sans jamais
## le pousser (le joueur est piloté par son client). Le contact reste en deçà de la zone d'arrêt de poursuite
## (attack_range × ATTACK_STOP_FACTOR) pour qu'un monstre au contact puisse toujours frapper.
func _keep_clear_of_players(pos: Vector3) -> Vector3:
	var contact := contact_distance()
	if contact <= 0.0:
		return pos
	# Plusieurs joueurs au contact : la correction hors de l'un peut renvoyer dans l'autre, quelques passes bornées.
	for _pass in KEEP_CLEAR_PASSES:
		var moved := false
		for p: Player in Game.get_players():
			if p.health != null and p.health.is_dead():
				continue
			var away := _flat(pos - p.global_position)
			var dist := away.length()
			if dist >= contact - 0.0005:
				continue
			if dist < 0.001:
				away = _flat(global_position - p.global_position)
				dist = away.length()
				if dist < 0.001:
					continue
			var fixed := p.global_position + away / dist * contact
			pos.x = fixed.x
			pos.z = fixed.z
			moved = true
		if not moved:
			break
	return pos


## Distance centre à centre minimale entre ce monstre et un joueur vivant. Plafonnée sous la zone d'arrêt de poursuite
## seulement pour un monstre qui attaque (il doit pouvoir frapper au contact) ; un monstre sans attaque (feu follet,
## errant) garde la somme des rayons.
func contact_distance() -> float:
	var sum_r := Player.BODY_RADIUS_M + body_radius()
	if can_attack():
		return minf(sum_r, def.attack_range * ATTACK_STOP_FACTOR)
	return sum_r


## Un joueur vivant se tient sur ce point (dans la distance de contact) : le monstre ne peut pas l'atteindre.
func _goal_occupied(goal: Vector3) -> bool:
	var contact := contact_distance()
	for p: Player in Game.get_players():
		if p.health != null and p.health.is_dead():
			continue
		if _flat(goal - p.global_position).length() < contact:
			return true
	return false


## But atteint : à ARRIVE_DIST_M, ou bloqué à distance de contact par un joueur qui occupe le but.
func _goal_reached(goal: Vector3) -> bool:
	var d := _flat(goal - global_position).length()
	if d <= ARRIVE_DIST_M:
		return true
	return d <= ARRIVE_DIST_M + contact_distance() and _goal_occupied(goal)


## Rayon horizontal du corps, lu sur la forme de collision de la racine (pas de valeur par monstre en dur).
func body_radius() -> float:
	if _body_radius_m >= 0.0:
		return _body_radius_m
	_body_radius_m = 0.0
	for c: Node in get_children():
		if c is CollisionShape3D:
			var shape := (c as CollisionShape3D).shape
			if shape is CapsuleShape3D:
				_body_radius_m = (shape as CapsuleShape3D).radius
			elif shape is CylinderShape3D:
				_body_radius_m = (shape as CylinderShape3D).radius
			elif shape is SphereShape3D:
				_body_radius_m = (shape as SphereShape3D).radius
			elif shape is BoxShape3D:
				var size := (shape as BoxShape3D).size
				_body_radius_m = maxf(size.x, size.z) * 0.5
			break
	return _body_radius_m


func _ground_y(pos: Vector3) -> float:
	var world := Game.get_world()
	if world == null:
		if not _no_world_warned:
			_no_world_warned = true
			push_warning("Monster %s : aucun monde chargé, le monstre ne suit pas le terrain" % name)
		return pos.y
	return world.height_at(pos.x, pos.z)


## Tourne vers une direction horizontale (le visuel regarde vers −Z).
func _face(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(TURN_RATE * delta, 0.0, 1.0))


func _set_anim(state: StringName) -> void:
	if anim_state != state:
		anim_state = state


## Durée d'armement utilisable pour la vitesse de lecture ; un armement nul est une erreur de données.
func _windup_for_anim() -> float:
	if def.attack_windup_s <= 0.0:
		push_error("Monster %s : attack_windup_s ≤ 0 (« %s »), vitesse de lecture d'attaque laissée à 1" % [name, def.id])
		return ATTACK_IMPACT_T
	return def.attack_windup_s


# --- Mort et butin personnel (§14.2) -----------------------------------------------------------------

func _on_died(info: DamageInfo) -> void:
	if _dead:
		return
	_dead = true
	_state = State.DEAD
	_strike_pending = false
	_set_target(0)
	_set_anim(&"death")
	_disable_collision()
	_distribute_loot(info)
	_despawn_left = def.despawn_delay_s


## SERVEUR. Compte à rebours du cadavre (temps injectable : les tests appellent _physics_process avec un grand delta).
func _tick_corpse(delta: float) -> void:
	if _despawn_left < 0.0:
		return
	_despawn_left -= delta
	if _despawn_left <= 0.0:
		_despawn_left = -1.0
		_despawn()


func _despawn() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	Game.despawn_or_free(self)


func _distribute_loot(info: DamageInfo) -> void:
	var total := 0.0
	for v: Variant in _contrib.values():
		total += float(v)
	var killer := info.source_peer if info.source_peer > 0 and Game.get_player(info.source_peer) != null else 0
	var beneficiaries: Array[int] = []
	if total > 0.0:
		for k: Variant in _contrib.keys():
			var peer := int(k)
			if float(_contrib[k]) / total >= def.loot_share_threshold and Game.get_player(peer) != null:
				beneficiaries.append(peer)
	if killer != 0 and not beneficiaries.has(killer):
		beneficiaries.append(killer)
	for peer in beneficiaries:
		var is_killer := peer == killer
		var player := Game.get_player(peer)
		for rule: LootRule in def.loot:
			_roll_loot(rule, player, is_killer, info)
		var share := float(_contrib.get(peer, 0.0)) / total if total > 0.0 else 0.0
		var payload := {
			"monster_id": def.id,
			"killer": is_killer,
			"share": share,
			"card": info.source_card if is_killer else &"",
			"tags": info.tags.duplicate() if is_killer else [],
			"zone": info.zone if is_killer else &"",
		}
		Events.emit_game(&"monster_killed", peer, payload)


## Un tirage par bénéficiaire et par règle ; règle conditionnée au coup fatal : seulement pour le tueur.
func _roll_loot(rule: LootRule, player: Player, is_killer: bool, info: DamageInfo) -> void:
	if rule == null:
		push_error("Monster %s : règle de butin nulle (« %s »)" % [name, def.id])
		return
	if not rule.required_tags.is_empty() or rule.required_zone != &"":
		if not is_killer:
			return
		for t: StringName in rule.required_tags:
			if not info.tags.has(t):
				return
		if rule.required_zone != &"" and rule.required_zone != info.zone:
			return
	if rule.chance < 1.0 and _rng.randf() >= rule.chance:
		return
	if rule.count_max < rule.count_min:
		push_error("Monster %s : butin « %s » count_max < count_min, count_min utilisé" % [def.id, rule.card_id])
	var count := _rng.randi_range(rule.count_min, maxi(rule.count_min, rule.count_max))
	if count <= 0:
		return
	var added := player.book.add_card(rule.card_id, count, LOOT_SOURCE)
	if added < count:
		push_error("Monster %s : butin perdu pour le joueur %d, « %s » ×%d demandé, %d ajouté (carte inconnue ou livre plein)"
			% [def.id, player.peer_id, rule.card_id, count, added])


# --- Animation (§14.4) ---------------------------------------------------------------------------------

func _warn_anim(reason: String) -> void:
	if anim_warning_count > 0:
		return
	anim_warning_count += 1
	push_warning("Monster %s : %s (animations par défaut)" % [name, reason])


## Trouve l'AnimationPlayer du visuel (une fois), vérifie les animations obligatoires, règle la boucle de idle et run.
func _locate_anim() -> void:
	_anim_located = true
	_anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player == null:
		_warn_anim("aucun AnimationPlayer dans le visuel")
		return
	var missing := AnimSetup.prepare(_anim_player, REQUIRED_ANIMS, LOOPED_ANIMS)
	if not missing.is_empty():
		_warn_anim("animations obligatoires absentes : %s" % ", ".join(missing))
	if not _anim_player.animation_finished.is_connected(_on_anim_finished):
		_anim_player.animation_finished.connect(_on_anim_finished)


func _play_anim(state: StringName) -> void:
	if def == null or not is_inside_tree():
		return
	if not _anim_located:
		_locate_anim()
	_update_attack_warning(state)
	if state == &"death":
		_play_death()
		return
	if _anim_player == null:
		return
	var clip := anim_clip_for(state)
	if not _anim_player.has_animation(clip):
		return
	_anim_player.play(clip, -1.0, anim_speed_for(state))


## Clip joué pour un état : « walk » retombe sur « run » si le visuel n'a pas de clip de marche.
func anim_clip_for(state: StringName) -> StringName:
	if state == &"walk" and (_anim_player == null or not _anim_player.has_animation(&"walk")):
		return &"run"
	return state


## Vitesse de lecture d'un état, calculée de la même façon sur chaque pair à partir de la définition (rien de répliqué en plus).
func anim_speed_for(state: StringName) -> float:
	if state == &"attack":
		return ATTACK_IMPACT_T / _windup_for_anim()
	if state == &"walk" and anim_clip_for(state) == &"run":
		return def.wander_speed_factor
	return 1.0


## Tous les pairs : « ! » pendant l'armement si ce monstre vise le joueur local ; masqué à l'impact ou hors attaque.
## target_peer est répliqué avant anim_state (même paquet, ordre de la configuration de réplication).
func _update_attack_warning(state: StringName) -> void:
	if _warn_tween != null:
		_warn_tween.kill()
		_warn_tween = null
	if state != &"attack" or target_peer == 0 or target_peer != Net.local_id():
		if _warn_label != null:
			_warn_label.visible = false
		return
	if _warn_label == null:
		_warn_label = Label3D.new()
		_warn_label.name = "AttackWarning"
		_warn_label.text = WARN_TEXT
		_warn_label.font_size = WARN_FONT_SIZE
		_warn_label.outline_size = WARN_FONT_SIZE / 6
		_warn_label.modulate = WARN_COLOR
		_warn_label.outline_modulate = Color.BLACK
		_warn_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_warn_label.no_depth_test = true
		_warn_label.fixed_size = true
		_warn_label.pixel_size = WARN_PIXEL_SIZE
		_warn_label.shaded = false
		_warn_label.render_priority = 10
		_warn_label.outline_render_priority = 9
		add_child(_warn_label)
		_warn_label.position = Vector3(0.0, maxf((get_aim_point() - global_position).y, 0.0) * 2.0 + WARN_HEAD_MARGIN_M, 0.0)
	_warn_label.visible = true
	_warn_label.scale = Vector3.ONE * 1.6
	_warn_tween = create_tween()
	_warn_tween.tween_property(_warn_label, "scale", Vector3.ONE, 0.12)
	_warn_tween.tween_interval(maxf(_windup_for_anim() - 0.12, 0.0))
	_warn_tween.tween_callback(_warn_label.hide)


## Vrai si l'alerte d'attaque est affichée (lu par les tests).
func is_attack_warning_visible() -> bool:
	return _warn_label != null and _warn_label.visible


## Tous les pairs : un cadavre ne bloque plus personne (la mort n'est branchée sur Health.died que côté serveur ;
## les clients la voient par anim_state).
func _disable_collision() -> void:
	set_deferred("collision_layer", 0)
	for hb: Node in find_children("*", "Hurtbox", true, false):
		hb.set_deferred("collision_layer", 0)


func _play_death() -> void:
	_disable_collision()
	if _anim_player != null and _anim_player.has_animation(&"death"):
		_anim_player.play(&"death")
		return
	if _anim_player != null:
		_anim_player.stop()
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(visual, "rotation:z", DEATH_TILT_RAD, DEATH_SINK_S)
	tw.tween_property(visual, "scale:y", 0.3, DEATH_SINK_S)


func _on_hp_changed(hp: float, _max_hp: float) -> void:
	var dropped := hp < _last_hp - 0.0001
	_last_hp = hp
	if not dropped or hp <= 0.0 or anim_state == &"attack" or anim_state == &"death":
		return
	if not _anim_located:
		_locate_anim()
	if _anim_player != null and _anim_player.has_animation(&"hit"):
		_anim_player.play(&"hit")
		return
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var tw := create_tween()
	tw.tween_property(visual, "scale", HIT_SQUASH, HIT_SQUASH_S)
	tw.tween_property(visual, "scale", Vector3.ONE, HIT_SQUASH_S)


## Fin de hit : reprend l'animation de l'état courant.
func _on_anim_finished(anim_name: StringName) -> void:
	if anim_name == &"hit":
		_play_anim(anim_state)


## Cale chaque Hurtbox de zone spéciale sur le repère « zone_<zone> » du visuel (le modèle peut changer, §14.4).
func _align_zone_hurtboxes() -> void:
	for marker: Node in find_children("zone_*", "Marker3D", true, false):
		var zone := StringName(String(marker.name).trim_prefix("zone_"))
		for hb: Node in find_children("*", "Hurtbox", true, false):
			if (hb as Hurtbox).zone == zone:
				(hb as Hurtbox).global_position = (marker as Marker3D).global_position
