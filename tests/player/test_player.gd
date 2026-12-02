# Rôle : tests du contrôleur du joueur (déplacement, visée, blocage, téléportation, mort et réapparition) — ARCHI §8.
# Exécution : lanceur de tests headless, pair hors-ligne (id 1 = serveur ET propriétaire du joueur "1").
extends TestCase

var _player: Player
var _floor: StaticBody3D
var _catcher: WarningCatcher


## Capture les push_warning (le lanceur ne compte que les erreurs).
class WarningCatcher extends Logger:
	var _mutex := Mutex.new()
	var _messages: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_messages.append("%s %s" % [code, rationale])
		_mutex.unlock()

	func messages() -> Array[String]:
		_mutex.lock()
		var out := _messages.duplicate()
		_mutex.unlock()
		return out


func _warned(fragments: Array[String]) -> bool:
	for m: String in _catcher.messages():
		var all := true
		for f: String in fragments:
			if not m.contains(f):
				all = false
				break
		if all:
			return true
	return false


func before_each() -> void:
	_catcher = WarningCatcher.new()
	OS.add_logger(_catcher)
	_floor = StaticBody3D.new()
	_floor.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	cs.shape = box
	cs.position = Vector3(0, -1, 0)
	_floor.add_child(cs)
	add_child(_floor)
	_player = (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	_player.name = "1"
	add_child(_player)
	await wait_physics_frames(3)


func after_each() -> void:
	OS.remove_logger(_catcher)
	for a: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(a)


func _run_frames(n: int) -> float:
	var start := _player.global_position
	await wait_physics_frames(n)
	return Vector2(_player.global_position.x - start.x, _player.global_position.z - start.z).length()


func test_peer_id_and_authority() -> void:
	assert_eq(_player.peer_id, 1)
	assert_true(_player.is_local())
	var os := _player.get_node("OwnerSync") as MultiplayerSynchronizer
	assert_eq(os.get_multiplayer_authority(), 1)
	assert_eq(os.replication_config.get_properties().size(), 5)
	var ss := _player.get_node("ServerSync") as MultiplayerSynchronizer
	assert_eq(ss.replication_config.get_properties().size(), 3)


func test_walk_two_seconds() -> void:
	Input.action_press(&"move_forward")
	var d := await _run_frames(120)
	assert_true(absf(d - 10.0) <= 1.0, "marche 2 s ≈ 10 m, obtenu %f" % d)


func test_sprint_two_seconds() -> void:
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var d := await _run_frames(120)
	assert_true(absf(d - 16.0) <= 1.6, "sprint 2 s ≈ 16 m, obtenu %f" % d)


func test_aim_is_unit() -> void:
	_player.camera_rig.yaw = 0.7
	_player.camera_rig.pitch = -0.4
	var aim := _player.get_aim()
	assert_true(aim.has("origin") and aim.has("dir"))
	assert_true(absf((aim["dir"] as Vector3).length() - 1.0) < 0.0001)


func test_input_blocked_stops_motion() -> void:
	_player.set_input_blocked(true)
	Input.action_press(&"move_forward")
	var d := await _run_frames(60)
	assert_true(d < 0.01, "immobile, obtenu %f" % d)
	_player.set_input_blocked(false)
	d = await _run_frames(60)
	assert_true(d > 1.0, "repart après déblocage")


func test_teleport_moves() -> void:
	_player.teleport(Vector3(30, 0, -20))
	assert_true(_player.global_position.distance_to(Vector3(30, 0, -20)) < 0.01)


func test_eye_position_is_local_height_when_camera_top_level() -> void:
	assert_true(_player.camera_rig.top_level, "caméra active = rig top_level")
	_player.global_position = Vector3(0, 30, 0)
	await wait_frames(2)
	var h := _player.get_eye_position().y - _player.global_position.y
	assert_true(absf(h - 1.6) < 0.05, "hauteur des yeux ~1,6 m au-dessus du joueur, obtenu %.2f" % h)


## Monde d'essai : deux villes nommées, délai et ratios de réapparition de WorldDef (§8.2).
func _register_world(timeout_s: float = 15.0) -> WorldDef:
	var def := WorldDef.new()
	def.respawn_timeout_s = timeout_s
	def.spawn_site = &"ville_a"
	var biome := BiomeDef.new()
	for pair: Array in [[&"ville_a", "Ville A"], [&"ville_b", "Ville B"]]:
		var site := SiteDef.new()
		site.id = pair[0]
		site.display_name = pair[1]
		site.is_town = true
		biome.sites.append(site)
	def.biomes.append(biome)
	Db.register_test_def(def)
	return def


func _arm_respawn(rest: StringName, timeout_s: float = 15.0) -> Array:
	_register_world(timeout_s)
	_player.last_town = &"ville_a"
	_player.rest_site = rest
	_player.health.max_hp = 100.0
	_player.health.hp = 0.0
	var seen: Array = []
	_player.respawn_position_provider = func(site: StringName, kind: StringName) -> Vector3:
		seen.append([site, kind])
		return Vector3(50, 0, 50) if kind == &"cemetery" else Vector3(-50, 0, -50)
	return seen


func test_death_cemetery_choice() -> void:
	var seen := _arm_respawn(&"")
	var opts: Array = []
	var cb := func(o: Dictionary) -> void: opts.append(o)
	Events.death_screen_requested.connect(cb)
	_player.health.died.emit(DamageInfo.new())
	Events.death_screen_requested.disconnect(cb)
	assert_eq(opts.size(), 1)
	assert_eq((opts[0] as Dictionary)["timeout_s"], 15.0)
	assert_eq((opts[0] as Dictionary)["tavern"], "")
	assert_eq((opts[0] as Dictionary)["cemetery"], "Ville A", "nom d'affichage du site (SiteDef)")
	_player.request_respawn(&"cemetery")
	assert_eq(seen[0], [&"ville_a", &"cemetery"])
	assert_true(_player.global_position.distance_to(Vector3(50, 0, 50)) < 0.01)
	assert_eq(_player.health.hp, 50.0)


func test_tavern_refused_without_rest_site() -> void:
	_arm_respawn(&"")
	_player.health.died.emit(DamageInfo.new())
	var before := _player.global_position
	_player.request_respawn(&"tavern")
	assert_true(_player.global_position.is_equal_approx(before), "pas de déplacement")
	assert_eq(_player.health.hp, 0.0)
	assert_true(_player._awaiting_respawn, "toujours en attente")


func test_tavern_with_rest_site_full_hp() -> void:
	_arm_respawn(&"ville_b")
	var opts: Array = []
	var cb := func(o: Dictionary) -> void: opts.append(o)
	Events.death_screen_requested.connect(cb)
	_player.health.died.emit(DamageInfo.new())
	Events.death_screen_requested.disconnect(cb)
	assert_eq((opts[0] as Dictionary)["tavern"], "Ville B", "taverne proposée sous son nom")
	_player.request_respawn(&"tavern")
	assert_true(_player.global_position.distance_to(Vector3(-50, 0, -50)) < 0.01)
	assert_eq(_player.health.hp, 100.0)


func test_respawn_ratios_come_from_world_def() -> void:
	_arm_respawn(&"ville_b")
	var def := Db.world()
	def.tavern_hp_ratio = 0.8
	def.cemetery_hp_ratio = 0.25
	_player.health.died.emit(DamageInfo.new())
	_player.request_respawn(&"cemetery")
	assert_eq(_player.health.hp, 25.0, "cimetière : cemetery_hp_ratio")
	_player.health.hp = 0.0
	_player.health.died.emit(DamageInfo.new())
	_player.request_respawn(&"tavern")
	assert_eq(_player.health.hp, 80.0, "taverne : tavern_hp_ratio")


func test_timeout_goes_to_cemetery() -> void:
	_arm_respawn(&"ville_b", 0.2)
	_player.health.died.emit(DamageInfo.new())
	await wait_seconds(0.5)
	assert_true(_player.global_position.distance_to(Vector3(50, 0, 50)) < 0.01)
	assert_eq(_player.health.hp, 50.0)


func test_to_from_dict() -> void:
	_register_world()
	_player.global_position = Vector3(1, 2, 3)
	_player.rest_site = &"ville_b"
	_player.last_town = &"ville_a"
	_player.health.hp = 77.0
	var d := _player.to_dict()
	_player.global_position = Vector3.ZERO
	_player.rest_site = &""
	_player.health.hp = 1.0
	_player.from_dict(d)
	assert_true(_player.global_position.distance_to(Vector3(1, 2, 3)) < 0.01)
	assert_eq(_player.rest_site, &"ville_b")
	assert_eq(_player.last_town, &"ville_a")
	assert_eq(_player.health.hp, 77.0)


func _json_round_trip(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d, "", true, true)) as Dictionary


