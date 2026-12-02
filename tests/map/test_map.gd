# Rôle : tests de la carte — image MapData (dimensions, eau, villes, cohérence avec WorldDef et l'île réelle),
# conversions monde ↔ carte, mini-carte (centrée sur le joueur, repère orienté, jour/nuit intégré), grande carte
# (zoom, glisser, bornes), action map_toggle réassignable, ouverture / fermeture par le HUD, aucun monstre dessiné.
# Exécution : lanceur de tests headless.
extends TestCase

const MinimapScript := preload("res://ui/map/minimap.gd")
const MapUIScript := preload("res://ui/map/map_ui.gd")
const MapMarks := preload("res://ui/map/map_marks.gd")
const FakeBook := preload("res://tests/ui/fake_book.gd")
const FakeParts := preload("res://tests/ui/fake_parts.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")

const TMP_SETTINGS := "user://test_settings_map.cfg"
const MPP := 4.0
const TOWN_POS := Vector2(128, 128)
const LAKE_OFFSET := Vector2(60, 0)
const CAMP_POS := Vector2(60, 210)

var _old_settings_path: String
var _saved_cache: MapData
var _nodes: Array[Node] = []


func before_each() -> void:
	_old_settings_path = Settings.settings_path
	Settings.settings_path = TMP_SETTINGS
	Settings.reset_defaults()
	_saved_cache = MapData.cached(Db.world())


func after_each() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	MapData.store_cache(Db.world(), _saved_cache)
	Settings.reset_defaults()
	if FileAccess.file_exists(TMP_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_SETTINGS))
	Settings.settings_path = _old_settings_path


## Monde d'essai : 4 × 4 chunks (256 m) plats à 6 m, une ville avec un lac, un camp ; la mer autour.
func _small_world() -> WorldDef:
	var def := WorldDef.new()
	def.seed = 3
	var biome := BiomeDef.new()
	biome.chunk_rect = Rect2i(0, 0, 4, 4)
	biome.base_height = 6.0
	biome.height_scale = 0.0
	biome.ground_color = Color(0.3, 0.6, 0.25)
	var town := SiteDef.new()
	town.id = &"t_ville"
	town.display_name = "Ville d'essai"
	town.position = TOWN_POS
	town.flatten_radius = 50.0
	town.is_town = true
	var lake := LakeDef.new()
	lake.offset = LAKE_OFFSET
	lake.radii = Vector2(14, 14)
	town.lakes.append(lake)
	biome.sites.append(town)
	var camp := SiteDef.new()
	camp.id = &"t_camp"
	camp.display_name = "Camp d'essai"
	camp.position = CAMP_POS
	camp.flatten_radius = 20.0
	biome.sites.append(camp)
	def.biomes.append(biome)
	return def


func _pixel(data: MapData, world: Vector2) -> Color:
	var px := data.world_to_pixel(world).floor()
	return data.image.get_pixel(int(px.x), int(px.y))


