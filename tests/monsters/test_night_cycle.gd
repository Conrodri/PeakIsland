# Rôle : cycle jour/nuit vu des spawners de nuit (T20) — le temps qui PASSE (horloge à temps injecté) fait apparaître les
# monstres de nuit puis les fait disparaître à l'aube ; test_monster_spawner.gd couvre le même cas avec set_time_of_day.
# Exécution : tests (pair hors-ligne, serveur) ; monde de test de net_test_base (cycle de 100 s, nuit sur [0,7 ; 1[).
extends "res://tests/monsters/monster_test_base.gd"


func _night_spawner(count: int) -> MonsterSpawner:
	var s := MonsterSpawner.new()
	s.monster_id = &"feu_follet"
	s.count = count
	s.radius = 6.0
	s.only_night = true
	s.position = Vector3(FAR_M, 0.0, FAR_M)
	add_child(s)
	return s


func _wisps() -> Array[Monster]:
	var out: Array[Monster] = []
	for n: Node in get_tree().get_nodes_in_group(Monster.GROUP):
		var m := n as Monster
		if m != null and m.def.id == &"feu_follet" and not m.is_queued_for_deletion() and not m.health.is_dead():
			out.append(m)
	return out


func test_nightfall_then_dawn_by_passing_time() -> void:
	place(player, 0.0, 0.0)
	Game.set_time_of_day(0.69)
	_night_spawner(2)
	await wait_physics_frames(4)
	assert_eq(_wisps().size(), 0, "0,69 : jour, rien")
	Game._clock_ticks_ms -= 2000   # +0,02 → 0,71 : la nuit tombe d'elle-même
	assert_true(Game.is_night())
	await wait_physics_frames(4)
	assert_eq(_wisps().size(), 2, "la nuit venue par le temps qui passe, les feux follets apparaissent")
	Game._clock_ticks_ms -= 30000   # +0,30 → 1,01 → 0,01 : l'aube, après minuit
	assert_false(Game.is_night())
	await wait_physics_frames(4)
	assert_eq(_wisps().size(), 0, "à l'aube (minuit passé), ils disparaissent")
	Game._clock_ticks_ms -= 70000   # 0,71 de nouveau
	assert_true(Game.is_night())
	await wait_physics_frames(4)
	assert_eq(_wisps().size(), 2, "ils reviennent la nuit suivante")