## Sauvegarde à PV pleins avec un équipement max_hp : rechargés = max_hp, jamais au-dessus (le max_hp de
## l'équipement est appliqué avant les PV).
func test_from_dict_full_hp_with_max_hp_equipment_never_above_max() -> void:
	var amulet := CardDef.new()
	amulet.id = &"t_amulette_pv"
	amulet.display_name = "Amulette d'essai"
	amulet.use_mode = CardDef.UseMode.EQUIP
	amulet.equip_slot = CardDef.Slot.AMULET
	amulet.stat_mods = {&"max_hp": 30.0}
	Db.register_test_def(amulet)
	var base := _player.health.max_hp
	assert_eq(_player.book.add_card(&"t_amulette_pv"), 1)
	var uid := _player.book.uid_for_card(&"t_amulette_pv")
	assert_true(_player.equipment.toggle(uid))
	assert_eq(_player.health.max_hp, base + 30.0)
	assert_eq(_player.health.hp, base + 30.0, "PV pleins avant sauvegarde")
	var d := _json_round_trip(_player.to_dict())
	# État d'un joueur qui vient d'apparaître : sans équipement, PV pleins au max de base.
	_player.equipment.unequip_uid(uid)
	assert_eq(_player.health.max_hp, base)
	assert_eq(_player.health.hp, base)
	_player.from_dict(d)
	assert_eq(_player.equipment.get_uid(CardDef.Slot.AMULET), _player.book.uid_for_card(&"t_amulette_pv"))
	assert_eq(_player.health.max_hp, base + 30.0)
	assert_eq(_player.health.hp, base + 30.0, "PV rechargés = max_hp")
	# PV sauvegardés au-delà du max (fichier altéré) : bornés.
	d["hp"] = 500.0
	_player.from_dict(d)
	assert_eq(_player.health.hp, _player.health.max_hp, "jamais au-dessus du max_hp")


