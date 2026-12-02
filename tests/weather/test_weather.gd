# Rôle : tests du calcul pur de la météo (systems/weather/weather.gd) — déterminisme entre pairs, continuité des états,
# proportions et durées sur une longue période, éclairs (orage seulement, déterministes), monde sans météo — ARCHI §15.1.
# Exécution : lanceur de tests headless ; aucune session, aucun nœud.
extends TestCase

const Fx := preload("res://tests/weather/weather_fixtures.gd")
const T0 := 1.75e9   # ordre de grandeur de Game.server_time() (secondes Unix)

var _def: WeatherDef


func before_each() -> void:
	_def = Fx.make_def()


func _same(a: WeatherSample, b: WeatherSample) -> bool:
	return a.state == b.state and a.cloud_cover == b.cloud_cover and a.rain == b.rain and a.storm == b.storm \
			and a.flash == b.flash and a.flash_dir == b.flash_dir and a.wind == b.wind and a.day_amount == b.day_amount


## Deux pairs (deux définitions identiques construites séparément) : même échantillon au même instant.
func test_same_time_same_sample_on_two_peers() -> void:
	var other := Fx.make_def()
	for i in range(400):
		var t := T0 + i * 37.3
		var a := Weather.sample_at(_def, Fx.SEED, t, 0.6)
		var b := Weather.sample_at(other, Fx.SEED, t, 0.6)
		assert_true(_same(a, b), "t = %f : échantillons différents" % t)
	var storm_t := Fx.knot_time(_def, Fx.SEED, Weather.STORM, T0)
	assert_true(storm_t > 0.0, "un orage existe")
	for i in range(400):
		var t := storm_t + i * 0.05
		assert_true(_same(Weather.sample_at(_def, Fx.SEED, t), Weather.sample_at(other, Fx.SEED, t)), "orage, t = %f" % t)


func test_seed_changes_the_weather() -> void:
	var differ := 0
	for i in range(200):
		var t := T0 + i * 600.0
		if Weather.state_at(_def, 1, t) != Weather.state_at(_def, 2, t):
			differ += 1
	assert_true(differ > 40, "deux graines, deux météos (%d/200 différences)" % differ)


## Jamais de saut d'état : on passe toujours par l'état intermédiaire ; les valeurs continues bougent doucement.
func test_states_change_one_step_at_a_time() -> void:
	var prev := Weather.sample_at(_def, Fx.SEED, T0)
	var max_cloud_step := 0.0
	var changes := 0
	for i in range(1, 86400, 3):
		var s := Weather.sample_at(_def, Fx.SEED, T0 + i)
		var jump := absi(Weather.STATES.find(s.state) - Weather.STATES.find(prev.state))
		if jump > 1:
			fail("saut %s → %s à t0 + %d s" % [prev.state, s.state, i])
			return
		if jump == 1:
			changes += 1
		max_cloud_step = maxf(max_cloud_step, absf(s.cloud_cover - prev.cloud_cover))
		prev = s
	assert_true(changes > 25, "la météo change (%d changements en 1 jour)" % changes)
	assert_true(max_cloud_step < 0.06, "nuages sans à-coup : %.3f max en 3 s" % max_cloud_step)


## Proportions sur ~23 jours : ensoleillé domine (~40-50 %), orage rare (~10 %) ; chaque état dure quelques minutes.
func test_long_run_proportions_and_durations() -> void:
	var counts := {}
	var runs := {}
	var step := 20.0
	var n := 100000
	var prev := &""
	var run := 0.0
	var complete := false   # le premier passage est tronqué : non compté
	for i in range(n):
		var st := Weather.state_at(_def, Fx.SEED, T0 + i * step)
		counts[st] = int(counts.get(st, 0)) + 1
		if st != prev:
			if complete:
				(runs.get_or_add(prev, []) as Array).append(run)
			complete = prev != &""
			prev = st
			run = 0.0
		run += step
	var report := ""
	for st: StringName in Weather.STATES:
		var arr: Array = runs.get(st, [])
		var mean := 0.0
		var mn := INF
		for r: float in arr:
			mean += r
			mn = minf(mn, r)
		mean /= maxf(arr.size(), 1)
		report += "%s %.1f %% (%d passages, moy. %.0f s, min %.0f s) ; " % [st, 100.0 * int(counts.get(st, 0)) / n, arr.size(), mean, mn]
	print("    météo : " + report)
	for st: StringName in Weather.STATES:
		var arr: Array = runs.get(st, [])
		var mean := 0.0
		var mn := INF
		for r: float in arr:
			mean += r
			mn = minf(mn, r)
		mean /= maxf(arr.size(), 1)
		assert_true(mn >= 30.0, "%s : aucun passage éclair (%s)" % [st, report])
		assert_true(mean >= 100.0, "%s : quelques minutes en moyenne (%s)" % [st, report])
	var sunny := float(counts.get(Weather.SUNNY, 0)) / n
	var storm := float(counts.get(Weather.STORM, 0)) / n
	assert_true(sunny >= 0.38 and sunny <= 0.56, report)
	assert_true(storm >= 0.05 and storm <= 0.15, report)
	assert_true(float(counts.get(Weather.CLOUDY, 0)) / n >= 0.12, report)
	assert_true(float(counts.get(Weather.RAIN, 0)) / n >= 0.1, report)


