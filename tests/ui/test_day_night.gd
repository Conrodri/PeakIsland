# Rôle : tests de l'indicateur jour/nuit du HUD (ui/hud/day_night.gd) — état affiché (jour/nuit), bornes de la nuit,
# repli de l'heure dans [0, 1[, rafraîchissement par le minuteur (T20) ; heure du jeu « HH:MM » (lever 6:00, coucher
# 20:00, minuit) et icône de météo (§15.1).
# Exécution : tests (pair hors-ligne, serveur) ; monde de test de net_test_base (cycle de 100 s, nuit sur [0,7 ; 1[).
# Le placement à l'écran n'est pas testé : il appartient à l'hôte du nœud (la mini-carte).
extends "res://tests/net/net_test_base.gd"

const DayNightScript := preload("res://ui/hud/day_night.gd")
const WeatherFixtures := preload("res://tests/weather/weather_fixtures.gd")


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


func after_each() -> void:
	Game._server_time_offset = 0.0
	await super()


## Conversion pure : lever (0) = 6:00, coucher (1 − night_fraction) = 20:00, milieu du jour 13:00, minuit dans la nuit.
func test_clock_conversion() -> void:
	var nf := 0.3
	assert_eq(DayNightScript.minutes_of_day(0.0, nf), 6 * 60, "lever")
	assert_eq(DayNightScript.minutes_of_day(0.7, nf), 20 * 60, "coucher")
	assert_eq(DayNightScript.minutes_of_day(0.35, nf), 13 * 60, "milieu du jour")
	# Nuit : 10 h sur 0,3 du cycle ; minuit = 4 h après le coucher = 0,7 + 0,4 × 0,3.
	assert_eq(DayNightScript.minutes_of_day(0.82, nf), 0, "minuit")
	assert_eq(DayNightScript.minutes_of_day(0.85, nf), 60, "1:00")
	assert_eq(DayNightScript.minutes_of_day(0.9999, nf), 6 * 60 - 1, "juste avant le lever")
	assert_eq(DayNightScript.minutes_of_day(1.0, nf), 6 * 60, "repli : 1 = 0")
	assert_eq(DayNightScript.minutes_of_day(-0.3, nf), 20 * 60, "repli : -0,3 = 0,7")
	assert_eq(DayNightScript.minutes_of_day(0.5, 0.0), 13 * 60, "sans nuit : tout le cycle est le jour")
	assert_eq(DayNightScript.format_clock(0), "00:00")
	assert_eq(DayNightScript.format_clock(6 * 60), "06:00")
	assert_eq(DayNightScript.format_clock(19 * 60 + 59), "19:55", "minutes par pas de 5")
	assert_eq(DayNightScript.format_clock(23 * 60 + 7, 1), "23:07")
	assert_eq(DayNightScript.format_clock(24 * 60 + 5), "00:05", "repli sur 24 h")
	# Les minutes défilent : sur 2 s de jeu (1 min de jeu par seconde le jour), l'heure avance.
	var a := DayNightScript.minutes_of_day(0.2, nf)
	var b := DayNightScript.minutes_of_day(0.2 + 2.0 / 1200.0, nf)
	assert_true(b - a >= 1, "au moins une minute de jeu en 2 s (%d → %d)" % [a, b])


func test_hud_shows_clock() -> void:
	assert_eq(Net.start_solo(), OK)
	var dn := _make()
	Game.set_time_of_day(0.35)
	dn._refresh()
	assert_eq(dn.clock_shown(), "13:00")
	Game.set_time_of_day(1.0 - NIGHT_FRACTION)
	dn._refresh()
	assert_eq(dn.clock_shown(), "20:00", "début de la nuit = 20:00")
	assert_true(dn.is_night_shown())


func test_hud_shows_weather_icon() -> void:
	var def := Db.world()
	def.weather = WeatherFixtures.make_def()
	assert_eq(Net.start_solo(), OK)
	var dn := _make()
	dn.size = Vector2(196, 34)
	var now := Time.get_unix_time_from_system()
	for st: StringName in Weather.STATES:
		var t := WeatherFixtures.knot_time(def.weather, def.seed, st, now)
		assert_true(t > 0.0)
		Game._server_time_offset = t - now
		for tod: float in [0.35, 0.9]:
			Game.set_time_of_day(tod)
			dn._refresh()
			assert_eq(dn.weather_shown(), st)
			assert_eq(Game.get_context(1)["weather"], st, "le contexte voit la même météo que le HUD")
			await wait_frames(1)   # _draw de chaque icône, de jour et de nuit, sans erreur


func test_without_weather_hud_shows_sunny() -> void:
	assert_eq(Net.start_solo(), OK)
	var dn := _make()
	dn._refresh()
	assert_eq(dn.weather_shown(), Weather.SUNNY)