## La position chargée passe par teleport (RPC _cl_teleport vers le propriétaire) : sinon OwnerSync la
## remplacerait par celle d'apparition. En pair hors-ligne le propriétaire est local : _cl_teleport s'exécute
## ici (vitesse remise à zéro, sync_position = position sauvegardée).
func test_from_dict_teleports_owner_to_saved_position() -> void:
	var d := _json_round_trip(_player.to_dict())
	d["position"] = [12.0, 0.5, -7.0]
	_player.velocity = Vector3(3.0, 0.0, 0.0)
	_player.from_dict(d)
	var saved := Vector3(12.0, 0.5, -7.0)
	assert_true(_player.global_position.distance_to(saved) < 0.01, "position = sauvegardée")
	assert_true(_player.sync_position.distance_to(saved) < 0.01, "sync_position = sauvegardée")
	assert_eq(_player.velocity, Vector3.ZERO, "_cl_teleport exécuté chez le propriétaire")


# --- T20 : mort, réapparition, rechargement (R2 S2/S3, R3 A7, 10, 12, 13) --------------------------

func _kill(p: Player) -> void:
	p.health.hp = p.health.max_hp   # _arm_respawn pose hp = 0 : un coup sur un mort ne réémet pas died
	var info := DamageInfo.new()
	info.amount = 100000.0
	p.health.apply_damage(info)


