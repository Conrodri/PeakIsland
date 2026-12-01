# Rôle : tests du branchement de la météo dans le monde (World._update_lighting) — orage : soleil plus faible, ombres
# adoucies, ambiante plus grise et plus sombre, brouillard plus proche ; ensoleillé : rien ne change ; WorldDef sans
# météo : lumière d'avant ; sans affichage, aucun WeatherFx ; avec affichage (simulé), WeatherFx instancié et appelé ;
# contexte de jeu (« weather ») et ContextCondition.weather — ARCHI §15.1, §6.1.
# Exécution : lanceur de tests headless (pair hors-ligne = serveur). L'instant de la météo est choisi en décalant
# Game._server_time_offset (remis à 0 après chaque test).
extends TestCase

const Fx := preload("res://tests/weather/weather_fixtures.gd")
const WORLD_SCENE := "res://systems/world/world.tscn"


func after_each() -> void:
	Game._server_time_offset = 0.0
	Vfx.force_display = false
	Game.set_time_of_day(0.0)


func _make_def(with_weather: bool) -> WorldDef:
	var biome := BiomeDef.new()
	biome.id = &"meteo_biome"
	biome.chunk_rect = Rect2i(0, 0, 4, 4)
	biome.ground_color = Color(0.3, 0.6, 0.3)
	var def := WorldDef.new()
	def.seed = Fx.SEED
	def.biomes = [biome]
	if with_weather:
		def.weather = Fx.make_def()
	return def


func _make_world(def: WorldDef) -> World:
	Db.register_test_def(def)
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	world.get_node("ChunkStreamer").set("points_provider", func() -> Array: return [])
	add_child(world)
	return world


## Place l'horloge serveur sur un palier pur de l'état voulu (tirage exact : immobile pendant tout le test).
func _go_to(def: WorldDef, state: StringName) -> void:
	var now := Time.get_unix_time_from_system()
	var t := Fx.knot_time(def.weather, def.seed, state, now)
	assert_true(t > 0.0, "un instant « %s » existe" % state)
	Game._server_time_offset = t - now


func test_storm_dims_sun_greys_ambient_and_brings_fog_closer() -> void:
	var def := _make_def(true)
	var world := _make_world(def)
	var env := (world.get_node("Environment") as WorldEnvironment).environment
	var sun := world.get_node("Sun") as DirectionalLight3D
	Game.set_time_of_day(0.35)
	_go_to(def, Weather.SUNNY)
	await wait_frames(2)
	assert_eq(world.get_weather().state, Weather.SUNNY)
	assert_true(absf(sun.light_energy - World.SUN_ENERGY_DAY) < 0.01, "ensoleillé : plein soleil (%.2f)" % sun.light_energy)
	assert_eq(sun.shadow_opacity, 1.0)
	var clear_amb := env.ambient_light_energy * env.ambient_light_color.get_luminance()
	var clear_sat := env.ambient_light_color.s
	var clear_fog_end := env.fog_depth_end
	var clear_fog_at_150 := world.fog_amount_at(150.0)
	_go_to(def, Weather.STORM)
	await wait_frames(2)
	var s := world.get_weather()
	assert_eq(s.state, Weather.STORM)
	assert_eq(s.cloud_cover, 1.0)
	assert_true(absf(sun.light_energy - World.SUN_ENERGY_DAY * 0.22) < 0.01, "orage : soleil voilé (%.2f)" % sun.light_energy)
	assert_true(sun.shadow_opacity < 0.5, "ombres adoucies (%.2f)" % sun.shadow_opacity)
	assert_true(env.ambient_light_energy * env.ambient_light_color.get_luminance() < clear_amb, "ambiante plus sombre")
	assert_true(env.ambient_light_color.s < clear_sat * 0.5, "ambiante plus grise (%.2f / %.2f)" % [env.ambient_light_color.s, clear_sat])
	assert_true(absf(env.fog_depth_end - clear_fog_end * 0.48) < 0.5, "brouillard plus proche (%.0f / %.0f)" % [env.fog_depth_end, clear_fog_end])
	assert_true(world.fog_amount_at(150.0) > clear_fog_at_150, "plus de voile à 150 m sous l'orage")
	# La nuit, l'orage assombrit aussi la lune ; la météo suit day_amount.
	Game.set_time_of_day(0.85)
	await wait_frames(2)
	assert_true(absf(sun.light_energy - World.SUN_ENERGY_NIGHT * 0.22) < 0.01, "lune voilée (%.2f)" % sun.light_energy)
	assert_true(world.get_weather().day_amount < 0.01, "nuit transmise aux effets")


