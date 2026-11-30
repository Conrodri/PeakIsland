# Rôle : tests de T12 — dégâts et butin personnel avec le contenu réel (ARCHI §14.2) : cyclope, monstre-arbre, golem,
# feu follet, loup ; part de dégâts, bénéficiaires, règles conditionnées au coup fatal, monster_killed.
# Exécution : tests (pair hors-ligne, serveur). Les joueurs sont à plus de 80 m : l'IA est inactive, seuls les coups jouent.
extends "res://tests/monsters/monster_test_base.gd"


func before_each() -> void:
	super.before_each()
	place(player, 0.0, 0.0)


func test_cyclops_pebble_body_and_melee_do_nothing() -> void:
	var m := spawn_monster(&"cyclope", FAR_M, FAR_M)
	assert_eq(hit_body(m, 500.0, [&"projectile", &"stone"], 1), 0.0, "caillou sur le corps")
	assert_eq(hit_body(m, 500.0, [&"melee", &"sword"], 1), 0.0, "mêlée au corps")
	assert_eq(hit_node(m, "Eye", 500.0, [&"melee", &"sword"], 1), 0.0, "mêlée sur l'œil")
	assert_eq(m.health.hp, m.health.max_hp)
	assert_false(player.book.has_card(&"oeil_de_cyclope"))


func test_cyclops_projectile_in_the_eye_kills_and_drops_eye_and_jenny() -> void:
	var m := spawn_monster(&"cyclope", FAR_M, FAR_M)
	hit_node(m, "Eye", 5.0, [&"projectile", &"stone"], 1)
	assert_true(m.health.is_dead(), "mort d'un projectile dans l'œil")
	assert_true(player.book.has_card(&"oeil_de_cyclope"), "œil de cyclope dans le livre")
	assert_eq(player.book.count_of(&"jenny"), 50)
	var ev := killed_events()
	assert_eq(ev.size(), 1)
	assert_eq(ev[0]["peer"], 1)
	var payload: Dictionary = ev[0]["payload"]
	assert_eq(payload["monster_id"], &"cyclope")
	assert_true(payload["killer"])
	assert_eq(payload["share"], 1.0)
	assert_eq(payload["zone"], &"eye")
	assert_true((payload["tags"] as Array).has(&"projectile"))
	assert_eq(m.anim_state, &"death")


func test_tree_monster_axe_kill_gives_washer_stone_kill_gives_nothing() -> void:
	var a := spawn_monster(&"monstre_arbre", FAR_M, FAR_M)
	hit_body(a, 500.0, [&"melee", &"axe"], 1)
	assert_true(player.book.has_card(&"rondelle_monstre_arbre"), "tué à la hache")
	var jenny_after_axe := player.book.count_of(&"jenny")
	assert_true(jenny_after_axe >= 3 and jenny_after_axe <= 6)
	var b := spawn_monster(&"monstre_arbre", FAR_M + 20.0, FAR_M)
	hit_body(b, 500.0, [&"projectile", &"stone"], 1)
	assert_true(b.health.is_dead())
	assert_eq(player.book.count_of(&"rondelle_monstre_arbre"), 1, "tué au caillou : pas de nouvelle rondelle")


func test_golem_pickaxe_gives_heart_boulder_does_not() -> void:
	var a := spawn_monster(&"golem_de_pierre", FAR_M, FAR_M)
	hit_body(a, 100.0, [&"melee", &"pickaxe"], 1)
	assert_true(a.health.is_dead(), "achevé à la pioche")
	assert_true(player.book.has_card(&"coeur_de_golem"))
	var player_b := add_player(2)
	place(player_b, 0.0, 0.0)
	var b := spawn_monster(&"golem_de_pierre", FAR_M + 20.0, FAR_M)
	begin_expect_errors()   # le pair 2 n'existe pas en session hors-ligne : les RPC de son livre échouent
	hit_body(b, 150.0, [&"heavy", &"boulder"], 2)
	end_expect_errors(0)
	assert_true(b.health.is_dead(), "achevé au rocher")
	assert_false(player_b.book.has_card(&"coeur_de_golem"), "pas de cœur au rocher")


func test_wisp_immune_to_pebble_net_gives_the_card() -> void:
	var m := spawn_monster(&"feu_follet", FAR_M, FAR_M)
	assert_eq(hit_body(m, 500.0, [&"projectile", &"stone"], 1), 0.0, "caillou")
	assert_false(m.health.is_dead())
	assert_false(player.book.has_card(&"feu_follet"))
	hit_body(m, 1.0, [&"projectile", &"net"], 1)
	assert_true(m.health.is_dead())
	assert_true(player.book.has_card(&"feu_follet"), "filet : carte feu follet")


func test_wolf_drops_jenny_and_emits_monster_killed() -> void:
	var m := spawn_monster(&"loup", FAR_M, FAR_M)
	hit_body(m, 500.0, [&"melee", &"sword"], 1)
	var jenny := player.book.count_of(&"jenny")
	assert_true(jenny >= 2 and jenny <= 4, "Jenny 2 à 4 (%d)" % jenny)
	var ev := killed_events()
	assert_eq(ev.size(), 1)
	var payload: Dictionary = ev[0]["payload"]
	assert_eq(payload["monster_id"], &"loup")
	assert_true((payload["tags"] as Array).has(&"sword"))
	assert_eq(payload["zone"], &"body")
	var card_events := events_named(&"card_obtained").filter(
		func(e: Dictionary) -> bool: return e["payload"].get("source") == &"loot")
	assert_true(card_events.size() >= 1, "card_obtained de source loot")


