# Rôle : joueur (corps, composants, déplacement local, mort et réapparition) — ARCHI §8.
# Exécution : les deux ; déplacement par le client propriétaire, tout le reste décidé par le serveur.
class_name Player
extends CharacterBody3D

const BODY_RADIUS_M := 0.35               # rayon de la capsule de collision (player.tscn) ; les monstres s'arrêtent à cette distance
const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const TURN_SPEED := 12.0                  # rad/s, rotation du corps vers la direction de déplacement
const REMOTE_SMOOTHING := 15.0            # lissage de l'interpolation des joueurs distants
const REMOTE_SNAP_DISTANCE := 10.0        # au-delà : téléportation visuelle, pas d'interpolation
const JUMP_VELOCITY := 5.0
const ACTION_HOLD_S := 0.4                # durée pendant laquelle un geste (cast, attack) occupe anim_state (§8.3)
const _LOOPED_ANIMS: Array[StringName] = [&"idle", &"walk", &"sprint"]
const _REQUIRED_ANIMS: Array[StringName] = [&"idle", &"walk", &"sprint", &"cast", &"attack"]
const _FALL_DURATION_S := 0.5             # bascule du visuel à la mort quand l'animation death est absente
const _HAND_PRIORITY := 100               # après l'AnimationPlayer : HandAnchor lit hand_r de l'image courante
const RESPAWN_MAX_TRIES := 5              # serveur : essais de réapparition avant le repli sûr (spawn_site posé au sol, sinon origine)
const RESPAWN_RETRY_S := 1.0              # serveur : nouvelle tentative de réapparition si la position est introuvable
# Validation serveur du déplacement des joueurs distants (§7.1) : seaux de distance remplis au rythme permis.
const MOTION_SPEED_MARGIN := 1.25         # vitesse tolérée = move_speed de sprint (équipement compris) × marge
const MOTION_SLACK_M := 1.0               # jeu fixe des seaux (gigue réseau, marches)
const MOTION_WINDOW_S := 2.0              # crédit maximal accumulé (s) : un retard réseau de cette durée passe
const MOTION_MAX_FALL_SPEED := 60.0       # m/s, descente tolérée (chute libre)
const TELEPORT_GRACE_S := 1.0             # après une téléportation serveur : positions antérieures ignorées sans correction

var peer_id: int                         # = name.to_int(), fixé dans _enter_tree
var rest_site: StringName                 # ville de la dernière taverne où le joueur s'est reposé (&"" = aucune)
var last_town: StringName                 # dernière ville visitée (jamais vide : ville d'apparition au départ)

# Publiés par OwnerSync (autorité = propriétaire) ; les distants s'interpolent vers ces valeurs.
var sync_position: Vector3
var sync_yaw: float = 0.0
var anim_state: StringName = &"idle":
	set(value):
		anim_state = value
		_apply_anim(value, false)
var aim_dir: Vector3 = Vector3.FORWARD
var cast_card_id: StringName = &""        # purement visuel, publié par le propriétaire comme anim_state ; le serveur ne le lit pas

## Accroche de test (§8.2) : remplace World.get_respawn_position, signature (site_id, kind) -> Vector3 ; renvoyer
## World.NO_POSITION simule un site introuvable. Vide (défaut, jeu) = Game.get_world().
var respawn_position_provider: Callable = Callable()

## Accroche de test : horloge (µs) du crédit des seaux de déplacement ; vide = Time.get_ticks_usec.
var motion_clock_usec: Callable = Callable()