## B4 : la Hurtbox du joueur est exposée par le contrat (§8), plus cherchée par son nom.
func test_hurtbox_is_public() -> void:
	assert_not_null(_player.hurtbox)
	assert_eq(_player.hurtbox, _player.get_node("Hurtbox"))


## A7 : demande au nom d'un autre joueur (expéditeur 1, propriétaire 2) : ni soin ni téléportation.
func test_req_respawn_from_non_owner_ignored() -> void:
	_register_world()
	var other := (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	other.name = "2"
	other.position = Vector3(3, 0, 3)
	add_child(other)
	var calls: Array = []
	other.respawn_position_provider = func(_s: StringName, _k: StringName) -> Vector3:
		calls.append(1)
		return Vector3(50, 0, 50)
	other.last_town = &"ville_a"
	other.health.hp = 0.0
	other._awaiting_respawn = true
	var before := other.global_position
	other._req_respawn(&"cemetery")
	assert_true(_warned(["Player._req_respawn : demande du pair 1 refusée (propriétaire 2)"]), "refus journalisé")
	assert_eq(other.health.hp, 0.0, "pas de soin")
	assert_true(other._awaiting_respawn, "toujours en attente")
	assert_true(calls.is_empty(), "aucune position calculée")
	assert_true(other.global_position.is_equal_approx(before), "pas de déplacement")


## A7 : choix inconnu : refusé, journalisé, signalé à l'écran de mort, le joueur reste mort.
func test_req_respawn_unknown_choice_refused() -> void:
	_arm_respawn(&"ville_b")
	_kill(_player)
	var refused: Array[String] = []
	var cb := func(t: String) -> void: refused.append(t)
	Events.respawn_refused.connect(cb)
	_player.request_respawn(&"hotel")
	Events.respawn_refused.disconnect(cb)
	assert_true(_warned(["choix inconnu", "hotel"]))
	assert_eq(refused.size(), 1, "refus envoyé au propriétaire")
	assert_true(_player.health.is_dead())
	assert_true(_player._awaiting_respawn)


## A7 : la taverne refusée sans repos est signalée à l'écran de mort (Events.respawn_refused).
func test_tavern_refusal_reaches_death_screen() -> void:
	_arm_respawn(&"")
	_kill(_player)
	var refused: Array[String] = []
	var cb := func(t: String) -> void: refused.append(t)
	Events.respawn_refused.connect(cb)
	_player.request_respawn(&"tavern")
	Events.respawn_refused.disconnect(cb)
	assert_eq(refused.size(), 1)
	assert_true(refused[0].contains("taverne"), refused[0] if not refused.is_empty() else "")


## A7 : demande quand VIVANT (exploit de soin / téléportation gratuits) : ignorée.
func test_req_respawn_while_alive_neither_heals_nor_teleports() -> void:
	var seen := _arm_respawn(&"ville_b")
	_player.health.hp = 30.0
	var before := _player.global_position
	_player.request_respawn(&"tavern")
	_player.request_respawn(&"cemetery")
	assert_eq(_player.health.hp, 30.0, "pas de soin")
	assert_true(_player.global_position.is_equal_approx(before), "pas de téléportation")
	assert_true(seen.is_empty(), "aucune position calculée")
	assert_true(_warned(["non mort"]))


## A7 : double demande : seule la première s'applique.
func test_req_respawn_twice_only_first_applies() -> void:
	var seen := _arm_respawn(&"ville_b")
	_kill(_player)
	_player.request_respawn(&"cemetery")
	assert_eq(_player.health.hp, 50.0)
	_player.health.hp = 40.0
	_player.global_position = Vector3(7, 0, 7)
	_player.request_respawn(&"tavern")
	assert_eq(seen.size(), 1, "une seule réapparition")
	assert_eq(_player.health.hp, 40.0, "seconde demande : ni soin")
	assert_true(_player.global_position.is_equal_approx(Vector3(7, 0, 7)), "ni téléportation")


## R3 12 : réapparition impossible (aucune position) : refus signalé, nouvelle tentative après RESPAWN_RETRY_S.
func test_failed_respawn_retries_after_delay() -> void:
	_arm_respawn(&"")
	var ready: Array[bool] = [false]
	_player.respawn_position_provider = func(_s: StringName, _k: StringName) -> Vector3:
		return Vector3(50, 0, 50) if ready[0] else World.NO_POSITION
	_kill(_player)
	var refused: Array[String] = []
	var cb := func(t: String) -> void: refused.append(t)
	Events.respawn_refused.connect(cb)
	begin_expect_errors()
	_player.request_respawn(&"cemetery")
	end_expect_errors(1)
	Events.respawn_refused.disconnect(cb)
	assert_true(_player.health.is_dead(), "toujours mort")
	assert_true(_player._awaiting_respawn, "toujours en attente")
	assert_eq(refused.size(), 1, "réapparition différée signalée")
	ready[0] = true
	await wait_seconds(Player.RESPAWN_RETRY_S + 0.4)
	assert_false(_player.health.is_dead(), "nouvelle tentative réussie")
	assert_true(_player.global_position.distance_to(Vector3(50, 0, 50)) < 0.01, "au cimetière")


## Données cassées (aucun site trouvable) : essais plafonnés, puis repli sûr avec un seul push_error.
func test_respawn_retries_capped_then_safe_fallback() -> void:
	_arm_respawn(&"")
	_player.respawn_position_provider = func(_s: StringName, _k: StringName) -> Vector3:
		return World.NO_POSITION
	_kill(_player)
	begin_expect_errors()
	for i in range(Player.RESPAWN_MAX_TRIES):
		_player._respawn_or_retry(&"cemetery")
	end_expect_errors(Player.RESPAWN_MAX_TRIES)   # un push_error par essai de _server_respawn + un pour le repli
	assert_false(_player.health.is_dead(), "repli sûr : joueur ressuscité")
	assert_false(_player._awaiting_respawn, "plus en attente")
	assert_true(_player.global_position.is_finite(), "position finie")


## R2 S3 : site de réapparition introuvable : repli sur le même lieu de WorldDef.spawn_site.
func test_unknown_site_falls_back_to_spawn_site() -> void:
	var seen := _arm_respawn(&"ville_b")
	_player.respawn_position_provider = func(site: StringName, kind: StringName) -> Vector3:
		seen.append([site, kind])
		return World.NO_POSITION if site == &"ville_b" else Vector3(-9, 0, -9)
	_kill(_player)
	_player.request_respawn(&"tavern")
	assert_eq(seen, [[&"ville_b", &"tavern"], [&"ville_a", &"tavern"]], "repli sur spawn_site")
	assert_true(_player.global_position.distance_to(Vector3(-9, 0, -9)) < 0.01)
	assert_false(_player.health.is_dead())
	assert_true(_warned(["repli", "ville_a"]))


## R3 13 : deux morts rapprochées : l'échéance de la première ne fait pas réapparaître la seconde.
func test_stale_death_timer_ignored() -> void:
	_arm_respawn(&"")
	_kill(_player)
	var first := _player._death_serial
	_player.request_respawn(&"cemetery")
	assert_false(_player.health.is_dead())
	_player.global_position = Vector3(1, 0, 1)
	_kill(_player)
	var second := _player._death_serial
	assert_true(second != first, "nouvelle mort, nouveau numéro")
	_player._on_respawn_timeout(first)
	assert_true(_player.health.is_dead(), "échéance périmée ignorée")
	assert_true(_player.global_position.is_equal_approx(Vector3(1, 0, 1)))
	_player._on_respawn_timeout(second)
	assert_false(_player.health.is_dead(), "échéance de la mort courante : cimetière")
	assert_true(_player.global_position.distance_to(Vector3(50, 0, 50)) < 0.01)


## R3 12 : mort pendant un lancer, livre ouvert, en dialogue : geste effacé, livre inutilisable, dialogue fermé.
func test_death_during_cast_open_book_and_dialogue() -> void:
	_arm_respawn(&"")
	_player.health.hp = 100.0
	_player.book.set_open(true)
	_player.interactor.begin_dialogue(&"t20_pnj", &"debut")
	_player.play_action(&"cast", &"t20_carte")
	assert_eq(_player.cast_card_id, &"t20_carte")
	_kill(_player)
	assert_eq(_player.cast_card_id, &"", "geste effacé")
	assert_eq(_player.anim_state, &"death")
	assert_true(_player._dead_blocked, "entrées coupées")
	assert_eq(_player.book._server_use(1, _player.get_eye_position(), Vector3.FORWARD, 0), &"dead", "livre ouvert mais inutilisable")
	await wait_frames(2)
	assert_eq(_player.interactor.get_dialogue_npc_id(), &"", "dialogue fermé par le serveur")
	_player.request_respawn(&"cemetery")
	assert_false(_player._dead_blocked, "entrées rendues après réapparition")
	assert_eq(_player.anim_state, &"idle")


## R2 S2 / R3 10 : joueur sauvegardé mort : rechargé au cimetière de last_town, PV pleins, jamais bloqué.
func test_from_dict_dead_player_respawns_at_cemetery_full_hp() -> void:
	var seen := _arm_respawn(&"ville_b")
	_player.health.hp = 0.0
	_player.global_position = Vector3(3, 0, 3)
	var d := _player.to_dict()
	assert_eq(float(d["hp"]), 0.0, "précondition : sauvegardé mort")
	_player.from_dict(d)
	assert_eq(seen, [[&"ville_a", &"cemetery"]], "cimetière de last_town")
	assert_eq(_player.health.hp, _player.health.max_hp, "PV pleins")
	assert_false(_player.health.is_dead())
	assert_false(_player._awaiting_respawn)
	assert_true(_player.global_position.distance_to(Vector3(50, 0, 50)) < 0.01, "au cimetière")
	assert_true(_player.sync_position.distance_to(Vector3(50, 0, 50)) < 0.01)
	assert_eq(_player.rest_site, &"ville_b", "point de repos conservé")


## R2 S3 : rest_site / last_town d'un site supprimé : écartés avec avertissement (taverne indisponible,
## dernière ville = celle d'apparition déjà posée).
func test_from_dict_drops_deleted_sites() -> void:
	_register_world()
	_player.last_town = &"ville_a"
	var d := _player.to_dict()
	d["rest_site"] = "ville_rasee"
	d["last_town"] = "ville_engloutie"
	_player.from_dict(d)
	assert_eq(_player.rest_site, &"", "taverne d'un site supprimé : aucune")
	assert_eq(_player.last_town, &"ville_a", "dernière ville inconnue : ville courante gardée")
	assert_true(_warned(["rest_site", "ville_rasee"]))
	assert_true(_warned(["last_town", "ville_engloutie"]))


# --- T20 : validation serveur du déplacement (R1 B11, §7.1) ---------------------------------------

## Joueur distant (pair 2 : le serveur hors-ligne valide son déplacement), grâce d'apparition écoulée.
func _remote() -> Player:
	var p := (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	p.name = "2"
	p.position = Vector3(5, 0, 5)
	add_child(p)
	await wait_physics_frames(3)
	p._motion_grace_until_ms = 0
	return p


func test_motion_far_jump_corrected() -> void:
	var other := await _remote()
	var start := other._motion_pos
	other.sync_position = start + Vector3(40, 0, 0)
	await wait_physics_frames(1)
	assert_true(other.sync_position.is_equal_approx(start), "position ramenée à la dernière acceptée")
	assert_true(_warned(["déplacement refusé", "joueur 2"]), "correction journalisée")
	assert_true(other._motion_grace_until_ms > Time.get_ticks_msec(), "client téléporté (grâce relancée)")
	await wait_physics_frames(3)
	assert_true(other.global_position.distance_to(start) < 0.5, "le serveur ne suit pas la position refusée")


## Gel du serveur : le temps réel avance sans pas physique simulé ; un déplacement légitime (sprint pendant le gel)
## n'est pas refusé, un vrai téléport l'est toujours.
func test_motion_after_server_freeze_accepted() -> void:
	var other := await _remote()
	var now: Array[int] = [0]
	other.motion_clock_usec = func() -> int: return now[0]
	other._server_validate_motion(0.0166)   # amorce l'horloge
	var start := other._motion_pos
	now[0] += 1500000                        # gel de 1,5 s : un seul pas physique de 16 ms rattrape
	var dist := Player.SPRINT_SPEED * 1.4
	other.sync_position = start + Vector3(dist, 0, 0)
	other._server_validate_motion(0.0166)
	assert_true(other._motion_pos.is_equal_approx(start + Vector3(dist, 0, 0)), "déplacement légitime accepté après gel")
	assert_false(_warned(["déplacement refusé"]), "aucune correction")
	now[0] += 60000000                       # gel de 60 s : crédit plafonné à MOTION_WINDOW_S
	var before := other._motion_pos
	other.sync_position = before + Vector3(200, 0, 0)
	other._server_validate_motion(0.0166)
	assert_true(other.sync_position.is_equal_approx(before), "vrai téléport refusé malgré le gel")
	assert_true(_warned(["déplacement refusé"]))


func test_motion_flying_and_non_finite_corrected() -> void:
	var other := await _remote()
	var start := other._motion_pos
	other.sync_position = start + Vector3(0, 30, 0)
	await wait_physics_frames(1)
	assert_true(other.sync_position.is_equal_approx(start), "montée de 30 m refusée")
	other._motion_grace_until_ms = 0
	other.sync_position = Vector3(NAN, 0, 0)
	await wait_physics_frames(1)
	assert_true(other.sync_position.is_equal_approx(start), "position non finie refusée")


func test_motion_sprint_accepted() -> void:
	var other := await _remote()
	var start := other._motion_pos
	var step := Vector3(Player.SPRINT_SPEED / 60.0, 0, 0)   # sprint à 60 pas physiques par seconde
	for i in range(60):
		other.sync_position = other.sync_position + step
		await wait_physics_frames(1)
	assert_true(other._motion_pos.is_equal_approx(start + step * 60.0), "une seconde de sprint acceptée : %s" % other._motion_pos)
	assert_false(_warned(["déplacement refusé"]), "aucune correction")


## Téléportation serveur légitime : les positions envoyées avant réception (ancienne position) sont ignorées sans
## correction, la nouvelle est acceptée dès que le client la publie.
func test_motion_server_teleport_not_rejected() -> void:
	var other := await _remote()
	var start := other._motion_pos
	var dest := start + Vector3(120, 0, -80)
	other.teleport(dest)
	assert_true(other.sync_position.is_equal_approx(dest), "le serveur adopte la destination")
	other.sync_position = start                       # paquet parti avant la téléportation
	await wait_physics_frames(1)
	assert_true(other.sync_position.is_equal_approx(dest), "ancienne position ignorée")
	other.sync_position = dest + Vector3(0.1, 0, 0)   # le client a reçu la téléportation
	await wait_physics_frames(1)
	assert_true(other._motion_pos.is_equal_approx(dest + Vector3(0.1, 0, 0)), "nouvelle position acceptée")
	assert_false(_warned(["déplacement refusé"]), "aucune correction")