func test_two_players_70_30_two_rolls_two_events() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := spawn_monster(&"monstre_arbre", FAR_M, FAR_M)   # 80 PV
	hit_body(m, 24.0, [&"projectile", &"stone"], 2)           # 30 %
	begin_expect_errors()   # le pair 2 n'existe pas en session hors-ligne : les RPC de son livre échouent
	hit_body(m, 56.0, [&"melee", &"axe"], 1)                  # 70 %, coup fatal
	end_expect_errors(0)
	assert_true(m.health.is_dead())
	assert_true(player.book.count_of(&"jenny") >= 3, "Jenny pour le tueur")
	assert_true(b.book.count_of(&"jenny") >= 3, "Jenny pour l'autre bénéficiaire")
	var ev := killed_events()
	assert_eq(ev.size(), 2, "un monster_killed par bénéficiaire")
	var by_peer := {}
	for e: Dictionary in ev:
		by_peer[e["peer"]] = e["payload"]
	assert_true(by_peer[1]["killer"])
	assert_eq(by_peer[1]["share"], 0.7)
	assert_false(by_peer[2]["killer"])
	assert_eq(by_peer[2]["share"], 0.3)
	assert_eq(by_peer[2]["zone"], &"", "zone vide pour le non-tueur")
	assert_eq((by_peer[2]["tags"] as Array).size(), 0, "tags vides pour le non-tueur")
	assert_true(player.book.has_card(&"rondelle_monstre_arbre"), "rondelle pour le tueur (hache)")
	assert_false(b.book.has_card(&"rondelle_monstre_arbre"), "pas de rondelle pour l'autre")


func test_player_under_threshold_gets_nothing() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := spawn_monster(&"monstre_arbre", FAR_M, FAR_M)
	hit_body(m, 8.0, [&"projectile", &"stone"], 2)            # 10 %
	hit_body(m, 72.0, [&"melee", &"axe"], 1)
	assert_true(m.health.is_dead())
	assert_eq(b.book.count_of(&"jenny"), 0, "10 % : rien")
	assert_eq(killed_events().size(), 1, "un seul monster_killed")


func test_tree_monster_axe_finish_with_second_player_at_40_percent() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := spawn_monster(&"monstre_arbre", FAR_M, FAR_M)
	hit_body(m, 32.0, [&"projectile", &"stone"], 2)           # 40 % au caillou
	begin_expect_errors()   # le pair 2 n'existe pas en session hors-ligne : les RPC de son livre échouent
	hit_body(m, 48.0, [&"melee", &"axe"], 1)                  # A achève à la hache
	end_expect_errors(0)
	assert_true(player.book.has_card(&"rondelle_monstre_arbre"), "rondelle pour A")
	assert_false(b.book.has_card(&"rondelle_monstre_arbre"), "pas de rondelle pour B")
	assert_true(player.book.count_of(&"jenny") >= 3 and b.book.count_of(&"jenny") >= 3, "Jenny pour les deux")


func test_cyclops_one_shot_killer_is_sole_beneficiary() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := spawn_monster(&"cyclope", FAR_M, FAR_M)
	hit_body(m, 100.0, [&"projectile", &"stone"], 2)          # B : 0 appliqué
	hit_node(m, "Eye", 5.0, [&"projectile", &"stone"], 1)
	assert_true(m.health.is_dead())
	assert_true(player.book.has_card(&"oeil_de_cyclope"))
	assert_false(b.book.has_card(&"oeil_de_cyclope"))
	assert_eq(b.book.count_of(&"jenny"), 0, "B n'a rien appliqué : pas bénéficiaire")
	assert_eq(killed_events().size(), 1)


func test_dead_monster_is_despawned_after_delay() -> void:
	var m := spawn_monster(&"loup", FAR_M, FAR_M)
	var id := m.net_id
	hit_body(m, 500.0, [&"melee"], 1)
	assert_not_null(Game.get_entity(id), "encore là juste après la mort")
	var delay := m.def.despawn_delay_s
	m._physics_process(delay - 0.5)   # temps injecté, pas d'attente réelle
	assert_not_null(Game.get_entity(id), "pas avant despawn_delay_s")
	m._physics_process(0.6)
	await wait_frames(2)
	assert_null(Game.get_entity(id), "disparu")


func test_despawn_delay_comes_from_the_def() -> void:
	var d := MonsterDef.new()
	d.id = &"pinata_delai"
	d.max_hp = 10.0
	d.behavior = MonsterDef.Behavior.STATIONARY
	d.scene_path = "res://systems/monsters/loup/loup.tscn"
	d.despawn_delay_s = 30.0
	Db.register_test_def(d)
	var m := spawn_monster(&"pinata_delai", FAR_M, FAR_M)
	var id := m.net_id
	hit_body(m, 500.0, [&"melee"], 1)
	m._physics_process(29.0)
	assert_not_null(Game.get_entity(id), "délai 30 s : encore là à 29 s")
	m._physics_process(1.5)
	await wait_frames(2)
	assert_null(Game.get_entity(id))
