# Rôle : tests du pantin d'entraînement de Blémont (tutoriel) — il ne meurt jamais (plancher de PV min_hp), n'attaque
# pas, ne bouge pas, se soigne après heal_after_s sans coup, émet `monster_hit` à chaque coup (même à 0 dégât) ;
# la quête q_pantin est accomplie au troisième coup — ARCHI §6, §14.
# Exécution : tests (pair hors-ligne, serveur). Contenu réel (data/monsters/pantin.tres, data/quests/q_pantin.tres).
extends "res://tests/monsters/monster_test_base.gd"


func _hit_events() -> Array[Dictionary]:
	return events_named(&"monster_hit")


func test_pantin_def_is_a_harmless_immortal_target() -> void:
	var def := Db.monster(&"pantin")
	assert_not_null(def, "MonsterDef pantin")
	if def == null:
		return
	assert_eq(def.behavior, MonsterDef.Behavior.STATIONARY, "immobile")
	assert_eq(def.attack_damage, 0.0, "ne frappe pas")
	assert_eq(def.move_speed, 0.0)
	assert_true(def.min_hp > 0.0 and def.min_hp < def.max_hp, "plancher de PV : ne meurt jamais")
	assert_true(def.heal_after_s > 0.0, "se remet d'aplomb")
	assert_eq(def.loot.size(), 0, "aucun butin (on ne le tue pas)")
	assert_true(ResourceLoader.exists(def.scene_path), "scène %s" % def.scene_path)


func test_never_dies_even_under_huge_hits() -> void:
	var m := spawn_monster(&"pantin", 100.0, 100.0)
	var died: Array[int] = []
	m.health.died.connect(func(_info: DamageInfo) -> void: died.append(1))
	var first := hit_body(m, 100000.0, [&"melee"] as Array[StringName], 1)
	assert_eq(first, m.def.max_hp - m.def.min_hp, "le coup s'arrête au plancher")
	assert_eq(m.health.hp, m.def.min_hp)
	for i in range(5):
		assert_eq(hit_body(m, 500.0, [&"fire", &"heavy"] as Array[StringName], 1), 0.0, "au plancher : 0 dégât")
	assert_false(m.health.is_dead(), "toujours debout")
	assert_eq(died.size(), 0, "aucune mort")
	await wait_physics_frames(3)
	assert_eq(killed_events().size(), 0, "aucun monster_killed")
	assert_true(is_instance_valid(m) and not m.is_queued_for_deletion(), "pas de disparition")


func test_every_player_hit_emits_monster_hit_even_at_zero_damage() -> void:
	var m := spawn_monster(&"pantin", 100.0, 100.0)
	hit_body(m, 6.0, [&"projectile"] as Array[StringName], 1)
	hit_body(m, 100000.0, [&"melee"] as Array[StringName], 1)
	hit_body(m, 6.0, [&"projectile"] as Array[StringName], 1)   # au plancher : 0 appliqué
	var hits := _hit_events()
	assert_eq(hits.size(), 3, "un monster_hit par coup")
	for e: Dictionary in hits:
		assert_eq(e["peer"], 1)
		assert_eq((e["payload"] as Dictionary)["monster_id"], &"pantin")
	assert_eq(float((hits[2]["payload"] as Dictionary)["applied"]), 0.0, "coup à 0 dégât compté quand même")
	# Un coup sans joueur (piège, monstre) n'est pas un coup de joueur.
	hit_body(m, 1.0, [] as Array[StringName], 0)
	assert_eq(_hit_events().size(), 3, "aucun monster_hit sans joueur")


func test_does_not_attack_nor_move_when_engaged() -> void:
	var m := spawn_monster(&"pantin", 100.0, 100.0)
	var home := m.global_position
	place(player, 101.2, 100.0)   # au contact
	var full := player.health.hp
	hit_body(m, 6.0, [&"melee"] as Array[StringName], 1)   # le joueur entre dans sa table de menace
	var states: Dictionary = {}
	for i in range(90):
		await wait_physics_frames(1)
		states[m.anim_state] = true
	assert_eq(player.health.hp, full, "aucun dégât au joueur")
	assert_false(states.has(&"attack"), "jamais d'animation d'attaque : %s" % [states.keys()])
	assert_false(states.has(&"run"), "jamais de course : %s" % [states.keys()])
	assert_true(m.global_position.distance_to(home) < 0.01, "immobile")
	assert_eq(m.target_peer, 1, "il « vise » bien le joueur (menace), sans jamais frapper")


func test_heals_back_to_full_after_quiet_delay() -> void:
	var real := Db.monster(&"pantin")
	var quick := real.duplicate() as MonsterDef
	quick.id = &"t_pantin_rapide"
	quick.heal_after_s = 0.3
	Db.register_test_def(quick)
	var m := spawn_monster(&"t_pantin_rapide", 100.0, 100.0)
	place(player, 103.0, 100.0)   # dans la laisse : sinon l'abandon (§14.1) le soignerait aussitôt
	hit_body(m, 40.0, [&"melee"] as Array[StringName], 1)
	var hurt := m.health.hp
	assert_eq(hurt, quick.max_hp - 40.0)
	await wait_seconds(0.1)
	assert_eq(m.health.hp, hurt, "pas de soin avant le délai")
	hit_body(m, 10.0, [&"melee"] as Array[StringName], 1)   # un coup relance le délai
	await wait_seconds(0.2)
	assert_eq(m.health.hp, hurt - 10.0, "délai relancé par le coup")
	await wait_seconds(0.3)
	assert_eq(m.health.hp, quick.max_hp, "PV remis au maximum")


func test_quest_q_pantin_done_on_third_hit() -> void:
	var m := spawn_monster(&"pantin", 100.0, 100.0)
	hit_body(m, 6.0, [&"projectile"] as Array[StringName], 1)   # avant la quête : ne compte pas
	assert_eq(Quests.get_state(1, &"q_pantin"), &"none")
	assert_true(Quests.start_quest(1, &"q_pantin"), "quête démarrée")
	assert_eq(Quests.get_progress(1, &"q_pantin"), [0] as Array[int], "le coup d'avant la quête ne compte pas")
	var jenny := player.book.count_of(&"jenny")
	hit_body(m, 6.0, [&"projectile"] as Array[StringName], 1)
	hit_body(m, 100000.0, [&"melee"] as Array[StringName], 1)
	assert_eq(Quests.get_state(1, &"q_pantin"), &"active", "deux coups : en cours")
	assert_eq(Quests.get_progress(1, &"q_pantin"), [2] as Array[int])
	hit_body(m, 6.0, [&"projectile"] as Array[StringName], 1)   # 0 dégât (plancher) : compte quand même
	assert_eq(Quests.get_state(1, &"q_pantin"), &"done", "troisième coup : quête accomplie")
	assert_eq(player.book.count_of(&"jenny"), jenny + 10, "récompense : 10 Jenny")
	hit_body(m, 6.0, [&"projectile"] as Array[StringName], 1)
	assert_eq(player.book.count_of(&"jenny"), jenny + 10, "une seule récompense")


func test_hits_on_another_monster_do_not_count() -> void:
	assert_true(Quests.start_quest(1, &"q_pantin"))
	var wolf := spawn_monster(&"loup", 100.0, 100.0)
	wolf.set_physics_process(false)
	hit_body(wolf, 1.0, [&"melee"] as Array[StringName], 1)
	assert_eq(Quests.get_progress(1, &"q_pantin"), [0] as Array[int], "un loup n'est pas le pantin")