func _same_color(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01


## Eau douce d'un lac sur la carte : lake_water_color du biome (opaque).
func _lake_water(biome: BiomeDef) -> Color:
	var c := biome.lake_water_color
	c.a = 1.0
	return c


## Couleur attendue d'un pixel de mer (sous le niveau de la mer) : water_color du biome local, assombrie avec la profondeur.
func _sea_expected(data: MapData, def: WorldDef, world: Vector2) -> Color:
	var px := data.world_to_pixel(world).floor()
	var centre := data.pixel_to_world(px + Vector2(0.5, 0.5))
	var gen := WorldGen.new(def)
	var water := gen.blend_color(gen.biome_weights(centre.x, centre.y), &"water_color")
	water.a = 1.0
	var depth := def.sea_level - gen.height_at(centre.x, centre.y)
	return water.lerp(MapData.COLOR_SEA_DEEP, clampf(depth / MapData.SEA_DEPTH_SHADE, 0.0, 1.0))


func _is_water(c: Color) -> bool:
	return c.b > c.r + 0.15 and c.b > c.g


func _keep(n: Node) -> Node:
	_nodes.append(n)
	add_child(n)
	return n


## Grande carte à la taille de la fenêtre du jeu (la fenêtre headless ne fait que 64 × 64 px).
func _new_big_map() -> MapUIScript:
	var big: MapUIScript = _keep(MapUIScript.new())
	big.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	big.size = Vector2(1280, 720)
	return big


# --- MapData -------------------------------------------------------------------------------------

func test_image_dimensions_and_bounds() -> void:
	var data := MapData.build(_small_world(), MPP)
	assert_not_null(data)
	var expected := Rect2(Vector2(-MapData.MARGIN_M, -MapData.MARGIN_M), Vector2(256, 256) + Vector2.ONE * 2.0 * MapData.MARGIN_M)
	assert_eq(data.world_rect, expected, "emprise = biomes + marge de mer")
	var side := ceili(expected.size.x / MPP)
	assert_eq(data.get_size(), Vector2i(side, side), "un pixel = %.0f m" % MPP)
	assert_eq(data.image.get_format(), Image.FORMAT_RGB8)


func test_world_pixel_conversion() -> void:
	var data := MapData.build(_small_world(), MPP)
	assert_eq(data.world_to_pixel(data.world_rect.position), Vector2.ZERO, "coin nord-ouest = pixel (0, 0)")
	assert_eq(data.world_to_pixel(Vector2(0, 0)), Vector2(MapData.MARGIN_M, MapData.MARGIN_M) / MPP)
	assert_eq(data.world_to_pixel(Vector2(256, 100)), Vector2(256 + MapData.MARGIN_M, 100 + MapData.MARGIN_M) / MPP,
		"x monde → x image, z monde → y image (nord en haut)")
	for p: Vector2 in [Vector2(12.5, -40), Vector2(300, 7)]:
		assert_eq(data.pixel_to_world(data.world_to_pixel(p)), p, "aller-retour monde ↔ pixel")


func test_image_matches_world_def() -> void:
	var data := MapData.build(_small_world(), MPP)
	assert_true(_same_color(_pixel(data, TOWN_POS + LAKE_OFFSET), _lake_water(BiomeDef.new())), "centre du lac : eau douce")
	assert_true(_same_color(_pixel(data, TOWN_POS), MapData.COLOR_TOWN), "centre de la ville : marquée")
	assert_true(_is_water(_pixel(data, Vector2(-60, -60))), "hors des biomes : la mer")
	assert_true(_is_water(_pixel(data, Vector2(128, 300))), "au sud de l'île : la mer")
	var camp := _pixel(data, CAMP_POS)
	assert_false(_same_color(camp, MapData.COLOR_TOWN), "un lieu qui n'est pas une ville n'est pas peint en ville")
	assert_false(_is_water(camp), "le camp est sur la terre")
	var land := _pixel(data, Vector2(210, 40))
	assert_true(land.g > land.r and land.g > land.b, "terre : couleur du biome (verte), obtenu %s" % land)


func test_map_colors_follow_biome_def() -> void:
	var def := _small_world()
	var biome := def.biomes[0]
	biome.water_color = Color(0.6, 0.1, 0.2, 0.5)
	biome.lake_water_color = Color(0.2, 0.9, 0.7, 1.0)
	biome.road_color = Color(0.9, 0.1, 0.9)
	var data := MapData.build(def, MPP)
	assert_true(_same_color(_pixel(data, TOWN_POS + LAKE_OFFSET), Color(0.2, 0.9, 0.7)), "lac = BiomeDef.lake_water_color")
	var shore := Vector2(-6, 128)   # mer peu profonde au pied de la côte ouest
	assert_true(_pixel(data, shore).r > 0.3, "mer peu profonde teintée par BiomeDef.water_color (%s)" % _pixel(data, shore))
	assert_true(_same_color(_pixel(data, shore), _sea_expected(data, def, shore)), "mer = water_color assombrie selon la profondeur")


## T22 : un lac (eau douce) se distingue de la mer peu profonde, avec les couleurs par défaut.
func test_lake_is_distinct_from_shallow_sea() -> void:
	var def := _small_world()
	var data := MapData.build(def, MPP)
	var lake := _pixel(data, TOWN_POS + LAKE_OFFSET)
	var shallow := def.biomes[0].water_color
	assert_true(_is_water(lake), "un lac reste de l'eau (%s)" % lake)
	assert_true(Vector3(lake.r - shallow.r, lake.g - shallow.g, lake.b - shallow.b).length() > 0.15,
			"teinte du lac distincte de la mer peu profonde (%s / %s)" % [lake, shallow])


## T22 : la mer et la terre de la carte prennent les couleurs du biome local, plus celles du premier biome.
func test_map_sea_and_ground_follow_the_local_biome() -> void:
	var def := _small_world()
	var east := BiomeDef.new()
	east.id = &"t_est"
	east.chunk_rect = Rect2i(8, 0, 4, 4)   # 512 → 768 m : 256 m de mer entre les deux
	east.base_height = 6.0
	east.height_scale = 0.0
	east.ground_color = Color(0.7, 0.3, 0.3)
	east.water_color = Color(0.5, 0.1, 0.5, 0.8)
	def.biomes.append(east)
	var data := MapData.build(def, MPP)
	var west_shore := Vector2(-6, 128)
	var east_shore := Vector2(774, 128)
	assert_true(_same_color(_pixel(data, west_shore), _sea_expected(data, def, west_shore)), "mer de l'ouest")
	assert_true(_same_color(_pixel(data, east_shore), _sea_expected(data, def, east_shore)), "mer de l'est")
	assert_true(_pixel(data, east_shore).r > _pixel(data, west_shore).r + 0.1, "chaque mer a sa teinte (%s / %s)"
			% [_pixel(data, east_shore), _pixel(data, west_shore)])
	var land := _pixel(data, Vector2(700, 200))
	assert_true(land.r > land.g, "terre de l'est : son ground_color (%s)" % land)


func test_places_come_from_world_def() -> void:
	var data := MapData.build(_small_world(), MPP)
	assert_eq(data.places.size(), 2)
	assert_eq(data.places[0]["name"], "Ville d'essai")
	assert_true(data.places[0]["is_town"])
	assert_eq(data.places[1]["pos"], CAMP_POS)
	assert_false(data.places[1]["is_town"])
	assert_eq(data.place_at(TOWN_POS + Vector2(10, 0)).get("name", ""), "Ville d'essai")
	assert_true(data.place_at(Vector2(220, 220)).is_empty(), "hors de tout lieu")


func test_real_island_lakes_towns_and_sea() -> void:
	var def := Db.world()
	assert_not_null(def, "île chargée par Db")
	var data := MapData.build(def, 8.0)
	var towns := 0
	var lakes := 0
	for biome: BiomeDef in def.biomes:
		for site: SiteDef in biome.sites:
			for lake: LakeDef in site.lakes:
				lakes += 1
				assert_true(_same_color(_pixel(data, site.position + lake.offset), _lake_water(biome)),
					"lac de %s en eau douce (lake_water_color)" % site.display_name)
			if site.is_town:
				towns += 1
				assert_true(_same_color(_pixel(data, site.position), MapData.COLOR_TOWN), "%s marquée" % site.display_name)
	assert_true(towns >= 3, "trois villes sur l'île")
	assert_true(lakes >= 1, "au moins un lac (Port-Goujon)")
	assert_true(_is_water(data.image.get_pixel(0, 0)), "coin de la carte : la mer")
	var site_count := 0
	for biome: BiomeDef in def.biomes:
		site_count += biome.sites.size()
	assert_eq(data.places.size(), site_count, "un lieu sur la carte par site du monde")


func test_cache_per_world_def() -> void:
	var def := _small_world()
	var data := MapData.build(def, MPP)
	MapData.store_cache(def, data)
	assert_eq(MapData.cached(def), data)
	assert_null(MapData.cached(_small_world()), "autre WorldDef : rien en cache")


func test_build_rejects_null_def() -> void:
	begin_expect_errors()
	assert_null(MapData.build(null))
	end_expect_errors(1)


# --- Mini-carte ----------------------------------------------------------------------------------

func test_minimap_centres_on_player_with_heading() -> void:
	var mini: MinimapScript = _keep(MinimapScript.new())
	mini.set_map_data(MapData.build(_small_world(), MPP))
	var player := _keep(Node3D.new()) as Node3D
	player.global_position = Vector3(TOWN_POS.x, 6, TOWN_POS.y)
	mini.track(player, func() -> float: return PI * 0.5)
	var half := MinimapScript.MAP_SIZE * 0.5
	assert_eq(mini.world_to_view(TOWN_POS), Vector2(half, half), "joueur au centre")
	assert_eq(mini.world_to_view(TOWN_POS + Vector2(MinimapScript.SPAN_M * 0.25, 0)), Vector2(half * 1.5, half),
		"un quart de l'étendue à l'est → trois quarts de la largeur")
	var players := mini.get_marks().filter(func(m: Dictionary) -> bool: return m["kind"] == &"player")
	assert_eq(players.size(), 1)
	assert_eq(players[0]["pos"], Vector2(half, half))
	assert_eq(players[0]["yaw"], PI * 0.5, "orientation lue sur la vue")
	assert_eq(MapMarks.heading_dir(0.0), Vector2(0, -1), "lacet 0 : vers le nord (haut)")
	assert_true(MapMarks.heading_dir(PI * 0.5).is_equal_approx(Vector2(-1, 0)), "lacet +90° : vers l'ouest (-X)")
	assert_eq(mini.get_place_name(), "Ville d'essai")
	player.global_position = Vector3(220, 6, 220)
	assert_eq(mini.get_place_name(), "", "hors de tout lieu")


func test_minimap_redraws_only_when_player_moves_or_turns() -> void:
	var mini: MinimapScript = _keep(MinimapScript.new())
	mini.set_map_data(MapData.build(_small_world(), MPP))
	var player := _keep(Node3D.new()) as Node3D
	player.global_position = Vector3(TOWN_POS.x, 6, TOWN_POS.y)
	var yaw := [0.0]
	mini.track(player, func() -> float: return yaw[0])
	var base := mini.get_redraw_requests()
	for i in 5:
		mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base, "immobile : aucun dessin demandé")
	player.global_position += Vector3(0.1, 0, 0)   # 0,1 m = 0,075 px
	mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base, "déplacement sous le seuil : aucun dessin")
	player.global_position += Vector3(2.0, 0, 0)   # ≈ 1,6 px
	mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base + 1, "déplacement au-delà du seuil : un dessin")
	mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base + 1, "puis plus rien")
	yaw[0] = deg_to_rad(0.5)
	mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base + 1, "rotation sous le seuil : aucun dessin")
	yaw[0] = deg_to_rad(5.0)
	mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base + 2, "rotation au-delà du seuil : un dessin")
	mini.set_map_data(MapData.build(_small_world(), MPP))
	assert_eq(mini.get_redraw_requests(), base + 3, "nouvelles données : un dessin")