var _input_blocked: bool = false
var _dead_blocked: bool = false           # propriétaire : entrées coupées pendant l'écran de mort
var _ui_blocking: bool = false
var _awaiting_respawn: bool = false       # serveur : mort en attente de choix
var _death_serial: int = 0                # serveur : invalide les minuteries d'une mort précédente
var _action_active: bool = false          # propriétaire : un geste occupe anim_state
var _action_serial: int = 0               # invalide la minuterie d'un geste remplacé
var _move_anim: StringName = &"idle"      # propriétaire : état de déplacement courant (rendu à la fin d'un geste)
var _anim_player: AnimationPlayer
var _hand_r: Node3D
var _visual_sig: int = -1                 # signature des enfants de Visual : change quand le visuel est remplacé
var _anim_warned: bool = false            # un seul push_warning par joueur (AnimationPlayer ou animation absente)
var _hand_warned: bool = false            # idem pour hand_r
var _warning_count: int = 0
var _fall_tween: Tween
var _held_key: StringName = &""           # identifiant de la carte dont le held_visual est sous HandAnchor
var _motion_pos: Vector3                  # serveur : dernière position acceptée (ou imposée) du joueur distant
var _motion_grace_until_ms: int = 0       # serveur : fin de la grâce suivant une téléportation (Time.get_ticks_msec)
var _budget_h: float = 0.0                # serveur : distance horizontale encore permise (m)
var _budget_up: float = 0.0               # serveur : montée encore permise (m)
var _budget_down: float = 0.0             # serveur : descente encore permise (m)
var _budget_credit_usec: int = -1         # serveur : horloge du dernier crédit des seaux (-1 = aucun)
var _respawn_tries: int = 0               # serveur : échecs de réapparition de la mort courante

@onready var hurtbox: Hurtbox = $Hurtbox   # zone &"body" du joueur (§8) : cible des coups de monstre
@onready var health: Health = $Health
@onready var book: Book = $Book
@onready var equipment: Equipment = $Equipment
@onready var crafter: Crafter = $Crafter
@onready var interactor: Interactor = $Interactor
@onready var melee: MeleeAttack = $MeleeAttack
@onready var target_selector: TargetSelector = $TargetSelector
@onready var camera_rig: CameraRig = $CameraRig


func _enter_tree() -> void:
	if not String(name).is_valid_int():
		push_warning("Player : nom de nœud « %s » non numérique, peer_id = 0" % name)
	peer_id = String(name).to_int()
	# Configuration de réplication posée ICI, avant que les MultiplayerSynchronizer enfants n'entrent dans l'arbre :
	# posée dans _ready, elle arrive trop tard chez un client (le synchroniseur s'enregistre sans configuration →
	# « !sync->get_replication_config_ptr() », vu en G1 par tests/integration/test_multiplayer.gd).
	_configure_sync()
	var owner_sync := get_node_or_null("OwnerSync") as MultiplayerSynchronizer
	if owner_sync != null:
		owner_sync.set_multiplayer_authority(peer_id if peer_id > 0 else 1)


func _ready() -> void:
	sync_position = global_position
	sync_yaw = rotation.y
	_note_server_move(global_position)   # position d'apparition : référence de la validation du déplacement
	health.died.connect(_on_died)
	book.card_used.connect(_on_card_used)
	process_priority = _HAND_PRIORITY
	_ui_blocking = Events.is_ui_blocking()
	Events.ui_blocking_changed.connect(_on_ui_blocking_changed)
	if is_local():
		camera_rig.activate()


func is_local() -> bool:
	return peer_id > 0 and multiplayer.get_unique_id() == peer_id


func get_eye_position() -> Vector3:
	return global_position + Vector3(0.0, camera_rig.get_eye_height(), 0.0)


## {"origin": Vector3, "dir": Vector3} — rayon caméra, joueur local.
func get_aim() -> Dictionary:
	if not is_local() or not camera_rig.is_active():
		push_warning("Player.get_aim : réservé au joueur local (pair %d)" % peer_id)
		return {}
	return camera_rig.get_aim_ray()


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	_refresh_look_block()


