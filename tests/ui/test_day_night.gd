# Rôle : tests de l'indicateur jour/nuit du HUD (ui/hud/day_night.gd) — état affiché (jour/nuit), bornes de la nuit,
# repli de l'heure dans [0, 1[, rafraîchissement par le minuteur (T20).
# Exécution : tests (pair hors-ligne, serveur) ; monde de test de net_test_base (cycle de 100 s, nuit sur [0,7 ; 1[).
# Le placement à l'écran n'est pas testé : il appartient à l'hôte du nœud (la mini-carte).
extends "res://tests/net/net_test_base.gd"

const DayNightScript := preload("res://ui/hud/day_night.gd")


func _make() -> Control:
	var dn := DayNightScript.new() as Control
	add_child(dn)
	return dn


func test_shows_day_then_night_at_the_bounds() -> void:
	assert_eq(Net.start_solo(), OK)
	var dn := _make()
	Game.set_time_of_day(0.2)
	dn._refresh()
	assert_false(dn.is_night_shown(), "0,2 : jour")
	Game.set_time_of_day(1.0 - NIGHT_FRACTION - 0.001)
	dn._refresh()
	assert_false(dn.is_night_shown(), "juste avant la nuit : jour")
	Game.set_time_of_day(1.0 - NIGHT_FRACTION + 0.001)
	dn._refresh()
	assert_true(dn.is_night_shown(), "juste après le début : nuit")
	Game.set_time_of_day(0.999)
	dn._refresh()
	assert_true(dn.is_night_shown(), "fin de nuit : nuit")
	Game.set_time_of_day(0.0)
	dn._refresh()
	assert_false(dn.is_night_shown(), "0 : jour")


func test_time_wraps_with_fposmod() -> void:
	assert_eq(Net.start_solo(), OK)
	var dn := _make()
	Game.set_time_of_day(-0.1)   # → 0,9
	dn._refresh()
	assert_true(dn.is_night_shown(), "-0,1 se replie sur 0,9 : nuit")
	assert_true(dn._time >= 0.0 and dn._time < 1.0, "heure affichée dans [0, 1[ : %f" % dn._time)
	Game.set_time_of_day(1.25)   # → 0,25
	dn._refresh()
	assert_false(dn.is_night_shown(), "1,25 se replie sur 0,25 : jour")
	assert_true(absf(dn._time - 0.25) < 0.01, "heure repliée : %f" % dn._time)


func test_timer_refreshes_once_per_second() -> void:
	assert_eq(Net.start_solo(), OK)
	Game.set_time_of_day(0.2)
	var dn := _make()
	assert_false(dn.is_night_shown())
	Game.set_time_of_day(0.8)
	assert_false(dn.is_night_shown(), "pas de rafraîchissement hors du minuteur")
	assert_true(await wait_until(func() -> bool: return dn.is_night_shown(), 3.0), "le minuteur (1 s) met l'affichage à jour")


func test_without_session_it_shows_day_and_draws() -> void:
	var dn := _make()
	dn.size = Vector2(132, 34)
	dn._refresh()
	assert_false(dn.is_night_shown(), "hors session : jour")
	await wait_frames(2)   # _draw s'exécute sans erreur (le lanceur échoue sur toute erreur journalisée)