## WorldDef sans météo : exactement la lumière d'avant, échantillon ensoleillé, aucun effet de météo.
func test_world_without_weather_is_unchanged() -> void:
	var world := _make_world(_make_def(false))
	var sun := world.get_node("Sun") as DirectionalLight3D
	var env := (world.get_node("Environment") as WorldEnvironment).environment
	Game.set_time_of_day(0.35)
	await wait_frames(2)
	assert_eq(world.get_weather().state, Weather.SUNNY)
	assert_true(absf(sun.light_energy - World.SUN_ENERGY_DAY) < 0.01)
	assert_eq(sun.shadow_opacity, 1.0)
	assert_eq(env.ambient_light_color, World.AMBIENT_COLOR_NIGHT.lerp(World.AMBIENT_COLOR_DAY, 1.0))
	assert_eq(env.fog_depth_end, world.get_view_distance() * World.FOG_END_FRACTION)
	assert_null(world.get_node_or_null("WeatherFx"))


## Serveur sans affichage (headless) : aucun nœud d'effet, aucune erreur, même en plein orage.
func test_headless_has_no_fx_and_no_error() -> void:
	var def := _make_def(true)
	_go_to(def, Weather.STORM)
	var world := _make_world(def)
	await wait_frames(5)
	assert_false(Vfx.has_display())
	assert_null(world.get_node_or_null("WeatherFx"), "pas d'effets sans affichage")
	assert_eq(world.get_weather().state, Weather.STORM, "l'échantillon est calculé quand même (lumière)")


## Avec affichage (simulé) : WeatherFx instancié sous le monde, setup puis apply chaque image ; vent modifié puis
## rendu aux valeurs du projet à la sortie du monde.
func test_with_display_instantiates_fx() -> void:
	Vfx.force_display = true
	var def := _make_def(true)
	_go_to(def, Weather.RAIN)
	var world := _make_world(def)
	await wait_frames(3)
	var fx := world.get_node_or_null("WeatherFx")
	assert_not_null(fx, "WeatherFx instancié")
	assert_true(fx is WeatherFx, "racine WeatherFx")
	assert_eq(world.get_weather().state, Weather.RAIN)
	assert_true(world.get("_wind_set"), "vent de la météo appliqué")
	world.queue_free()
	await wait_frames(2)
	Vfx.force_display = false


## Contexte de jeu : « weather » = état courant, identique au calcul pur ; ContextCondition.weather le filtre.
func test_context_has_weather_and_condition_filters_it() -> void:
	var def := _make_def(true)
	_go_to(def, Weather.STORM)
	Game._world_def = def   # contexte sans session complète : seule la définition du monde compte pour la météo
	var ctx := Game.get_context(999)   # joueur absent : avertissement attendu, contexte quand même rempli
	Game._world_def = null
	assert_eq(ctx.get("weather"), Weather.STORM)
	var c := ContextCondition.new()
	c.weather = Weather.STORM
	assert_true(c._matches({"night": false, "site": &"", "area": &"", "weather": &"storm"}))
	assert_false(c._matches({"night": false, "site": &"", "area": &"", "weather": &"sunny"}))
	var any := ContextCondition.new()
	assert_true(any._matches({"night": false, "site": &"", "area": &""}), "météo indifférente : contexte d'avant accepté")
	begin_expect_errors()
	assert_false(c._matches({"night": false, "site": &"", "area": &""}), "météo exigée, contexte sans météo : faux")
	end_expect_errors(1)