## SERVEUR → RPC vers le propriétaire. Seule voie (avec la réapparition) pour déplacer un joueur de loin : la
## validation du déplacement (§7.1) prend pos comme nouvelle référence. Position non finie : refusée.
func teleport(pos: Vector3) -> void:
	if not Net.is_server():
		push_error("Player.teleport : réservé au serveur (pair %d)" % peer_id)
		return
	if not pos.is_finite():
		push_error("Player.teleport : position invalide %s refusée (pair %d)" % [pos, peer_id])
		return
	_note_server_move(pos)
	if peer_id != multiplayer.get_unique_id() and not multiplayer.get_peers().has(peer_id):
		push_warning("Player.teleport : pair %d non connecté, téléportation appliquée côté serveur seulement" % peer_id)
		return
	_cl_teleport.rpc_id(peer_id, pos)


## Délègue à equipment (les bonus temporaires s'y ajouteront sans changer cette signature).
func get_stat(stat: StringName, base: float) -> float:
	return equipment.get_stat(stat, base)


## PROPRIÉTAIRE. Joue un geste (&"cast" ou &"attack") pendant ACTION_HOLD_S, puis rend la main au déplacement.
## Pour &"cast", card_id désigne la carte tenue en main le temps du geste (cast_card_id, visuel seulement).
func play_action(action: StringName, card_id: StringName = &"") -> void:
	if not is_local():
		push_warning("Player.play_action : réservé au propriétaire (pair %d)" % peer_id)
		return
	if action != &"cast" and action != &"attack":
		push_error("Player.play_action : geste inconnu « %s » (joueur %d)" % [action, peer_id])
		return
	if _dead_blocked:
		return
	_action_serial += 1
	_action_active = true
	cast_card_id = card_id if action == &"cast" else &""
	anim_state = action
	_apply_anim(action, true)   # redemandé pendant le délai : rejoue
	get_tree().create_timer(ACTION_HOLD_S).timeout.connect(_end_action.bind(_action_serial))


## CLIENT : &"tavern" ou &"cemetery".
func request_respawn(choice: StringName) -> void:
	_req_respawn.rpc_id(1, choice)


## Position, hp, rest_site, last_town, book, equipment.
func to_dict() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"hp": health.hp,
		"rest_site": String(rest_site),
		"last_town": String(last_town),
		"book": book.to_dict(),
		"equipment": equipment.to_dict(),
	}


## SERVEUR. Ordre imposé : livre, puis équipement (validé contre le livre ; son signal changed recalcule
## Health.max_hp), puis PV bornés au max_hp courant, puis position (aussi poussée au propriétaire).
## rest_site / last_town inconnus de WorldDef (site supprimé) : écartés avec push_warning (rest_site → &"",
## last_town conservé). Sauvegardé mort (PV ≤ 0) : PV pleins et cimetière de last_town (§8.2), jamais bloqué.
func from_dict(d: Dictionary) -> void:
	if not Net.is_server():
		push_error("Player.from_dict : réservé au serveur (pair %d)" % peer_id)
		return
	rest_site = _loaded_site(d.get("rest_site", ""), "rest_site", &"")
	last_town = _loaded_site(d.get("last_town", ""), "last_town", last_town)
	if d.get("book") is Dictionary:
		book.from_dict(d["book"])
	else:
		push_warning("Player.from_dict : livre absent ou invalide (pair %d)" % peer_id)
	if d.get("equipment") is Dictionary:
		equipment.from_dict(d["equipment"])
	else:
		push_warning("Player.from_dict : équipement absent ou invalide (pair %d)" % peer_id)
	if d.has("hp"):
		# max_hp est désormais celui de l'équipement chargé : les PV sauvegardés n'en sortent jamais.
		health.hp = maxf(0.0, float(d["hp"]))
		health.set_max_hp(health.max_hp, false)   # hp = minf(hp, max_hp), émet hp_changed et diffuse
	if health.is_dead():
		# Déconnecté sur l'écran de mort : il revient au cimetière de sa dernière ville, PV pleins.
		_awaiting_respawn = false
		health.revive(1.0)
		var grave := _respawn_position(last_town, &"cemetery")
		if grave.is_finite():
			_place_loaded(grave)
			return
		push_error("Player.from_dict : cimetière introuvable pour le joueur %d mort à la sauvegarde, position sauvegardée gardée" % peer_id)
	var p: Variant = d.get("position")
	if p is Array and (p as Array).size() == 3:
		var a: Array = p
		var pos := Vector3(float(a[0]), float(a[1]), float(a[2]))
		if pos.is_finite():
			_place_loaded(pos)
			return
	push_warning("Player.from_dict : position absente ou invalide (pair %d)" % peer_id)