func test_map_marks_shared_helpers() -> void:
	var places: Array = [{"pos": Vector2(10, 10), "name": "A", "is_town": true},
		{"pos": Vector2(500, 500), "name": "B", "is_town": false}]
	var ident := func(p: Vector2) -> Vector2: return p
	assert_eq(MapMarks.place_marks(places, ident).size(), 2, "sans zone : tous les lieux")
	var kept := MapMarks.place_marks(places, ident, Rect2(0, 0, 100, 100))
	assert_eq(kept.size(), 1, "avec zone : seul le lieu dedans")
	assert_eq(kept[0]["kind"], &"town")
	assert_eq(MapMarks.player_mark(Vector2(1, 2), 0.5)["yaw"], 0.5)
	assert_true(MapMarks.gold_frame(4) == MapMarks.gold_frame(4), "bordure mise en cache")
	assert_true(MapMarks.gold_frame(4) != MapMarks.gold_frame(6), "un style par rayon")


func test_minimap_contains_day_night() -> void:
	var mini: MinimapScript = _keep(MinimapScript.new())
	var dn := mini.get_day_night()
	assert_not_null(dn)
	assert_eq(dn.get_parent(), mini, "indicateur jour/nuit intégré à la mini-carte")
	assert_true(dn.position.y >= MinimapScript.MAP_SIZE, "sous la carte")
	assert_eq(dn.size.x, MinimapScript.MAP_SIZE, "même largeur que la carte")


