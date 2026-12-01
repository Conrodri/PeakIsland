# Rôle : tests de l'IA d'idle des monstres — marche (walk) et vitesse de lecture, but d'errance dans la zone et sur la
# terre, regard autour pendant le repos, immobilité du pantin (ARCHI §14).
# Exécution : tests (pair hors-ligne, serveur).
extends "res://tests/monsters/monster_test_base.gd"

const LOUP_SCENE := "res://systems/monsters/loup/loup.tscn"


func _def_copy(id: StringName, base: StringName = &"loup") -> MonsterDef:
	var d := (Db.monster(base) as MonsterDef).duplicate() as MonsterDef
	d.id = id
	Db.register_test_def(d)
	return d


func _spawn_def(d: MonsterDef, x: float, z: float) -> Monster:
	return Game.spawn_entity(LOUP_SCENE, Transform3D(Basis(), ground(x, z)), {"monster_id": d.id}) as Monster


func test_wander_plays_walk_at_wander_speed_and_moves_slowly() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 130.0, 100.0)
	m._state = Monster.State.WANDER
	m._goal = m.global_position + Vector3(8.0, 0.0, 0.0)
	var start := m.global_position
	await wait_physics_frames(30)
	assert_eq(m.anim_state, &"walk", "errance = walk")
	var expected := m.def.move_speed * m.def.wander_speed_factor * 0.5
	assert_true(absf(m.global_position.distance_to(start) - expected) < 0.6, "avance à move_speed x facteur")
	assert_true(absf(m._anim_player.get_playing_speed() - m.def.wander_speed_factor) < 0.001, "lecture au rythme de la marche")


func test_remote_peer_computes_same_walk_speed_from_def() -> void:
	var d := _def_copy(&"loup_pair")
	d.wander_speed_factor = 0.4
	var m := _spawn_def(d, 100.0, 100.0)
	place(player, FAR_M, FAR_M)
	m.anim_state = &"walk"   # ce que la réplication fait chez un pair distant
	assert_eq(m.anim_clip_for(&"walk"), &"run", "pas de clip walk : run ralenti")
	assert_true(absf(m._anim_player.get_playing_speed() - 0.4) < 0.001, "vitesse de lecture déduite de la définition")
	m.anim_state = &"run"
	assert_true(absf(m._anim_player.get_playing_speed() - 1.0) < 0.001, "run à pleine vitesse")


func test_return_keeps_run() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 130.0, 100.0)
	m.global_position += Vector3(-8.0, 0.0, 0.0)
	m._state = Monster.State.RETURN
	await wait_physics_frames(3)
	assert_eq(m.anim_state, &"run")


func test_wander_goals_stay_in_zone_and_on_land() -> void:
	var world := Game.get_world()
	var wdef := Db.world()
	for spot: Vector2 in [Vector2(100.0, 100.0), Vector2(-300.0, 200.0), Vector2(400.0, -250.0)]:
		var d := _def_copy(&"loup_zone")
		d.wander_radius_m = 20.0
		var m := _spawn_def(d, spot.x, spot.y)
		place(player, FAR_M, FAR_M)
		for i in range(40):
			if not m._pick_wander_goal():
				continue
			var g := m._goal
			assert_true(Vector3(g.x - m._home.x, 0.0, g.z - m._home.z).length() <= d.wander_radius_m + 0.01, "but dans la zone")
			assert_true(world.height_at(g.x, g.z) >= wdef.sea_level + Monster.WANDER_SHORE_MARGIN_M, "but sur la terre")
		Game.despawn_entity(m)


func test_pick_gives_up_with_zero_radius() -> void:
	var d := _def_copy(&"loup_nul")
	d.wander_radius_m = 0.0
	var m := _spawn_def(d, 100.0, 100.0)
	place(player, FAR_M, FAR_M)
	assert_false(m._pick_wander_goal(), "rayon nul : repos")