## SERVEUR : position chargée, locale et chez le propriétaire (OwnerSync, autorité propriétaire, l'écraserait).
func _place_loaded(pos: Vector3) -> void:
	global_position = pos
	sync_position = pos
	teleport(pos)


## SERVEUR : identifiant de site lu d'une sauvegarde ; fallback si vide ou inconnu de WorldDef (push_warning).
func _loaded_site(raw: Variant, field: String, fallback: StringName) -> StringName:
	var id := StringName(str(raw)) if raw != null else &""
	if id == &"":
		return fallback
	var def := Db.world()
	if def == null or def.find_site(id) == null:
		push_warning("Player.from_dict : %s « %s » inconnu de WorldDef, remplacé par « %s » (pair %d)" % [field, id, fallback, peer_id])
		return fallback
	return id


# --- Déplacement ---------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_local():
		_move_local(delta)
	else:
		_follow_remote(delta)


func _move_local(delta: float) -> void:
	var world := Game.get_world()
	if world != null and not world.is_loaded_at(global_position):
		# Terrain pas encore construit sous le joueur (apparition, téléportation) : on attend au lieu de tomber
		# sous le sol. Hors de toute terre (aucun chunk), le joueur reste aussi immobile : il n'y a pas de sol.
		velocity = Vector3.ZERO
		sync_position = global_position
		return
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	if not is_on_floor():
		velocity.y -= gravity * delta
	var can_act := not (_input_blocked or _dead_blocked or _ui_blocking)
	var wish := Vector3.ZERO
	var sprinting := false
	if can_act:
		var v := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		wish = camera_rig.get_yaw_basis() * Vector3(v.x, 0.0, v.y)
		sprinting = Input.is_action_pressed(&"sprint")
		if Input.is_action_just_pressed(&"jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY
	var speed := get_stat(&"move_speed", SPRINT_SPEED if sprinting else WALK_SPEED)
	velocity.x = wish.x * speed
	velocity.z = wish.z * speed
	if wish.length_squared() > 0.0001:
		var target_yaw := atan2(-wish.x, -wish.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(TURN_SPEED * delta, 0.0, 1.0))
	move_and_slide()
	if not is_on_floor():
		_move_anim = &"jump"
	elif wish.length_squared() > 0.0001:
		_move_anim = &"sprint" if sprinting else &"walk"
	else:
		_move_anim = &"idle"
	if not _action_active and not _dead_blocked:
		anim_state = _move_anim
	sync_position = global_position
	sync_yaw = rotation.y
	aim_dir = camera_rig.get_aim_ray()["dir"]


func _follow_remote(delta: float) -> void:
	_server_validate_motion(delta)
	if global_position.distance_to(sync_position) > REMOTE_SNAP_DISTANCE:
		global_position = sync_position
	else:
		var t := 1.0 - exp(-REMOTE_SMOOTHING * delta)
		global_position = global_position.lerp(sync_position, t)
	rotation.y = lerp_angle(rotation.y, sync_yaw, clampf(REMOTE_SMOOTHING * delta, 0.0, 1.0))


## SERVEUR, joueur distant, à chaque pas physique (ARCHI §7.1) : la position publiée par le client (sync_position)
## n'est acceptée que si l'écart depuis la dernière position acceptée tient dans trois seaux, remplis au rythme permis
## et plafonnés à MOTION_WINDOW_S : horizontal = move_speed de sprint × marge ; montée = même rythme (pentes) + hauteur
## de saut ; descente = chute libre. Écart refusé : sync_position ramenée à la position acceptée, push_warning, et
## téléportation du client vers elle. Pendant TELEPORT_GRACE_S après une téléportation serveur, les positions refusées
## (envoyées avant que le client ne la reçoive) sont ignorées sans correction.
func _server_validate_motion(delta: float) -> void:
	if not Net.is_server() or is_local():
		return
	var rate := get_stat(&"move_speed", SPRINT_SPEED) * MOTION_SPEED_MARGIN
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var jump_height := JUMP_VELOCITY * JUMP_VELOCITY / (2.0 * gravity)
	var credit := _motion_credit_s(delta)
	_budget_h = minf(_budget_h + rate * credit, rate * MOTION_WINDOW_S + MOTION_SLACK_M)
	_budget_up = minf(_budget_up + rate * credit, rate * MOTION_WINDOW_S + jump_height + MOTION_SLACK_M)
	_budget_down = minf(_budget_down + MOTION_MAX_FALL_SPEED * credit, MOTION_MAX_FALL_SPEED * MOTION_WINDOW_S + MOTION_SLACK_M)
	if sync_position == _motion_pos:
		return
	var move := sync_position - _motion_pos
	var h := Vector2(move.x, move.z).length()
	if sync_position.is_finite() and h <= _budget_h and move.y <= _budget_up and -move.y <= _budget_down:
		_budget_h -= h
		_budget_up -= maxf(move.y, 0.0)
		_budget_down -= maxf(-move.y, 0.0)
		_motion_pos = sync_position
		_motion_grace_until_ms = 0   # le client a rejoint la position imposée : fin de la grâce
		return
	var refused := sync_position
	sync_position = _motion_pos
	if Time.get_ticks_msec() < _motion_grace_until_ms:
		return
	push_warning("Player : déplacement refusé du joueur %d (%s → %s : %.1f m horizontal, %.1f m vertical), position corrigée"
			% [peer_id, _motion_pos, refused, h, move.y])
	teleport(_motion_pos)


## Temps réel écoulé depuis le dernier crédit, plafonné à MOTION_WINDOW_S : les paquets du client arrivent en temps
## réel, alors qu'après un gel du serveur le temps physique simulé est rattrapé sur quelques pas seulement.
func _motion_credit_s(delta: float) -> float:
	var now: int = motion_clock_usec.call() if motion_clock_usec.is_valid() else Time.get_ticks_usec()
	var credit := delta if _budget_credit_usec < 0 else float(now - _budget_credit_usec) / 1000000.0
	_budget_credit_usec = now
	return clampf(credit, 0.0, MOTION_WINDOW_S)


## Toute position imposée par le serveur (apparition, téléportation, réapparition) devient la référence de la
## validation du déplacement, avec une grâce pour les positions que le client a envoyées avant de la recevoir.
func _note_server_move(pos: Vector3) -> void:
	_motion_pos = pos
	_motion_grace_until_ms = Time.get_ticks_msec() + int(TELEPORT_GRACE_S * 1000.0)
	if not is_local():
		sync_position = pos


func _on_ui_blocking_changed(blocking: bool) -> void:
	_ui_blocking = blocking


func _refresh_look_block() -> void:
	if camera_rig.is_active():
		camera_rig.set_look_blocked(_input_blocked or _dead_blocked)


@rpc("authority", "call_local", "reliable")
func _cl_teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	sync_position = pos


# --- Réplication ---------------------------------------------------------------------------------

func _configure_sync() -> void:
	var owner_sync := get_node_or_null("OwnerSync") as MultiplayerSynchronizer
	if owner_sync != null and owner_sync.replication_config == null:
		var cfg := SceneReplicationConfig.new()
		for path: NodePath in [^":sync_position", ^":sync_yaw", ^":anim_state", ^":aim_dir"]:
			cfg.add_property(path)
			cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		cfg.add_property(^":cast_card_id")
		cfg.property_set_replication_mode(^":cast_card_id", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
		owner_sync.replication_config = cfg
	var server_sync := get_node_or_null("ServerSync") as MultiplayerSynchronizer
	if server_sync != null and server_sync.replication_config == null:
		var cfg2 := SceneReplicationConfig.new()
		for path: NodePath in [^"Health:hp", ^"Book:is_open", ^"Equipment:weapon_card_id"]:
			cfg2.add_property(path)
			cfg2.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
		server_sync.replication_config = cfg2


# --- Mort et réapparition (ARCHI §8.2) -----------------------------------------------------------

func _on_died(_info: DamageInfo) -> void:
	if not Net.is_server():
		return
	var def := Db.world()
	if def == null:
		push_error("Player._on_died : aucune définition de monde, réapparition impossible (joueur %d)" % peer_id)
		return
	_awaiting_respawn = true
	_respawn_tries = 0
	_death_serial += 1
	var serial := _death_serial
	var options := {
		"tavern": _site_label(def, rest_site),
		"cemetery": _site_label(def, last_town),
		"timeout_s": def.respawn_timeout_s,
	}
	_cl_death.rpc_id(peer_id, options)
	get_tree().create_timer(def.respawn_timeout_s).timeout.connect(_on_respawn_timeout.bind(serial))


## Nom d'affichage d'un site pour l'écran de mort ; "" si aucun site (taverne indisponible).
func _site_label(def: WorldDef, site_id: StringName) -> String:
	if site_id == &"":
		return ""
	var site := def.find_site(site_id)
	if site == null:
		push_error("Player : site « %s » inconnu de WorldDef (écran de mort du joueur %d)" % [site_id, peer_id])
		return String(site_id)
	return site.display_name


func _on_respawn_timeout(serial: int) -> void:
	if not _awaiting_respawn or serial != _death_serial:
		return
	_respawn_or_retry(&"cemetery")


@rpc("authority", "call_local", "reliable")
func _cl_death(options: Dictionary) -> void:
	_dead_blocked = true
	_action_active = false
	cast_card_id = &""
	anim_state = &"death"
	_refresh_look_block()
	Events.death_screen_requested.emit(options)


@rpc("any_peer", "call_local", "reliable")
func _req_respawn(choice: StringName) -> void:
	if not Net.is_server():
		return
	if Net.sender_id() != peer_id:
		push_warning("Player._req_respawn : pair %d n'est pas propriétaire du joueur %d" % [Net.sender_id(), peer_id])
		return
	if not _awaiting_respawn:
		push_warning("Player._req_respawn : joueur %d non mort, demande ignorée" % peer_id)
		return
	if choice != &"tavern" and choice != &"cemetery":
		push_warning("Player._req_respawn : choix inconnu « %s » (joueur %d)" % [choice, peer_id])
		_cl_respawn_refused.rpc_id(peer_id, "Choix de retour inconnu.")
		return
	if choice == &"tavern" and rest_site == &"":
		push_warning("Player._req_respawn : taverne refusée sans rest_site (joueur %d)" % peer_id)
		_cl_respawn_refused.rpc_id(peer_id, "Tu ne t'es encore reposé dans aucune taverne.")
		return
	_respawn_or_retry(choice)


## SERVEUR : réapparition ; en cas d'échec (monde ou définition absents, aucun site trouvable), le joueur n'est pas
## laissé sur l'écran de mort : il en est averti et une nouvelle tentative au cimetière part après RESPAWN_RETRY_S.
func _respawn_or_retry(choice: StringName) -> void:
	if _server_respawn(choice):
		_respawn_tries = 0
		return
	_respawn_tries += 1
	if _respawn_tries >= RESPAWN_MAX_TRIES:
		_respawn_tries = 0
		_server_respawn_fallback()
		return
	push_warning("Player : réapparition du joueur %d impossible, nouvelle tentative dans %.1f s" % [peer_id, RESPAWN_RETRY_S])
	_cl_respawn_refused.rpc_id(peer_id, "Retour impossible pour l'instant : nouvelle tentative au cimetière…")
	get_tree().create_timer(RESPAWN_RETRY_S).timeout.connect(_on_respawn_timeout.bind(_death_serial))


## SERVEUR : dernier recours après RESPAWN_MAX_TRIES échecs (données cassées) : WorldDef.spawn_site posé au sol si
## possible, sinon origine du monde au sol ; un seul push_error.
func _server_respawn_fallback() -> void:
	var def := Db.world()
	var pos := World.NO_POSITION
	var world := Game.get_world()
	if def != null and def.spawn_site != &"" and world != null:
		var site_pos := world.get_site_position(def.spawn_site)
		if site_pos.is_finite():
			pos = site_pos
	if not pos.is_finite():
		pos = world.snap_to_ground(Vector3.ZERO) if world != null else Vector3.ZERO
	push_error("Player : réapparition du joueur %d impossible après %d essais, repli sûr en %s" % [peer_id, RESPAWN_MAX_TRIES, pos])
	_awaiting_respawn = false
	health.revive(def.cemetery_hp_ratio if def != null else 0.5)
	_note_server_move(pos)
	_cl_respawn.rpc_id(peer_id, pos)


## SERVEUR : réapparition effective ; renvoie faux si aucune position n'est trouvable.
func _server_respawn(choice: StringName) -> bool:
	if not Net.is_server():
		return false
	var def := Db.world()
	if def == null:
		push_error("Player._server_respawn : aucune définition de monde (joueur %d)" % peer_id)
		return false
	var site: StringName = rest_site if choice == &"tavern" else last_town
	var pos := _respawn_position(site, choice)
	if not pos.is_finite():
		push_error("Player._server_respawn : aucune position de réapparition (%s de '%s', joueur %d)" % [choice, site, peer_id])
		return false
	_awaiting_respawn = false
	health.revive(def.tavern_hp_ratio if choice == &"tavern" else def.cemetery_hp_ratio)
	_note_server_move(pos)
	_cl_respawn.rpc_id(peer_id, pos)
	return true


## SERVEUR : position de réapparition (kind = &"tavern" | &"cemetery") du site ; site introuvable → même lieu de
## WorldDef.spawn_site ; World.NO_POSITION si aucun des deux ne l'est.
func _respawn_position(site: StringName, kind: StringName) -> Vector3:
	var pos := _query_respawn_position(site, kind)
	if pos.is_finite():
		return pos
	var def := Db.world()
	if def == null or def.spawn_site == &"" or def.spawn_site == site:
		return World.NO_POSITION
	push_warning("Player : site « %s » introuvable pour le joueur %d, repli sur « %s »" % [site, peer_id, def.spawn_site])
	return _query_respawn_position(def.spawn_site, kind)


func _query_respawn_position(site: StringName, kind: StringName) -> Vector3:
	if respawn_position_provider.is_valid():
		return respawn_position_provider.call(site, kind)
	var world := Game.get_world()
	if world == null:
		push_error("Player : monde introuvable, position de réapparition inconnue (joueur %d)" % peer_id)
		return World.NO_POSITION
	return world.get_respawn_position(site, kind)


@rpc("authority", "call_local", "reliable")
func _cl_respawn_refused(text: String) -> void:
	Events.respawn_refused.emit(text)


@rpc("authority", "call_local", "reliable")
func _cl_respawn(pos: Vector3) -> void:
	_cl_teleport(pos)
	_dead_blocked = false
	anim_state = &"idle"
	_refresh_look_block()
	Events.death_screen_closed.emit()


# --- Animation et arme en main (ARCHI §8.3) -------------------------------------------------------

func _process(_delta: float) -> void:
	_follow_hand()
	_refresh_held()


func _on_card_used(card_id: StringName) -> void:
	var def := _find_card(card_id)
	if def == null or def.equip_slot != CardDef.Slot.NONE or def.use_mode == CardDef.UseMode.EQUIP:
		return   # équiper n'est pas un lancer
	play_action(&"cast", card_id)


func _end_action(serial: int) -> void:
	if serial != _action_serial or not _action_active:
		return
	_action_active = false
	cast_card_id = &""
	if not _dead_blocked:
		anim_state = _move_anim


## Refait les caches de l'AnimationPlayer et de hand_r si le visuel a été remplacé.
func _refresh_visual_refs() -> void:
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var sig := 0
	for c: Node in visual.get_children():
		sig = sig * 31 + c.get_instance_id()
	if sig == _visual_sig:
		return
	_visual_sig = sig
	_anim_player = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_hand_r = visual.find_child("hand_r", true, false) as Node3D
	_check_visual()


func _check_visual() -> void:
	if _anim_player == null:
		_warn_anim("Player : visuel sans AnimationPlayer (joueur %d)" % peer_id)
	else:
		var missing: Array[String] = []
		for a: StringName in _REQUIRED_ANIMS:
			if not _anim_player.has_animation(a):
				missing.append(String(a))
		if not missing.is_empty():
			_warn_anim("Player : animations obligatoires absentes (%s) (joueur %d)" % [", ".join(missing), peer_id])
		for a: StringName in _LOOPED_ANIMS:
			if _anim_player.has_animation(a):
				_anim_player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	if _hand_r == null and not _hand_warned:
		_hand_warned = true
		_warning_count += 1
		push_warning("Player : visuel sans nœud hand_r, HandAnchor reste en place (joueur %d)" % peer_id)


func _warn_anim(text: String) -> void:
	if _anim_warned:
		return
	_anim_warned = true
	_warning_count += 1
	push_warning(text)


## Joue l'animation du même nom sur l'AnimationPlayer du visuel ; force = rejouer depuis le début.
func _apply_anim(state: StringName, force: bool) -> void:
	if not is_inside_tree():
		return
	_refresh_visual_refs()
	var anim_name := state
	if state == &"death":
		if _anim_player == null or not _anim_player.has_animation(&"death"):
			_fall_visual(true)
			return
	elif state == &"jump" and (_anim_player == null or not _anim_player.has_animation(&"jump")):
		anim_name = &"idle"
	_fall_visual(false)
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if not force and _anim_player.current_animation == anim_name and _anim_player.is_playing():
		return
	_anim_player.play(anim_name)
	if force:
		_anim_player.seek(0.0, true)


## Mort sans animation death : le visuel bascule par interpolation ; tout autre état le redresse.
func _fall_visual(fallen: bool) -> void:
	var visual := get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var target := -PI / 2.0 if fallen else 0.0
	var running := _fall_tween != null and _fall_tween.is_valid()
	if not running and is_equal_approx(visual.rotation.x, target):
		return
	if running:
		_fall_tween.kill()
	_fall_tween = create_tween()
	_fall_tween.tween_property(visual, "rotation:x", target, _FALL_DURATION_S)


func _follow_hand() -> void:
	_refresh_visual_refs()
	if _hand_r != null and is_instance_valid(_hand_r):
		($HandAnchor as Marker3D).global_transform = _hand_r.global_transform


## HandAnchor montre le held_visual du lancer en cours, sinon celui de l'arme équipée.
func _refresh_held() -> void:
	var key: StringName = &""
	if cast_card_id != &"":
		var cast_def := _find_card(cast_card_id)
		if cast_def != null and cast_def.held_visual != null:
			key = cast_card_id
	if key == &"":
		key = equipment.weapon_card_id
	if key == _held_key:
		return
	_held_key = key
	var anchor := $HandAnchor as Marker3D
	for c: Node in anchor.get_children():
		anchor.remove_child(c)
		c.queue_free()
	if key == &"":
		return
	var def := _find_card(key)
	if def == null or def.held_visual == null:
		return
	anchor.add_child(def.held_visual.instantiate())


## Carte par identifiant, sans erreur si elle est inconnue (la valeur peut venir du réseau).
func _find_card(id: StringName) -> CardDef:
	for c: CardDef in Db.all_cards():
		if c.id == id:
			return c
	return null