func test_no_monster_drawn() -> void:
	var data := MapData.build(_small_world(), MPP)
	var mini: MinimapScript = _keep(MinimapScript.new())
	var big := _new_big_map()
	mini.set_map_data(data)
	big.set_map_data(data)
	var player := _keep(Node3D.new()) as Node3D
	player.global_position = Vector3(TOWN_POS.x, 6, TOWN_POS.y)
	mini.track(player)
	big.track(player)
	var monster := (load("res://systems/monsters/monster_base.tscn") as PackedScene).instantiate() as Monster
	monster.def = MonsterDef.new()
	monster.def.id = &"t_loup"
	_keep(monster)
	monster.global_position = Vector3(TOWN_POS.x + 10, 6, TOWN_POS.y)
	for marks: Array in [mini.get_marks(), big.get_marks()]:
		for m: Dictionary in marks:
			assert_true(m["kind"] in [&"town", &"site", &"player"], "repère inattendu %s" % m)
	assert_eq(big.get_marks().size(), data.places.size() + 1, "grande carte : les lieux et le joueur, rien d'autre")


# --- Grande carte --------------------------------------------------------------------------------

func test_map_ui_open_close_blocks_cursor() -> void:
	var big := _new_big_map()
	big.set_map_data(MapData.build(_small_world(), MPP))
	assert_false(big.is_open())
	big.open()
	assert_true(big.visible and big.is_open())
	assert_true(Events.is_ui_blocking(), "curseur libre pendant l'ouverture")
	Events.ui_close_requested.emit()
	assert_false(big.is_open(), "Échap (ui_close_requested) ferme la carte")
	assert_false(Events.is_ui_blocking(), "curseur rendu au jeu")
	big.toggle()
	assert_true(big.is_open())
	Events.death_screen_requested.emit({})
	assert_false(big.is_open(), "la mort ferme la carte")
	assert_false(Events.is_ui_blocking())


