# Rôle : tests des réglages graphismes lus par World — ombres du soleil, SSAO, distance de vue (rayons du ChunkStreamer,
# brouillard recalculé, plan d'eau complet jusqu'à la distance maximale) — ARCHI §4.8, §15.
# Exécution : lanceur de tests headless ; fichier de réglages temporaire, valeurs par défaut remises ensuite.
extends TestCase

const WORLD_SCENE := "res://systems/world/world.tscn"
const TEST_CFG := "user://test_world_settings.cfg"

var _old_settings_path: String   # chemin du lanceur (temporaire), rétabli après le test


func before_each() -> void:
	_old_settings_path = Settings.settings_path
	Settings.settings_path = TEST_CFG
	Settings.reset_section(&"video")


func after_each() -> void:
	Settings.reset_section(&"video")
	Settings.settings_path = _old_settings_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


func _make_world() -> World:
	var biome := BiomeDef.new()
	biome.id = &"biome_essai"
	biome.chunk_rect = Rect2i(0, 0, 12, 12)
	biome.ground_color = Color(0.3, 0.6, 0.3)
	var def := WorldDef.new()
	def.seed = 99
	def.biomes = [biome]
	Db.register_test_def(def)
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(world)
	world.get_streamer().points_provider = func() -> Array: return [Vector3(400.0, 0.0, 400.0)]
	return world


func _sun(world: World) -> DirectionalLight3D:
	return world.get_node("Sun") as DirectionalLight3D


func _env(world: World) -> Environment:
	return (world.get_node("Environment") as WorldEnvironment).environment


func _settle(streamer: ChunkStreamer) -> void:
	for i in range(1200):
		streamer.update_now()
		if streamer.is_settled():
			return
		await get_tree().process_frame
	fail("le streaming ne se termine pas")


func test_defaults_keep_original_rendering() -> void:
	var world := _make_world()
	assert_true(_sun(world).shadow_enabled, "ombres actives par défaut")
	assert_eq(_sun(world).directional_shadow_max_distance, 100.0, "portée d'origine")
	assert_false(_env(world).ssao_enabled, "SSAO coupée par défaut")
	assert_eq(world.get_streamer().load_radius_chunks, 4)
	assert_eq(world.get_streamer().unload_radius_chunks, 5)


func test_shadows_off_and_levels() -> void:
	var world := _make_world()
	Settings.set_value(&"shadows", 0)
	assert_false(_sun(world).shadow_enabled, "niveau 0 : ombre du soleil coupée")
	Settings.set_value(&"shadows", 1)
	assert_true(_sun(world).shadow_enabled, "niveau 1 : ombre active")
	assert_true(_sun(world).directional_shadow_max_distance < 100.0, "portée réduite aux niveaux bas")
	Settings.set_value(&"shadows", 3)
	assert_eq(_sun(world).directional_shadow_max_distance, 100.0)


func test_shadows_read_at_creation() -> void:
	Settings.set_value(&"shadows", 0)
	var world := _make_world()
	assert_false(_sun(world).shadow_enabled)


func test_ssao_follows_setting() -> void:
	var world := _make_world()
	Settings.set_value(&"ssao", true)
	assert_true(_env(world).ssao_enabled)
	Settings.set_value(&"ssao", false)
	assert_false(_env(world).ssao_enabled)


func test_view_distance_sets_streamer_radii_and_fog() -> void:
	var world := _make_world()
	var streamer := world.get_streamer()
	var env := _env(world)
	var end_at_4 := env.fog_depth_end
	Settings.set_value(&"view_distance", 6)
	assert_eq(streamer.load_radius_chunks, 6)
	assert_eq(streamer.unload_radius_chunks, 7)
	assert_eq(world.get_view_distance(), 6 * 64.0)
	assert_true(env.fog_depth_end > end_at_4, "brouillard repoussé")
	Settings.set_value(&"view_distance", 3)
	assert_eq(streamer.load_radius_chunks, 3)
	assert_eq(streamer.unload_radius_chunks, 4)
	assert_true(world.fog_amount_at(3 * 64.0) > 0.95, "bord des chunks masqué à 3 chunks")
	assert_true(world.fog_amount_at(60.0) < 0.01, "aucun voile près du joueur")


func test_view_distance_loads_and_frees_chunks_live() -> void:
	var world := _make_world()
	var streamer := world.get_streamer()
	Settings.set_value(&"view_distance", 3)
	await _settle(streamer)
	assert_eq(world.get_node("Chunks").get_child_count(), 49, "carré de 7 × 7 chunks à 3")
	Settings.set_value(&"view_distance", 5)
	await _settle(streamer)
	assert_eq(world.get_node("Chunks").get_child_count(), 121, "carré de 11 × 11 chunks à 5")


func test_view_distance_read_at_creation() -> void:
	Settings.set_value(&"view_distance", 3)
	var world := _make_world()
	assert_eq(world.get_streamer().load_radius_chunks, 3)


func test_sea_covers_maximum_view_distance() -> void:
	var choices: Array = Settings.get_option_spec(&"view_distance")["choices"]
	assert_eq(World.MAX_VIEW_CHUNKS, choices[choices.size() - 1][0], "MAX_VIEW_CHUNKS = plus grande distance de vue")
	var world := _make_world()
	var land := Rect2(0.0, 0.0, 12.0 * 64.0, 12.0 * 64.0)
	var reach := (World.MAX_VIEW_CHUNKS + 1) * 64.0
	assert_true(world.sea_bounds().encloses(land.grow(reach)), "mer et fond marin couvrent la distance maximale")
