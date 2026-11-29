# Rôle : tests de l'horloge jour/nuit, du contexte (site, zone, last_town) et des notifications (T1).
# Exécution : tests (pair hors-ligne, serveur) ; monde doublure (tests/net/fake_world.tscn) pour site_at / area_at.
extends "res://tests/net/net_test_base.gd"


func test_is_night_toggles_with_time() -> void:
	assert_eq(Net.start_solo(), OK)
	Game._set_time_of_day(0.2)
	assert_false(Game.is_night())
	Game._set_time_of_day(0.69)
	assert_false(Game.is_night(), "juste avant la nuit (1 − 0.3)")
	Game._set_time_of_day(0.75)
	assert_true(Game.is_night())
	assert_true(Game.get_context(1)["night"])
	Game._set_time_of_day(1.05)
	assert_false(Game.is_night(), "l'heure boucle sur [0, 1[")
	assert_true(absf(Game.time_of_day() - 0.05) < 0.01)


func test_clock_advances_with_day_length() -> void:
	assert_eq(Net.start_solo(), OK)
	Game._set_time_of_day(0.1)
	await wait_seconds(0.5)
	var tod := Game.time_of_day()
	# 0,5 s sur un cycle de 100 s ≈ +0,005.
	assert_true(tod > 0.1 and tod < 0.12, "heure avancée : %f" % tod)


func test_site_change_emits_site_entered_once() -> void:
	Game._world_scene_path = FAKE_WORLD
	assert_eq(Net.start_solo(), OK)
	var world := Game.get_world()
	var player := Game.get_local_player()
	assert_eq(player.last_town, TOWN)
	world.set("forced_site", TOWN2)
	Game._update_contexts()
	Game._update_contexts()
	var evs := events_named(&"site_entered")
	assert_eq(evs.size(), 1, "un seul site_entered pour un changement")
	assert_eq(evs[0]["peer"], 1)
	assert_eq((evs[0]["payload"] as Dictionary)["site_id"], TOWN2)
	assert_eq(player.last_town, TOWN2, "ville visitée → last_town")
	world.set("forced_site", CAMP)
	Game._update_contexts()
	assert_eq(events_named(&"site_entered").size(), 2)
	assert_eq(player.last_town, TOWN2, "un site qui n'est pas une ville ne change pas last_town")
	world.set("forced_site", &"")
	Game._update_contexts()
	assert_eq(events_named(&"site_entered").size(), 2, "sortir d'un site n'émet rien")
	world.set("forced_site", TOWN2)
	Game._update_contexts()
	assert_eq(events_named(&"site_entered").size(), 3, "y revenir émet de nouveau")


func test_area_change_emits_area_entered_once() -> void:
	Game._world_scene_path = FAKE_WORLD
	assert_eq(Net.start_solo(), OK)
	var world := Game.get_world()
	world.set("forced_area", &"t1_cimetiere")
	Game._update_contexts()
	Game._update_contexts()
	var evs := events_named(&"area_entered")
	assert_eq(evs.size(), 1)
	assert_eq((evs[0]["payload"] as Dictionary)["area_id"], &"t1_cimetiere")


func test_get_context_reads_world() -> void:
	Game._world_scene_path = FAKE_WORLD
	assert_eq(Net.start_solo(), OK)
	var world := Game.get_world()
	world.set("forced_site", TOWN2)
	world.set("forced_area", &"t1_vieux_chene")
	Game._set_time_of_day(0.1)
	var ctx := Game.get_context(1)
	assert_eq(ctx["site"], TOWN2)
	assert_eq(ctx["area"], &"t1_vieux_chene")
	assert_eq(ctx["night"], false)


func test_notify_and_open_trade_reach_local_client() -> void:
	assert_eq(Net.start_solo(), OK)
	Game.notify(1, "Bonjour")
	assert_eq(toasts.size(), 1)
	assert_eq(toasts[0], "Bonjour")
	Game.open_trade(1, &"t1_etal", &"t1_etal_net")
	assert_eq(trades.size(), 1)
	assert_eq(trades[0][0], &"t1_etal")
	assert_eq(trades[0][1], &"t1_etal_net")
	Game.notify(42, "personne")   # pair absent : avertissement, rien n'est émis
	assert_eq(toasts.size(), 1)