## Éclairs : seulement dans l'orage, bornés, au-dessus de l'horizon, déterministes, à peu près à la fréquence voulue.
func test_flashes_only_in_storm_and_deterministic() -> void:
	var flashes := 0
	var storm_s := 0.0
	var dt := 0.05
	# Seconde par seconde sur 8 h : hors orage, aucun éclair ; chaque seconde d'orage est détaillée au 1/20 s.
	for sec in range(8 * 3600):
		var t0 := T0 + sec
		var coarse := Weather.sample_at(_def, Fx.SEED, t0)
		if coarse.state != Weather.STORM:
			if coarse.flash != 0.0:
				fail("éclair hors orage (%s) à t = %f" % [coarse.state, t0])
				return
			continue
		storm_s += 1.0
		var in_flash := Weather.sample_at(_def, Fx.SEED, t0 - dt).flash > 0.0
		for j in range(20):
			var t := t0 + j * dt
			var s := Weather.sample_at(_def, Fx.SEED, t)
			if s.flash > 0.0:
				if s.state != Weather.STORM:
					fail("éclair hors orage (%s) à t = %f" % [s.state, t])
					return
				if s.flash > 1.0 or s.flash_dir.y < 0.15 or absf(s.flash_dir.length() - 1.0) > 0.001:
					fail("éclair hors bornes : %f, %s" % [s.flash, s.flash_dir])
					return
				if not in_flash:
					flashes += 1
					var again := Weather.sample_at(_def, Fx.SEED, t)
					assert_eq(again.flash, s.flash, "même éclair au même instant")
					assert_eq(again.flash_dir, s.flash_dir)
			in_flash = s.flash > 0.0
	assert_true(storm_s > 600.0, "assez d'orage sur 8 h pour mesurer (%.0f s)" % storm_s)
	var per_min := flashes / (storm_s / 60.0)
	print("    éclairs : %d en %.0f s d'orage (%.1f/min)" % [flashes, storm_s, per_min])
	assert_true(per_min > 2.0 and per_min < 9.0, "≈ 5 éclairs/min d'orage : %.1f (%d en %.0f s)" % [per_min, flashes, storm_s])
	# Sans éclair prévu (lightning_per_min = 0) : jamais d'éclair, même en orage.
	_def.storm.lightning_per_min = 0.0
	var t_storm := Fx.knot_time(_def, Fx.SEED, Weather.STORM, T0)
	for i in range(600):
		if Weather.sample_at(_def, Fx.SEED, t_storm + i * 0.1).flash != 0.0:
			fail("éclair alors que lightning_per_min = 0")
			return


func test_storm_plateau_values_and_wind() -> void:
	var t := Fx.knot_time(_def, Fx.SEED, Weather.STORM, T0)
	var s := Weather.sample_at(_def, Fx.SEED, t, 0.3)
	assert_eq(s.state, Weather.STORM)
	assert_eq(s.cloud_cover, 1.0)
	assert_eq(s.rain, 1.0)
	assert_eq(s.storm, 1.0)
	assert_eq(s.day_amount, 0.3)
	assert_true(absf(s.wind.length() - 2.8) < 0.001, "vent d'orage : %s" % s.wind)
	var mix := Weather.mix_at(_def, Fx.SEED, t)
	assert_eq(mix.sun_energy, 0.22)
	assert_eq(mix.fog_distance, 0.48)
	var sunny := Weather.sample_at(_def, Fx.SEED, Fx.knot_time(_def, Fx.SEED, Weather.SUNNY, T0))
	assert_eq(sunny.rain, 0.0)
	assert_eq(sunny.flash, 0.0)
	assert_true(absf(sunny.wind.length() - 1.0) < 0.001)
	var base := _def.wind_direction.normalized()
	assert_true(sunny.wind.normalized().dot(base) >= cos(deg_to_rad(_def.wind_veer_deg)) - 0.001, "le vent tourne de ± wind_veer_deg au plus")


