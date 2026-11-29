# Rôle : tests du contrôleur du joueur (déplacement, visée, blocage, téléportation, mort et réapparition) — ARCHI §8.
# Exécution : lanceur de tests headless, pair hors-ligne (id 1 = serveur ET propriétaire du joueur "1").
extends TestCase

var _player: Player
var _floor: StaticBody3D


func before_each() -> void:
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