func test_goal_outside_zone_is_rejected() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, FAR_M, FAR_M)
	assert_false(m.wander_goal_ok(m._home + Vector3(m.def.wander_radius_m + 5.0, 0.0, 0.0)), "hors zone")


func test_goal_in_sea_is_rejected() -> void:
	var world := Game.get_world()
	var wdef := Db.world()
	var sea_pt := Vector3.ZERO
	var found := false
	for r in range(500, 6000, 250):
		for a in range(0, 360, 30):
			var x := cos(deg_to_rad(a)) * r
			var z := sin(deg_to_rad(a)) * r
			if world.height_at(x, z) < wdef.sea_level:
				sea_pt = Vector3(x, 0.0, z)
				found = true
				break
		if found:
			break
	if not found:
		return   # monde d'essai sans mer atteignable : rien à vérifier
	var d := _def_copy(&"loup_mer")
	d.wander_radius_m = 5.0
	var s := _spawn_def(d, sea_pt.x, sea_pt.z)
	place(player, FAR_M, FAR_M)
	assert_false(s.wander_goal_ok(s._home + Vector3(2.0, 0.0, 0.0)), "but en mer refusé")
	assert_false(s._pick_wander_goal(), "tout tirage rejeté : repos")


func test_rest_looks_around_and_rotation_is_replicated() -> void:
	var d := _def_copy(&"loup_regard")
	d.rest_min_s = 100.0
	d.rest_max_s = 100.0
	d.look_min_s = 0.05
	d.look_max_s = 0.1
	var m := _spawn_def(d, 100.0, 100.0)
	place(player, 130.0, 100.0)
	var home := m.global_position
	var yaw0 := m.rotation.y
	var turned := false
	for i in range(120):
		await wait_physics_frames(1)
		if absf(angle_difference(yaw0, m.rotation.y)) > 0.3:
			turned = true
			break
	assert_true(turned, "se tourne pendant le repos")
	assert_eq(m._state, Monster.State.REST)
	assert_true(m.global_position.distance_to(home) < 0.01, "ne bouge pas")
	assert_eq(m.anim_state, &"idle")
	var cfg := (m.get_node("Sync") as MultiplayerSynchronizer).replication_config
	assert_true(cfg.has_property(^":rotation"), "rotation répliquée")


func test_no_look_when_disabled() -> void:
	var d := _def_copy(&"loup_fixe")
	d.rest_min_s = 100.0
	d.rest_max_s = 100.0
	d.look_max_s = 0.0
	var m := _spawn_def(d, 100.0, 100.0)
	place(player, 130.0, 100.0)
	var yaw0 := m.rotation.y
	await wait_physics_frames(60)
	assert_eq(m.rotation.y, yaw0)


func test_stationary_never_moves_nor_turns() -> void:
	var m := spawn_monster(&"pantin", 100.0, 100.0)
	place(player, 130.0, 100.0)
	var home := m.global_position
	var yaw0 := m.rotation.y
	await wait_physics_frames(60)
	assert_true(m.global_position.distance_to(home) < 0.01)
	assert_eq(m.rotation.y, yaw0)
	assert_eq(m.anim_state, &"idle")


func test_per_monster_tuning_comes_from_data() -> void:
	var wolf := Db.monster(&"loup") as MonsterDef
	var golem := Db.monster(&"golem_de_pierre") as MonsterDef
	var tree := Db.monster(&"monstre_arbre") as MonsterDef
	var crab := Db.monster(&"crabe") as MonsterDef
	assert_true(wolf.wander_radius_m > golem.wander_radius_m and golem.wander_radius_m > tree.wander_radius_m)
	assert_true(wolf.rest_max_s < golem.rest_min_s and golem.rest_max_s < tree.rest_max_s)
	assert_true(crab.wander_sideways)
	assert_true((Db.monster(&"feu_follet") as MonsterDef).rest_max_s < 1.0, "feu follet flotte en continu")