func test_map_ui_zoom_keeps_point_under_cursor() -> void:
	var big := _new_big_map()
	var data := MapData.build(_small_world(), MPP)
	big.set_map_data(data)
	big.open()
	var fit := big.get_fit_zoom()
	assert_eq(big.get_zoom(), fit, "ouverture : vue d'ensemble")
	assert_eq(big.get_center(), data.world_rect.get_center())
	var town_at := big.world_to_frame(TOWN_POS)
	big.zoom_at(town_at, 2.0)
	assert_eq(big.get_zoom(), fit * 2.0)
	assert_true(big.frame_to_world(town_at).is_equal_approx(TOWN_POS), "le point sous le curseur reste fixe")
	for i in range(20):
		big.zoom_at(town_at, 2.0)
	assert_eq(big.get_zoom(), fit * MapUIScript.MAX_ZOOM_FACTOR, "zoom borné en haut")
	for i in range(40):
		big.zoom_at(town_at, 0.5)
	assert_eq(big.get_zoom(), fit, "zoom borné en bas (vue d'ensemble)")
	big.close()


func test_map_ui_wheel_and_drag() -> void:
	var big := _new_big_map()
	var data := MapData.build(_small_world(), MPP)
	big.set_map_data(data)
	big.open()
	var fit := big.get_zoom()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = big.world_to_frame(TOWN_POS)
	big._on_frame_input(wheel)
	assert_eq(big.get_zoom(), fit * MapUIScript.ZOOM_STEP, "molette vers le haut : zoom avant")
	var before := big.get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	big._on_frame_input(press)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(40, -20)
	big._on_frame_input(motion)
	var expected := before - Vector2(40, -20) / big.get_zoom()
	assert_true(big.get_center().is_equal_approx(expected), "glisser : la carte suit la souris")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	big._on_frame_input(release)
	big._on_frame_input(motion)
	assert_true(big.get_center().is_equal_approx(expected), "bouton relâché : plus de déplacement")
	big.pan(Vector2(1.0e6, 1.0e6))
	assert_eq(big.get_center(), data.world_rect.position, "centre borné à la carte")
	big.close()


func test_map_ui_world_to_frame() -> void:
	var big := _new_big_map()
	var data := MapData.build(_small_world(), MPP)
	big.set_map_data(data)
	big.open()
	var size := (big.get_node("Frame") as Control).size
	assert_eq(size, Vector2(1280, 720) - Vector2(MapUIScript.FRAME_MARGINS.x + MapUIScript.FRAME_MARGINS.z,
		MapUIScript.FRAME_MARGINS.y + MapUIScript.FRAME_MARGINS.w), "cadre = fenêtre moins les marges")
	assert_eq(big.world_to_frame(data.world_rect.get_center()), size * 0.5, "centre de la carte au centre du cadre")
	var p := Vector2(30, 200)
	assert_true(big.frame_to_world(big.world_to_frame(p)).is_equal_approx(p), "aller-retour monde ↔ cadre")
	var towns := big.get_marks().filter(func(m: Dictionary) -> bool: return m["kind"] == &"town")
	assert_eq(towns.size(), 1)
	assert_eq(towns[0]["name"], "Ville d'essai", "nom du lieu affiché")
	assert_eq(towns[0]["pos"], big.world_to_frame(TOWN_POS))
	big.close()


# --- Touche et HUD -------------------------------------------------------------------------------

func test_map_action_is_remappable() -> void:
	assert_true(InputMap.has_action(&"map_toggle"))
	assert_true(Settings.get_remappable_actions().has(&"map_toggle"))
	assert_eq(Settings.get_action_label(&"map_toggle"), "Ouvrir / fermer la carte")
	assert_eq(Settings.get_binding_text(&"map_toggle"), "M", "M par défaut")
	var n := InputEventKey.new()
	n.physical_keycode = KEY_N
	Settings.rebind(&"map_toggle", n)
	assert_eq(Settings.get_binding_text(&"map_toggle"), "N")
	var b := InputEventKey.new()
	b.physical_keycode = KEY_B
	Settings.rebind(&"map_toggle", b)
	assert_eq(Settings.get_binding_text(&"map_toggle"), "B")
	assert_eq(Settings.get_binding_text(&"book_browse"), "N", "échange avec l'action qui portait la touche")
	Settings._restore_defaults()
	Settings.load_settings()
	assert_eq(Settings.get_binding_text(&"map_toggle"), "B", "touche relue au redémarrage")


