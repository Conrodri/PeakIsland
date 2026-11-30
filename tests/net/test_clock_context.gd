# Rôle : tests de l'horloge jour/nuit, du contexte (site, zone, last_town) et des notifications (T1).
# Exécution : tests (pair hors-ligne, serveur) ; monde doublure (tests/net/fake_world.tscn) pour site_at / area_at.
extends "res://tests/net/net_test_base.gd"


func test_is_night_toggles_with_time() -> void:
	assert_eq(Net.start_solo(), OK)
	Game.set_time_of_day(0.2)
	assert_false(Game.is_night())
	Game.set_time_of_day(0.69)
	assert_false(Game.is_night(), "juste avant la nuit (1 − 0.3)")
	Game.set_time_of_day(0.75)
	assert_true(Game.is_night())
	assert_true(Game.get_context(1)["night"])
	Game.set_time_of_day(1.05)
	assert_false(Game.is_night(), "l'heure boucle sur [0, 1[")
	assert_true(absf(Game.time_of_day() - 0.05) < 0.01)


func test_clock_advances_with_day_length() -> void:
	assert_eq(Net.start_solo(), OK)
	Game.set_time_of_day(0.1)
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
	Game.set_time_of_day(0.1)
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


# --- Horloge à temps injecté (T20) ------------------------------------------------------------------
# Game.time_of_day() = _clock_tod + (ticks courants − _clock_ticks_ms) / day_length_s. On « fait passer le temps »
# sans attendre en reculant _clock_ticks_ms : aucun code de jeu modifié, résultat exact et instantané.

## Fait passer `seconds` de temps réel (cycle de DAY_LENGTH s).
func advance_clock(seconds: float) -> void:
	Game._clock_ticks_ms -= int(seconds * 1000.0)


func test_night_bounds_are_exact_and_wrap() -> void:
	assert_eq(Net.start_solo(), OK)
	var start := 1.0 - NIGHT_FRACTION   # 0,7 : début de la nuit
	Game.set_time_of_day(start - 0.001)
	assert_false(Game.is_night(), "juste avant le début de la nuit")
	Game.set_time_of_day(start + 0.001)
	assert_true(Game.is_night(), "juste après le début de la nuit")
	Game.set_time_of_day(0.999)
	assert_true(Game.is_night(), "fin de nuit")
	Game.set_time_of_day(0.0)
	assert_false(Game.is_night(), "0 = lever du jour")
	Game.set_time_of_day(-0.1)   # fposmod : -0,1 → 0,9
	assert_true(absf(Game.time_of_day() - 0.9) < 0.01, "heure négative ramenée dans [0, 1[ : %f" % Game.time_of_day())
	assert_true(Game.is_night())
	Game.set_time_of_day(2.75)
	assert_true(absf(Game.time_of_day() - 0.75) < 0.01, "plusieurs cycles ramenés dans [0, 1[")
	Game.set_time_of_day(1.0)
	assert_true(Game.time_of_day() < 0.01 and not Game.is_night(), "1.0 boucle sur 0, jour")


func test_clock_crosses_midnight() -> void:
	assert_eq(Net.start_solo(), OK)
	Game.set_time_of_day(0.995)
	assert_true(Game.is_night(), "0,995 : nuit")
	advance_clock(1.0)   # +0,01 d'un cycle de 100 s → 1,005 → 0,005
	var tod := Game.time_of_day()
	assert_true(tod >= 0.0 and tod < 0.02, "heure bouclée après minuit : %f" % tod)
	assert_false(Game.is_night(), "l'aube suit minuit")
	assert_false(Game.get_context(1)["night"], "le contexte suit l'horloge")


func test_time_passes_until_night() -> void:
	assert_eq(Net.start_solo(), OK)
	Game.set_time_of_day(0.2)
	assert_false(Game.is_night())
	advance_clock(40.0)   # 0,2 + 0,4 = 0,6 : encore le jour
	assert_false(Game.is_night(), "0,6 : jour")
	advance_clock(9.0)    # 0,69
	assert_false(Game.is_night(), "0,69 : jour")
	advance_clock(2.0)    # 0,71
	assert_true(Game.is_night(), "le temps qui passe fait venir la nuit")
	assert_true(Game.get_context(1)["night"])
	advance_clock(30.0)   # 1,01 → 0,01
	assert_false(Game.is_night(), "puis l'aube")


func test_cl_clock_sets_time_in_solo() -> void:
	# Chemin du recalage d'horloge (_cl_clock, rpc call_local) : appelé directement, sans pair distant.
	assert_eq(Net.start_solo(), OK)
	Game.set_time_of_day(0.1)
	Game._cl_clock(0.8, Game.server_time())
	assert_true(absf(Game.time_of_day() - 0.8) < 0.01, "heure recalée : %f" % Game.time_of_day())
	assert_true(Game.is_night())
	assert_eq(Game._server_time_offset, 0.0, "le serveur ne modifie pas son décalage d'horloge")


func test_clock_without_world_is_frozen_and_day() -> void:
	# Hors session : pas de monde, pas de def → heure figée et jamais la nuit.
	assert_false(Net.is_active())
	assert_false(Game.is_night())
	var t := Game.time_of_day()
	advance_clock(500.0)
	assert_eq(Game.time_of_day(), t, "sans monde, le temps ne passe pas")
