# Rôle : joueur (corps, composants, déplacement local, mort et réapparition) — ARCHI §8.
# Exécution : les deux ; déplacement par le client propriétaire, tout le reste décidé par le serveur.
class_name Player
extends CharacterBody3D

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
const RESPAWN_RETRY_S := 1.0              # serveur : nouvelle tentative de réapparition si la position est introuvable

var peer_id: int                          # = name.to_int(), fixé dans _enter_tree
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

## Test : remplace World.get_respawn_position (signature (site_id, kind) -> Vector3). Vide = Game.get_world().
var respawn_position_provider: Callable = Callable()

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


## SERVEUR → RPC vers le propriétaire.
func teleport(pos: Vector3) -> void:
	if not Net.is_server():
		push_error("Player.teleport : réservé au serveur (pair %d)" % peer_id)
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
func from_dict(d: Dictionary) -> void:
	if not Net.is_server():
		push_error("Player.from_dict : réservé au serveur (pair %d)" % peer_id)
		return
	rest_site = StringName(String(d.get("rest_site", "")))
	last_town = StringName(String(d.get("last_town", "")))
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
	var p: Variant = d.get("position")
	if p is Array and (p as Array).size() == 3:
		var a: Array = p
		var pos := Vector3(float(a[0]), float(a[1]), float(a[2]))
		global_position = pos
		sync_position = pos
		# OwnerSync (autorité = propriétaire) écraserait la position locale : le propriétaire doit la recevoir.
		teleport(pos)
	else:
		push_warning("Player.from_dict : position absente ou invalide (pair %d)" % peer_id)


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
	_server_validate_motion()
	if global_position.distance_to(sync_position) > REMOTE_SNAP_DISTANCE:
		global_position = sync_position
	else:
		var t := 1.0 - exp(-REMOTE_SMOOTHING * delta)
		global_position = global_position.lerp(sync_position, t)
	rotation.y = lerp_angle(rotation.y, sync_yaw, clampf(REMOTE_SMOOTHING * delta, 0.0, 1.0))


## Point d'extension anti-triche (non livré en v1, ARCHI §7.1) : le serveur y bornera la vitesse du
## joueur distant en comparant global_position et sync_position. Volontairement vide.
func _server_validate_motion() -> void:
	pass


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
		return
	if choice == &"tavern" and rest_site == &"":
		push_warning("Player._req_respawn : taverne refusée sans rest_site (joueur %d)" % peer_id)
		Game.notify(peer_id, "Tu ne t'es encore reposé dans aucune taverne.")
		return
	_respawn_or_retry(choice)


## SERVEUR : réapparition ; en cas d'échec (monde ou définition absents), le joueur n'est pas laissé sur l'écran
## de mort : nouvelle tentative au cimetière après RESPAWN_RETRY_S.
func _respawn_or_retry(choice: StringName) -> void:
	if _server_respawn(choice):
		return
	push_warning("Player : réapparition du joueur %d impossible, nouvelle tentative dans %.1f s" % [peer_id, RESPAWN_RETRY_S])
	get_tree().create_timer(RESPAWN_RETRY_S).timeout.connect(_on_respawn_timeout.bind(_death_serial))


## SERVEUR : réapparition effective ; renvoie faux si la position est introuvable.
func _server_respawn(choice: StringName) -> bool:
	if not Net.is_server():
		return false
	var site: StringName = rest_site if choice == &"tavern" else last_town
	var pos: Vector3
	if respawn_position_provider.is_valid():
		pos = respawn_position_provider.call(site, choice)
	else:
		var world := Game.get_world()
		if world == null:
			push_error("Player._server_respawn : monde introuvable (joueur %d)" % peer_id)
			return false
		pos = world.get_respawn_position(site, choice)
	var def := Db.world()
	if def == null:
		push_error("Player._server_respawn : aucune définition de monde (joueur %d)" % peer_id)
		return false
	_awaiting_respawn = false
	health.revive(def.tavern_hp_ratio if choice == &"tavern" else def.cemetery_hp_ratio)
	_cl_respawn.rpc_id(peer_id, pos)
	return true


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
