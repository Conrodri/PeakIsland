# Rôle : tests de T12 — MonsterSpawner : apparition dans le rayon, réapparition après respawn_s, only_night
# (rien de jour, apparition de nuit, disparition à l'aube).
# Exécution : tests (pair hors-ligne, serveur). Spawners posés loin du joueur (IA des monstres inactive).
extends "res://tests/monsters/monster_test_base.gd"

const DAY := 0.1      # jour (nuit sur [0,7 ; 1[)
const NIGHT := 0.9


func before_each() -> void:
	super.before_each()
	place(player, 0.0, 0.0)
	Game.set_time_of_day(DAY)


## manual : le spawner n'avance que par tick(delta) appelé par le test (temps injecté, aucune attente réelle).
func _spawner(monster_id: StringName, count: int, only_night: bool, respawn_s: float = 90.0, manual: bool = false) -> MonsterSpawner:
	var s := MonsterSpawner.new()
	s.monster_id = monster_id
	s.count = count
	s.radius = 6.0
	s.respawn_s = respawn_s
	s.only_night = only_night
	s.position = Vector3(FAR_M, 0.0, FAR_M)
	add_child(s)
	if manual:
		s.set_physics_process(false)
	return s


func _monsters(id: StringName) -> Array[Monster]:
	var out: Array[Monster] = []
	for n: Node in get_tree().get_nodes_in_group(Monster.GROUP):
		var m := n as Monster
		if m != null and m.def.id == id and not m.is_queued_for_deletion() and not m.health.is_dead():
			out.append(m)
	return out


func test_spawns_count_monsters_within_radius() -> void:
	var s := _spawner(&"loup", 3, false)
	await wait_physics_frames(3)
	var ms := _monsters(&"loup")
	assert_eq(ms.size(), 3)
	for m: Monster in ms:
		var d := Vector2(m.global_position.x - s.global_position.x, m.global_position.z - s.global_position.z).length()
		assert_true(d <= s.radius + 0.01, "dans le rayon (%.1f m)" % d)
		assert_eq(m.def.id, &"loup")
	assert_true(String((ms[0] as Monster)._spawner_id) != "", "spawner_id transmis")


func test_respawns_after_respawn_s() -> void:
	var s := _spawner(&"loup", 1, false, 90.0, true)
	s.tick(0.0)
	var first := _monsters(&"loup")[0]
	hit_body(first, 500.0, [&"melee"], 1)
	s.tick(1.0)
	assert_eq(_monsters(&"loup").size(), 0, "mort constatée, respawn_s pas écoulé")
	s.tick(88.0)
	assert_eq(_monsters(&"loup").size(), 0, "89 s sur 90")
	s.tick(1.5)
	var again := _monsters(&"loup")
	assert_eq(again.size(), 1, "réapparu après respawn_s")
	assert_true(again[0] != first)


func test_despawned_monster_respawns_without_delay() -> void:
	var s := _spawner(&"loup", 1, false, 90.0, true)
	s.tick(0.0)
	var first := _monsters(&"loup")[0]
	Game.despawn_entity(first)
	await wait_frames(2)
	s.tick(0.0)
	assert_eq(_monsters(&"loup").size(), 1, "disparu (pas mort) : réapparition immédiate")


func test_only_night_nothing_by_day() -> void:
	_spawner(&"feu_follet", 2, true)
	await wait_physics_frames(5)
	assert_eq(_monsters(&"feu_follet").size(), 0, "rien de jour")


func test_only_night_spawns_at_night_and_despawns_at_dawn() -> void:
	_spawner(&"feu_follet", 2, true)
	await wait_physics_frames(3)
	assert_eq(_monsters(&"feu_follet").size(), 0)
	Game.set_time_of_day(NIGHT)
	assert_true(Game.is_night())
	await wait_physics_frames(3)
	assert_eq(_monsters(&"feu_follet").size(), 2, "apparition de nuit")
	Game.set_time_of_day(DAY)
	assert_false(Game.is_night())
	await wait_physics_frames(3)
	assert_eq(_monsters(&"feu_follet").size(), 0, "disparition à l'aube")
	Game.set_time_of_day(NIGHT)
	await wait_physics_frames(3)
	assert_eq(_monsters(&"feu_follet").size(), 2, "réapparition la nuit suivante")


func test_unknown_monster_id_is_an_error_and_disables_the_spawner() -> void:
	begin_expect_errors()
	_spawner(&"inexistant", 1, false)
	await wait_physics_frames(3)
	end_expect_errors(1)
	assert_eq(get_tree().get_nodes_in_group(Monster.GROUP).size(), 0)


func test_radius_zero_is_a_fixed_point_with_spawner_yaw() -> void:
	# Pantin du tutoriel : radius ≤ 0 → position exacte (au sol) et lacet du spawner, à chaque apparition.
	var s := _spawner(&"pantin", 1, false)
	s.radius = 0.0
	s.rotation.y = 1.2
	await wait_physics_frames(3)
	var ms := _monsters(&"pantin")
	assert_eq(ms.size(), 1)
	if ms.size() != 1:
		return
	var m := ms[0]
	assert_true(Vector2(m.global_position.x - s.global_position.x, m.global_position.z - s.global_position.z).length() < 0.001,
			"au point du spawner")
	assert_true(absf(m.global_position.y - Game.get_world().height_at(s.global_position.x, s.global_position.z)) < 0.01, "au sol")
	assert_true(absf(wrapf(m.global_rotation.y - 1.2, -PI, PI)) < 0.001, "lacet du spawner (%.3f)" % m.global_rotation.y)


func test_empty_scene_path_is_one_error_then_disabled() -> void:
	var d := MonsterDef.new()
	d.id = &"sans_scene"
	d.max_hp = 10.0
	Db.register_test_def(d)
	var s := _spawner(&"sans_scene", 1, false, 1.0, true)
	begin_expect_errors()
	for i in range(5):
		s.tick(2.0)   # sans correctif : une erreur à chaque tick
	var n := end_expect_errors(1)
	assert_eq(n, 1, "une seule erreur, puis spawner désactivé")
	assert_eq(get_tree().get_nodes_in_group(Monster.GROUP).size(), 0)
