# Rôle : tests de T12 — menace, cible, meute, laisse, mise à l'échelle des PV (ARCHI §14.1, §14.3).
# Exécution : tests (pair hors-ligne, serveur). Joueurs d'essai figés ; coups portés par DamageInfo.source_peer.
extends "res://tests/monsters/monster_test_base.gd"

const STONE: Array[StringName] = [&"projectile", &"stone"]


func test_zero_damage_hit_on_cyclops_targets_the_attacker() -> void:
	var m := spawn_monster(&"cyclope", 100.0, 100.0)
	place(player, 130.0, 100.0)   # 30 m : hors aggro_range (16), dans les 80 m
	assert_eq(hit_body(m, 50.0, STONE, 1), 0.0, "coup à 0")
	assert_eq(m.get_threat(1), 1.0, "un coup à 0 vaut 1 de menace")
	assert_eq(m.get_engaged_peers(), [1] as Array[int])
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 1, "le cyclope vise l'attaquant")


func test_aggressive_monster_with_empty_table_takes_nearest_player() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var b := add_player(2)
	place(player, 108.0, 100.0)
	place(b, 100.0, 106.0)
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 2, "le plus proche dans aggro_range")
	assert_eq(m.get_threat(2), 0.0, "inscrit avec une menace 0")


func test_wander_monster_ignores_players_until_hit() -> void:
	var m := spawn_monster(&"feu_follet", 100.0, 100.0)   # WANDER
	place(player, 101.0, 100.0)
	await wait_physics_frames(5)
	assert_eq(m.target_peer, 0)
	assert_true(m.get_engaged_peers().is_empty())


func test_biggest_damage_takes_aggro_with_hysteresis() -> void:
	var m := spawn_monster(&"monstre_arbre", 100.0, 100.0)
	var b := add_player(2)
	place(player, 135.0, 100.0)
	place(b, 100.0, 135.0)   # même distance (35 m, hors aggro)
	hit_body(m, 10.0, STONE, 1)
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 1)
	hit_body(m, 10.5, STONE, 2)   # 10,5 < 10 × 1,10 + marge : pas de changement
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 1, "moins de 10 % d'écart : on garde la cible")
	hit_body(m, 30.0, STONE, 2)
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 2, "le plus gros dégât prend l'aggro")
	assert_eq(m.get_threat(2), 40.5)


func test_pack_engages_wolves_within_pack_radius_only() -> void:
	var w1 := spawn_monster(&"loup", 100.0, 100.0)
	var near := spawn_monster(&"loup", 108.0, 100.0)    # 8 m ≤ 12
	var far := spawn_monster(&"loup", 130.0, 100.0)     # 30 m > 12
	place(player, 100.0, 175.0)   # 75 m : joueur actif mais loin
	hit_body(w1, 1.0, STONE, 1)
	assert_true(w1.get_engaged_peers().has(1))
	assert_true(near.get_engaged_peers().has(1), "le loup proche s'engage")
	assert_false(far.get_engaged_peers().has(1), "le loup lointain non")
	assert_eq(near.get_threat(1), 0.0, "inscrit à 0 par la meute")


func test_leash_resets_hp_table_and_returns_home() -> void:
	var m := spawn_monster(&"monstre_arbre", 100.0, 100.0)   # leash 40
	place(player, 130.0, 100.0)
	hit_body(m, 30.0, STONE, 1)
	assert_true(m.health.hp < m.health.max_hp)
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 1)
	place(player, 170.0, 100.0)   # 70 m du monstre : au-delà de leash_range
	await wait_physics_frames(3)
	assert_eq(m.health.hp, m.health.max_hp, "soin complet")
	assert_true(m.get_engaged_peers().is_empty(), "table vidée")
	assert_eq(m.get_threat(1), 0.0)
	assert_eq(m.target_peer, 0)


func test_leash_when_all_players_are_far_snaps_home_and_resets() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var home := m.global_position
	place(player, 130.0, 100.0)
	hit_body(m, 5.0, STONE, 1)
	await wait_physics_frames(2)
	m.global_position += Vector3(6.0, 0.0, 0.0)
	place(player, 100.0 + FAR_M, 100.0)   # plus aucun joueur à moins de 80 m
	await wait_physics_frames(3)
	assert_true(m.get_engaged_peers().is_empty())
	assert_eq(m.health.hp, m.health.max_hp)
	assert_true(m.global_position.distance_to(home) < 0.01, "revenu au point d'origine")


