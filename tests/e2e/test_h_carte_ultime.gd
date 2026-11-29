# Rôle : scénario (h) — carte ultime : avec les trois trophées (Œil de cyclope, Feu follet, Cœur de golem), la fusion de
# l'Amulette du cyclope est refusée de jour à l'autel (rien n'est consommé) et réussie de nuit.
# Exécution : tests (session solo ; autel de fusion posé par le test). En attente de l'artisanat (T13).
extends "res://tests/e2e/e2e_base.gd"


func test_amulette_du_cyclope_de_nuit_seulement() -> void:
	if not await need("h : carte ultime", [SYS_CRAFT]):
		return
	var trophies: Array[StringName] = [&"oeil_de_cyclope", &"feu_follet", &"coeur_de_golem"]
	for t: StringName in trophies:
		give(t)
	var altar := bench(&"fusion_altar")

	set_night(false)
	assert_false(Game.is_night())
	var by_day := await craft(&"fusion_amulette_du_cyclope", altar)
	assert_false(by_day["ok"], "de jour : fusion refusée")
	assert_eq(book.count_of(&"amulette_du_cyclope"), 0)
	for t: StringName in trophies:
		assert_eq(book.count_of(t), 1, "« %s » intact" % t)

	set_night(true)
	assert_true(Game.is_night())
	var by_night := await craft(&"fusion_amulette_du_cyclope", altar)
	assert_true(by_night["ok"], "de nuit : fusion réussie (raison %s)" % by_night["reason"])
	assert_eq(book.count_of(&"amulette_du_cyclope"), 1, "Amulette du cyclope obtenue")
	for t: StringName in trophies:
		assert_eq(book.count_of(t), 0, "« %s » consommé" % t)
