# Rôle : tests T22 — blocage mutuel joueur↔monstre (couches, arrêt au contact) et marque « vous vise » du cadre de cible
# (réservée aux monstres qui peuvent attaquer d'après leurs données) — ARCHI §11, §14.
# Exécution : tests (pair hors-ligne, serveur). Contenu réel (loup, pantin).
extends "res://tests/monsters/monster_test_base.gd"


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_layers_block_each_other() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	assert_eq(m.collision_layer, Layers.MONSTER)
	assert_true(m.collision_mask & Layers.PLAYER != 0, "le monstre voit les joueurs")
	assert_true(m.collision_mask & Layers.WORLD != 0)
	assert_eq(player.collision_layer, Layers.PLAYER)
	assert_true(player.collision_mask & Layers.MONSTER != 0, "le joueur voit les monstres")
	assert_true(player.collision_mask & Layers.WORLD != 0)
	assert_eq(m.get_body_hurtbox().collision_layer, Layers.HURTBOX, "la zone de touche ne change pas")


func test_monster_stops_at_contact_without_entering_player() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 106.0, 100.0)
	await wait_seconds(3.0)
	var d := _flat_dist(m.global_position, player.global_position)
	var contact := m.contact_distance()
	assert_true(d >= contact - 0.02, "ne pénètre pas le joueur (%.2f m, contact %.2f m)" % [d, contact])
	assert_true(d <= m.def.attack_range, "reste à portée d'attaque (%.2f m)" % d)


func test_monster_does_not_push_or_displace_player() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 103.0, 100.0)
	var before := player.global_position
	await wait_seconds(2.0)
	assert_eq(player.global_position, before, "le joueur n'est pas déplacé")
	assert_true(player.health.hp < player.health.max_hp, "le monstre au contact peut quand même frapper")
	assert_not_null(m)


func test_can_attack_follows_data() -> void:
	var wolf := spawn_monster(&"loup", 100.0, 100.0)
	var dummy := spawn_monster(&"pantin", 130.0, 100.0)
	assert_true(wolf.can_attack())
	assert_false(dummy.can_attack(), "le pantin n'attaque jamais")


func test_target_frame_shows_aggro_only_for_attackers() -> void:
	var frame := (load("res://ui/hud/target_frame.tscn") as PackedScene).instantiate() as Control
	add_child(frame)
	var label := frame.get("_aggro_label") as Label
	var wolf := spawn_monster(&"loup", 100.0, 100.0)
	var dummy := spawn_monster(&"pantin", 130.0, 100.0)
	wolf.target_peer = Net.local_id()
	dummy.target_peer = Net.local_id()
	Events.target_changed.emit(wolf)
	assert_true(label.visible, "un loup qui vise le joueur : « vous vise »")
	Events.target_changed.emit(dummy)
	assert_false(label.visible, "le pantin ne vise jamais")
	frame.queue_free()


# --- _keep_clear_of_players, arrivée au but, cadavre (revue T22) -----------------------------------------

func test_attackless_monster_keeps_body_contact() -> void:
	var m := spawn_monster(&"feu_follet", 100.0, 100.0)
	assert_false(m.can_attack())
	assert_true(absf(m.contact_distance() - (Player.BODY_RADIUS_M + m.body_radius())) < 0.001, "contact = somme des rayons")
	assert_true(m.contact_distance() > 0.0, "contact non nul sans attaque")
	place(player, 100.5, 100.0)
	var out := m._keep_clear_of_players(player.global_position + Vector3(0.1, 0.0, 0.0))
	assert_true(_flat_dist(out, player.global_position) >= m.contact_distance() - 0.01, "repoussé hors du joueur")


func test_attacker_contact_stays_inside_stop_zone() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	assert_true(m.contact_distance() <= m.def.attack_range * Monster.ATTACK_STOP_FACTOR + 0.0001)


func test_wander_toward_goal_behind_player_stops_without_entering() -> void:
	var m := spawn_monster(&"feu_follet", 100.0, 100.0)
	place(player, 102.0, 100.0)
	m._goal = ground(102.4, 100.0)
	m._state = Monster.State.WANDER
	for i in 200:
		m._tick_idle(0.1)
		assert_true(_flat_dist(m.global_position, player.global_position) >= m.contact_distance() - 0.01, "ne traverse pas le joueur")
		if m._state != Monster.State.WANDER:
			break
	assert_eq(m._state, Monster.State.REST, "le but occupé par un joueur compte comme atteint")


func test_return_home_occupied_by_player_arrives() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 104.0, 100.0)
	m._home = player.global_position
	m._state = Monster.State.RETURN
	for i in 300:
		m._tick_idle(0.1)
		if m._state != Monster.State.RETURN:
			break
	assert_eq(m._state, Monster.State.REST, "retour terminé malgré le joueur sur le point d'attache")
	assert_true(_flat_dist(m.global_position, player.global_position) >= m.contact_distance() - 0.01)


func test_two_players_both_kept_clear() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var p2 := add_player(2)
	var c := m.contact_distance()
	place(player, 100.0, 100.0)
	place(p2, 100.0 + c * 1.2, 100.0)
	var out := m._keep_clear_of_players(ground(100.0 + c * 0.6, 100.0 + 0.05))
	assert_true(_flat_dist(out, player.global_position) >= c - 0.02, "hors du joueur 1 (%.2f)" % _flat_dist(out, player.global_position))
	assert_true(_flat_dist(out, p2.global_position) >= c - 0.02, "hors du joueur 2 (%.2f)" % _flat_dist(out, p2.global_position))


func test_death_state_disables_collision_without_died_signal() -> void:
	# Chez un client distant Health.died n'est pas branché : seule l'animation répliquée annonce la mort.
	var m := spawn_monster(&"loup", 100.0, 100.0)
	assert_eq(m.collision_layer, Layers.MONSTER)
	m.anim_state = &"death"
	await wait_physics_frames(2)
	assert_eq(m.collision_layer, 0, "le cadavre ne bloque plus")
	assert_eq(m.get_body_hurtbox().collision_layer, 0)


# --- but derrière un joueur : abandon après un court délai sans progrès ---------------------------------

func test_wander_goal_behind_player_is_abandoned() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 103.0, 100.0)
	m._goal = ground(110.0, 100.0)
	m._state = Monster.State.WANDER
	for i in 60:  # 6 s
		m._tick_idle(0.1)
		if m._state != Monster.State.WANDER:
			break
	assert_eq(m._state, Monster.State.REST, "le but bloqué par un joueur est abandonné")
	assert_true(_flat_dist(m.global_position, player.global_position) >= m.contact_distance() - 0.01, "sans traverser le joueur")


func test_return_home_behind_player_ends() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 103.0, 100.0)
	m._home = ground(110.0, 100.0)
	m._state = Monster.State.RETURN
	for i in 60:
		m._tick_idle(0.1)
		if m._state != Monster.State.RETURN:
			break
	assert_eq(m._state, Monster.State.REST, "retour terminé quand un joueur barre la route")