func test_monster_walks_back_to_origin_after_leash() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var home := m.global_position
	place(player, 130.0, 100.0)
	hit_body(m, 5.0, STONE, 1)
	await wait_physics_frames(2)
	m.global_position += Vector3(5.0, 0.0, 0.0)
	place(player, 100.0 + 70.0, 100.0)   # 65 m du monstre : actif mais au-delà de la laisse
	for i in range(240):
		await wait_physics_frames(1)
		if Vector2(m.global_position.x - home.x, m.global_position.z - home.z).length() <= Monster.ARRIVE_DIST_M:
			break
	assert_true(Vector2(m.global_position.x - home.x, m.global_position.z - home.z).length() <= Monster.ARRIVE_DIST_M + 0.2,
		"retour au point d'origine")
	assert_eq(m.target_peer, 0)


func test_second_engaged_player_scales_max_hp_and_keeps_ratio() -> void:
	var m := spawn_monster(&"monstre_arbre", 100.0, 100.0)   # 80 PV
	var b := add_player(2)
	place(player, 135.0, 100.0)
	place(b, 100.0, 135.0)
	hit_body(m, 40.0, STONE, 1)
	assert_eq(m.health.max_hp, 80.0, "un seul engagé : PV max de base")
	assert_eq(m.health.hp, 40.0)
	m.add_threat(2, 0.0)
	assert_eq(m.health.max_hp, 120.0, "×1,5 avec un joueur de plus")
	assert_eq(m.health.hp, 60.0, "toujours 50 %")
	m.add_threat(2, 5.0)
	assert_eq(m.health.max_hp, 120.0, "pas de nouveau palier")
	# abandon : retour à la base
	place(player, 100.0 + FAR_M, 100.0)
	place(b, 100.0 + FAR_M, 135.0)
	await wait_physics_frames(3)
	assert_eq(m.health.max_hp, 80.0, "base à l'abandon")
	assert_eq(m.health.hp, 80.0)


func test_threat_api_rejects_unknown_player() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	m.add_threat(99, 5.0)
	assert_true(m.get_engaged_peers().is_empty())
	assert_eq(m.get_threat(99), 0.0)


func test_dead_target_is_replaced_by_the_next_one() -> void:
	var m := spawn_monster(&"monstre_arbre", 100.0, 100.0)
	var b := add_player(2)
	place(player, 135.0, 100.0)
	place(b, 100.0, 135.0)
	hit_body(m, 10.0, STONE, 1)
	hit_body(m, 30.0, STONE, 2)
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 2, "le plus gros dégât")
	begin_expect_errors()   # le pair 2 n'existe pas en session hors-ligne : les RPC de son livre échouent
	b.health.apply_damage(make_info(1000000.0, [], 0))
	end_expect_errors(0)
	assert_true(b.health.is_dead())
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 1, "cible morte : cible suivante de la table")
	player.health.apply_damage(make_info(1000000.0, [], 0))
	await wait_physics_frames(2)
	assert_eq(m.target_peer, 0, "plus aucune cible vivante")


func test_disconnected_player_leaves_the_table_and_scaling_follows_the_leash() -> void:
	var m := spawn_monster(&"monstre_arbre", 100.0, 100.0)   # 80 PV
	var b := add_player(2)
	place(player, 135.0, 100.0)
	place(b, 100.0, 135.0)
	hit_body(m, 10.0, STONE, 1)
	hit_body(m, 10.0, STONE, 2)
	assert_eq(m.health.max_hp, 120.0, "deux engagés")
	b.free()
	await wait_physics_frames(2)
	assert_eq(m.get_engaged_peers(), [1] as Array[int], "le déconnecté a quitté la table")
	assert_eq(m.get_threat(2), 0.0)
	assert_eq(m.health.max_hp, 120.0, "le facteur ne redescend pas pendant le combat (§14.3)")
