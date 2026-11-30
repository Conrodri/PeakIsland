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
	var contact := minf(Player.BODY_RADIUS_M + m._body_radius(), m.def.attack_range * Monster.ATTACK_STOP_FACTOR)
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
