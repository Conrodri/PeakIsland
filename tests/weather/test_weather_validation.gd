# Rôle : tests de la validation de la météo par Db.validate (WorldDef.weather, ContextCondition.weather) — valeurs
# absurdes signalées une par une, météo complète ou absente acceptée — ARCHI §15.1, §4.2.
# Exécution : lanceur de tests headless ; instance neuve de db.gd hors arbre, chargée depuis tests/db/fixtures/valid
# (l'autoload Db réel n'est pas touché), comme tests/db/test_db.gd.
extends TestCase

const Fx := preload("res://tests/weather/weather_fixtures.gd")
const VALID_ROOT := "res://tests/db/fixtures/valid"

var db: Node


func before_each() -> void:
	db = (load("res://core/autoload/db.gd") as GDScript).new()
	db.call("_reload_from", VALID_ROOT)


func after_each() -> void:
	db.free()


func _world(weather: WeatherDef) -> WorldDef:
	var w := WorldDef.new()
	var a := CardAmount.new()
	a.card_id = &"fx_coin"
	w.starting_cards = [a] as Array[CardAmount]
	var site := SiteDef.new()
	site.id = &"fx_town"
	var biome := BiomeDef.new()
	biome.id = &"fx_biome"
	biome.sites = [site] as Array[SiteDef]
	w.biomes = [biome] as Array[BiomeDef]
	w.currency_card = &"fx_coin"
	w.spawn_site = &"fx_town"
	w.weather = weather
	return w


func _weather_msgs(weather: WeatherDef) -> Array[String]:
	db.call("register_test_def", _world(weather))
	var out: Array[String] = []
	for m: String in db.call("validate"):
		if m.contains("météo"):
			out.append(m)
	return out


func test_complete_or_absent_weather_is_valid() -> void:
	db.call("register_test_def", _world(null))
	assert_eq(db.call("validate"), [] as Array[String], "monde sans météo : valide")
	db.call("register_test_def", _world(Fx.make_def()))
	assert_eq(db.call("validate"), [] as Array[String], "météo complète : valide")


func test_absurd_global_values_reported_one_by_one() -> void:
	var cases := {
		"change_period_s": func(d: WeatherDef) -> void: d.change_period_s = -5.0,
		"blend": func(d: WeatherDef) -> void: d.blend = 0.3,
		"flash_slot_s": func(d: WeatherDef) -> void: d.flash_slot_s = 0.0,
		"flash_duration_s": func(d: WeatherDef) -> void: d.flash_duration_s = 9.0,
		"wind_direction": func(d: WeatherDef) -> void: d.wind_direction = Vector2.ZERO,
		"wind_veer_deg": func(d: WeatherDef) -> void: d.wind_veer_deg = -1.0,
	}
	for field: String in cases:
		var d := Fx.make_def()
		(cases[field] as Callable).call(d)
		var msgs := _weather_msgs(d)
		assert_true(msgs.size() >= 1 and msgs[0].contains(field), "%s : %s" % [field, msgs])


func test_absurd_state_values_reported() -> void:
	var cases := {
		"chance": func(d: WeatherDef) -> void: d.cloudy.chance = -1.0,
		"cloud_cover": func(d: WeatherDef) -> void: d.rain.cloud_cover = 2.0,
		"sun_energy": func(d: WeatherDef) -> void: d.storm.sun_energy = NAN,
		"shadow_opacity": func(d: WeatherDef) -> void: d.cloudy.shadow_opacity = -0.1,
		"fog_distance": func(d: WeatherDef) -> void: d.rain.fog_distance = 0.0,
		"wind_strength": func(d: WeatherDef) -> void: d.storm.wind_strength = 50.0,
		"lightning_per_min": func(d: WeatherDef) -> void: d.cloudy.lightning_per_min = 2.0,
		"réglages absents": func(d: WeatherDef) -> void: d.sunny = null,
	}
	for fragment: String in cases:
		var d := Fx.make_def()
		(cases[fragment] as Callable).call(d)
		var msgs := _weather_msgs(d)
		assert_eq(msgs.size(), 1, "%s : un message (%s)" % [fragment, msgs])
		assert_true(msgs.size() == 1 and msgs[0].contains(fragment), "%s : %s" % [fragment, msgs])
	var too_many := Fx.make_def()
	too_many.storm.lightning_per_min = 100.0   # > 60 / flash_slot_s : plus d'un éclair par créneau
	assert_eq(_weather_msgs(too_many).size(), 1)
	var none := Fx.make_def()
	for st: WeatherStateDef in none.states():
		st.chance = 0.0
	var msgs := _weather_msgs(none)
	assert_true(msgs.size() == 1 and msgs[0].contains("somme des chance"), str(msgs))


func test_context_condition_weather_must_be_known() -> void:
	db.call("register_test_def", _world(null))
	var c := ContextCondition.new()
	c.weather = &"neige"
	var r := RecipeDef.new()
	r.id = &"fx_meteo_recipe"
	var o := CardAmount.new()
	o.card_id = &"fx_amulet"
	r.outputs = [o] as Array[CardAmount]
	r.conditions = [c] as Array[Condition]
	db.call("register_test_def", r)
	var bad: Array[String] = []
	for m: String in db.call("validate"):
		if m.contains("neige"):
			bad.append(m)
	assert_eq(bad.size(), 1, str(bad))
	c.weather = Weather.STORM
	for m: String in db.call("validate"):
		assert_false(m.contains("fx_meteo_recipe"), m)