func test_hud_toggles_map() -> void:
	MapData.store_cache(Db.world(), MapData.build(_small_world(), 8.0))   # évite le calcul de l'île entière
	Fixtures.register_basic()
	var book := _keep(FakeBook.new()) as FakeBook
	var equipment := _keep(Equipment.new()) as Equipment
	var health := _keep(Health.new()) as Health
	health.hp = 100.0
	var targets := _keep(FakeParts.FakeTargets.new()) as Node
	var melee := _keep(FakeParts.FakeMelee.new()) as Node
	var hud := (load("res://ui/hud/hud.tscn") as PackedScene).instantiate() as CanvasLayer
	_keep(hud)
	hud.call("_bind_parts", book, equipment, health, targets, melee, Callable(), Callable())
	var map_ui := hud.get_node("MapUI") as MapUIScript
	var mini := hud.get_node("Minimap") as MinimapScript
	assert_true(mini.has_map_data(), "mini-carte servie par le cache")
	assert_not_null(mini.get_node("DayNight"), "jour/nuit dans la mini-carte, pas en double dans le HUD")
	assert_null(hud.get_node_or_null("DayNight"))
	assert_true(map_ui.get_index() < hud.get_node("DeathScreen").get_index(), "l'écran de mort passe au-dessus")
	assert_true(_press(hud, &"map_toggle"), "entrée consommée")
	assert_true(map_ui.is_open(), "M ouvre la carte")
	assert_true(Events.is_ui_blocking(), "curseur libre")
	_press(hud, &"book_browse")
	assert_false(bool(hud.get_node("BookUI").call("is_blocking")), "B n'ouvre pas le livre par-dessus la carte")
	assert_true(_press(hud, &"map_toggle"))
	assert_false(map_ui.is_open(), "M referme la carte")
	assert_false(Events.is_ui_blocking(), "curseur rendu")
	_press(hud, &"map_toggle")
	_press(hud, &"ui_cancel")
	assert_false(map_ui.is_open(), "Échap ferme la carte")
	assert_false(Events.is_ui_blocking())
	Events.set_ui_blocking(&"t_autre", true)
	_press(hud, &"map_toggle")
	assert_false(map_ui.is_open(), "un autre panneau à curseur libre est ouvert : pas de carte")
	Events.set_ui_blocking(&"t_autre", false)
	hud.call("_bind_parts", null, null, null, null, null, Callable(), Callable())


func _press(hud: Node, action: StringName) -> bool:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return bool(hud.call("_handle_input", e))


## Calcul parallèle par lignes : image identique, octet pour octet, à la méthode séquentielle d'origine (un seul Image,
## set_pixel pixel par pixel), sur le monde d'essai et sur une zone de l'île réelle.
func test_parallel_build_matches_sequential_reference() -> void:
	var defs: Array[WorldDef] = [_small_world(), load("res://data/world/island.tres") as WorldDef]
	for def in defs:
		var mpp := MPP if def == defs[0] else 16.0
		var data := MapData.build(def, mpp)
		var ref := MapData.new()
		ref.meters_per_pixel = mpp
		ref.world_rect = data.world_rect
		ref.places = data.places
		var w := data.image.get_width()
		var h := data.image.get_height()
		var gen := WorldGen.new(def)
		var heights := PackedFloat32Array()
		heights.resize(w * h)
		for j in range(h):
			for i in range(w):
				var p := ref.pixel_to_world(Vector2(i + 0.5, j + 0.5))
				heights[j * w + i] = gen.height_at(p.x, p.y)
		var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
		var light := Vector3(-1.0, 1.4, -1.0).normalized()
		for j in range(h):
			for i in range(w):
				var p := ref.pixel_to_world(Vector2(i + 0.5, j + 0.5))
				img.set_pixel(i, j, ref._pixel_color(def, gen, p, heights[j * w + i], heights, w, h, i, j, light, light.y))
		assert_true(img.get_data() == data.image.get_data(), "image parallèle identique à la méthode séquentielle (%dx%d)" % [w, h])