## Perf (World, chaque image) : sample_into remplit un échantillon et des réglages réutilisés, en un seul calcul, avec
## exactement les valeurs de sample_at et mix_at ; rien ne reste d'un appel précédent (éclair, orage) ; sans météo, faux.
func test_sample_into_matches_sample_at_and_mix_at_with_reuse() -> void:
	var out := WeatherSample.new()
	var mix := WeatherStateDef.new()
	var storm_t := Fx.knot_time(_def, Fx.SEED, Weather.STORM, T0)
	var times: Array[float] = []
	for i in range(300):
		times.append(storm_t + i * 0.05)   # orage : éclairs compris
	for i in range(300):
		times.append(T0 + i * 97.0)       # tous les états et transitions
	var flashes := 0
	for t in times:
		assert_true(Weather.sample_into(out, mix, _def, Fx.SEED, t, 0.4), "météo utilisable")
		var ref := Weather.sample_at(_def, Fx.SEED, t, 0.4)
		if not _same(out, ref):
			fail("t = %f : sample_into ≠ sample_at" % t)
			return
		var ref_mix := Weather.mix_at(_def, Fx.SEED, t)
		for p: StringName in [&"cloud_cover", &"rain", &"storm", &"sun_energy", &"shadow_opacity", &"ambient_energy",
				&"ambient_grey", &"fog_distance", &"wind_strength", &"lightning_per_min"]:
			if mix.get(p) != ref_mix.get(p):
				fail("t = %f : %s %s ≠ %s" % [t, p, mix.get(p), ref_mix.get(p)])
				return
		if out.flash > 0.0:
			flashes += 1
	assert_true(flashes > 0, "des éclairs ont été comparés")
	mix.sun_energy = 0.123
	assert_false(Weather.sample_into(out, mix, null, Fx.SEED, T0, 0.5), "sans météo : aucune modulation")
	assert_true(_same(out, Weather.sample_at(null, Fx.SEED, T0, 0.5)), "sans météo : échantillon neuf (ensoleillé, sans éclair)")
	assert_eq(mix.sun_energy, 0.123, "réglages laissés tels quels sans météo")


## WorldDef sans météo, ou météo incomplète : toujours ensoleillé, vent du projet, sans erreur.
func test_without_weather_always_sunny() -> void:
	var s := Weather.sample_at(null, 7, T0, 0.5)
	assert_eq(s.state, Weather.SUNNY)
	assert_eq([s.cloud_cover, s.rain, s.storm, s.flash], [0.0, 0.0, 0.0, 0.0])
	assert_eq(s.wind, Vector2(1, 0.35))
	assert_eq(s.day_amount, 0.5)
	assert_eq(Weather.state_at(null, 7, T0), Weather.SUNNY)
	assert_null(Weather.mix_at(null, 7, T0))
	var broken := Fx.make_def()
	broken.rain = null
	assert_eq(Weather.state_at(broken, 7, T0), Weather.SUNNY)
	assert_null(Weather.mix_at(broken, 7, T0))
	var zero := Fx.make_def()
	for st: WeatherStateDef in zero.states():
		st.chance = 0.0
	assert_eq(Weather.sample_at(zero, 7, T0).state, Weather.SUNNY)


func test_flash_envelope_is_bounded() -> void:
	assert_eq(Weather.flash_envelope(-0.1), 0.0)
	assert_eq(Weather.flash_envelope(1.0), 0.0)
	var peak := 0.0
	for i in range(100):
		var v := Weather.flash_envelope(i / 100.0)
		assert_true(v > 0.0 and v <= 1.0, "un seul éclair, sans trou, sur toute sa durée (x = %.2f : %f)" % [i / 100.0, v])
		peak = maxf(peak, v)
	assert_true(peak > 0.9, "un trait vif")


## Les données du jeu (data/world/island.tres) : une météo complète, ensoleillé le plus fréquent, orage le plus rare.
func test_island_has_weather() -> void:
	var w := load("res://data/world/island.tres") as WorldDef
	assert_not_null(w.weather, "island.tres : météo")
	var states := w.weather.states()
	for st: WeatherStateDef in states:
		assert_not_null(st)
	assert_true(states[0].chance > states[1].chance and states[3].chance < states[2].chance, "ensoleillé domine, orage rare")
	assert_true(states[3].lightning_per_min > 0.0, "éclairs dans l'orage")
