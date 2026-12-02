# Rôle : tests de World (requêtes spatiales, respawn, zones, brouillard et nuit), de ChunkStreamer (chargement / libération par
# points d'intérêt, nommage, collision, sites) et d'AreaTag. Utilise des définitions construites en code.
# Exécution : lanceur de tests headless (pair hors-ligne = serveur).
extends TestCase


# TerrainChunk ne calcule maillage, couleurs et décors qu'avec un affichage : simulé ici (remis à false ensuite).
func before_each() -> void:
	Vfx.force_display = true


func after_each() -> void:
	Vfx.force_display = false

const WORLD_SCENE := "res://systems/world/world.tscn"
const TEST_SITE_PATH := "user://t3_test_site.tscn"

var _poi: Vector3 = Vector3(200.0, 0.0, 200.0)


func _make_def(site_scene: String) -> WorldDef:
	var site := SiteDef.new()
	site.id = &"ville_essai"
	site.display_name = "Ville d'essai"
	site.scene_path = site_scene
	site.position = Vector2(400.0, 400.0)
	site.flatten_radius = 40.0
	site.load_radius = 120.0
	site.is_town = true
	site.tavern_offset = Vector3(10.0, 0.0, 5.0)
	site.cemetery_offset = Vector3(-20.0, 0.0, -15.0)
	var biome := BiomeDef.new()
	biome.id = &"biome_essai"
	biome.chunk_rect = Rect2i(0, 0, 12, 12)
	biome.ground_color = Color(0.3, 0.6, 0.3)
	biome.sites = [site]
	var def := WorldDef.new()
	def.seed = 99
	def.biomes = [biome]
	def.spawn_site = site.id
	return def


func _make_world(site_scene: String = "") -> World:
	Db.register_test_def(_make_def(site_scene))
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(world)
	var streamer := world.get_streamer()
	streamer.points_provider = func() -> Array: return [_poi]
	return world


func _settle(streamer: ChunkStreamer) -> void:
	streamer.update_now()
	for i in range(1200):
		if streamer.is_settled():
			return
		await get_tree().process_frame
	fail("le streaming ne se termine pas")


func test_spatial_queries() -> void:
	var world := _make_world()
	var h := world.height_at(300.0, 300.0)
	assert_eq(world.snap_to_ground(Vector3(300.0, 99.0, 300.0)), Vector3(300.0, h, 300.0))
	var site_pos := world.get_site_position(&"ville_essai")
	assert_eq(site_pos.x, 400.0)
	assert_eq(site_pos.z, 400.0)
	assert_eq(site_pos.y, world.height_at(400.0, 400.0))
	assert_eq(world.site_at(Vector3(410.0, 0.0, 395.0)), &"ville_essai")
	assert_eq(world.site_at(Vector3(100.0, 0.0, 100.0)), &"")


func test_respawn_on_ground_for_unloaded_site() -> void:
	var world := _make_world("res://inexistante/ville.tscn")
	_poi = Vector3(2000.0, 0.0, 2000.0)   # loin de tout : aucun site chargé
	world.get_streamer().update_now()
	assert_null(world.get_streamer().get_site_node(&"ville_essai"))
	var tavern := world.get_respawn_position(&"ville_essai", &"tavern")
	var cemetery := world.get_respawn_position(&"ville_essai", &"cemetery")
	assert_eq(tavern.x, 410.0)
	assert_eq(tavern.z, 405.0)
	assert_eq(tavern.y, world.height_at(410.0, 405.0))
	assert_eq(cemetery.x, 380.0)
	assert_eq(cemetery.z, 385.0)
	assert_eq(cemetery.y, world.height_at(380.0, 385.0))


func test_unknown_site_is_reported() -> void:
	var world := _make_world()
	begin_expect_errors()
	var p := world.get_respawn_position(&"nulle_part", &"tavern")
	var q := world.get_site_position(&"nulle_part")
	var n := end_expect_errors(2)
	assert_eq(n, 2)
	assert_false(p.is_finite(), "site inconnu : résultat invalide explicite, pas l'origine")
	assert_false(q.is_finite())
	assert_eq(p, World.NO_POSITION)
	assert_eq(q, World.NO_POSITION)


func test_area_at_smallest_wins_and_empty_outside() -> void:
	var world := _make_world()
	var big := AreaTag.new()
	big.area_id = &"grande_zone"
	big.radius = 30.0
	big.position = Vector3(100.0, 0.0, 100.0)
	world.add_child(big)
	var small := AreaTag.new()
	small.area_id = &"petite_zone"
	small.radius = 5.0
	small.position = Vector3(105.0, 0.0, 100.0)
	world.add_child(small)
	assert_eq(world.area_at(Vector3(106.0, 3.0, 100.0)), &"petite_zone")
	assert_eq(world.area_at(Vector3(90.0, 0.0, 100.0)), &"grande_zone")
	assert_eq(world.area_at(Vector3(300.0, 0.0, 300.0)), &"")
	assert_true(big.is_in_group(AreaTag.GROUP))


func test_streaming_moves_with_point_of_interest() -> void:
	var world := _make_world()
	var streamer := world.get_streamer()
	_poi = Vector3(200.0, 0.0, 200.0)      # chunk (3, 3)
	await _settle(streamer)
	var chunks := world.get_node("Chunks")
	assert_not_null(chunks.get_node_or_null("Chunk_3_3"), "chunk sous le joueur")
	assert_not_null(chunks.get_node_or_null("Chunk_0_0"))
	assert_not_null(chunks.get_node_or_null("Chunk_7_7"))
	assert_null(chunks.get_node_or_null("Chunk_8_3"), "au-delà du rayon de chargement")
	assert_true(world.is_loaded_at(Vector3(200.0, 0.0, 200.0)))
	assert_false(world.is_loaded_at(Vector3(700.0, 0.0, 200.0)))
	_poi = Vector3(500.0, 0.0, 200.0)      # +300 m : chunk (7, 3)
	await _settle(streamer)
	assert_not_null(chunks.get_node_or_null("Chunk_11_3"), "nouveau chunk chargé")
	assert_not_null(chunks.get_node_or_null("Chunk_7_3"))
	assert_null(chunks.get_node_or_null("Chunk_0_0"), "ancien chunk libéré")
	assert_null(chunks.get_node_or_null("Chunk_1_3"), "ancien chunk libéré (au-delà de 5)")
	assert_not_null(chunks.get_node_or_null("Chunk_2_3"), "encore dans le rayon de libération")
	assert_true(world.is_loaded_at(Vector3(700.0, 0.0, 200.0)))
	assert_false(world.is_loaded_at(Vector3(10.0, 0.0, 10.0)))


func test_chunk_has_collision_mesh_and_ground() -> void:
	var world := _make_world()
	var streamer := world.get_streamer()
	_poi = Vector3(200.0, 0.0, 200.0)
	await _settle(streamer)
	var chunk := streamer.get_chunk(3, 3)
	assert_not_null(chunk)
	if chunk == null:
		return
	assert_eq(chunk.collision_layer, Layers.WORLD)
	var cshape := chunk.get_node("Collision") as CollisionShape3D
	assert_true(cshape.shape is HeightMapShape3D, "forme de collision HeightMap")
	var hm := cshape.shape as HeightMapShape3D
	assert_eq(hm.map_width, 33)
	assert_eq(hm.map_depth, 33)
	assert_eq(hm.map_data.size(), 33 * 33)
	var mi := chunk.get_node("Mesh") as MeshInstance3D
	var arrays := mi.mesh.surface_get_arrays(0)
	assert_eq((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 33 * 33)
	assert_eq((arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size(), 33 * 33)
	for n: Vector3 in (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		assert_true(n.y > 0.0, "normales vers le haut")
		break
	# Sommet du maillage = hauteur du terrain.
	var v: Vector3 = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[5 * 33 + 7]
	assert_eq(v.y, world.height_at(chunk.position.x + v.x, chunk.position.z + v.z))
	# Triangles dans le sens horaire vu de dessus (face avant de Godot).
	var vs := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var e1 := vs[idx[1]] - vs[idx[0]]
	var e2 := vs[idx[2]] - vs[idx[0]]
	assert_true(e1.cross(e2).y < 0.0, "triangle horaire vu de dessus (face avant)")


func test_physics_ray_hits_terrain() -> void:
	var world := _make_world()
	var streamer := world.get_streamer()
	_poi = Vector3(200.0, 0.0, 200.0)
	await _settle(streamer)
	await wait_physics_frames(2)
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(210.0, 100.0, 210.0), Vector3(210.0, -50.0, 210.0))
	q.collision_mask = Layers.WORLD
	var hit := space.intersect_ray(q)
	assert_false(hit.is_empty(), "le rayon touche le terrain")
	if not hit.is_empty():
		assert_true(absf((hit["position"] as Vector3).y - world.height_at(210.0, 210.0)) < 0.5, "collision à la hauteur du terrain")


func test_site_loaded_in_load_radius_and_freed_beyond() -> void:
	var packed := PackedScene.new()
	var root := Node3D.new()
	root.name = "RacineSite"
	packed.pack(root)
	root.free()
	assert_eq(ResourceSaver.save(packed, TEST_SITE_PATH), OK)
	var world := _make_world(TEST_SITE_PATH)
	var streamer := world.get_streamer()
	var sites := world.get_node("Sites")
	_poi = Vector3(400.0, 0.0, 300.0)       # 100 m du centre : dans load_radius (120)
	streamer.update_now()
	var node := sites.get_node_or_null("ville_essai") as Node3D
	assert_not_null(node, "site chargé, nommé par son id")
	if node != null:
		assert_eq(node.position.y, world.height_at(400.0, 400.0))
		assert_eq(node.position.x, 400.0)
	_poi = Vector3(400.0, 0.0, 400.0 - 120.0 - 40.0)   # 160 m : entre load_radius et +64, reste chargé
	streamer.update_now()
	assert_not_null(sites.get_node_or_null("ville_essai"), "hystérésis : encore chargé")
	_poi = Vector3(400.0, 0.0, 400.0 - 120.0 - 70.0)   # 190 m > 184
	streamer.update_now()
	assert_null(sites.get_node_or_null("ville_essai"), "site libéré")
	DirAccess.remove_absolute(TEST_SITE_PATH)


func test_missing_site_scene_warns_once_and_does_not_block() -> void:
	var world := _make_world("res://inexistante/ville.tscn")
	var streamer := world.get_streamer()
	_poi = Vector3(400.0, 0.0, 380.0)
	begin_expect_errors()   # T20 F3 : erreur de donnée, push_error
	streamer.update_now()
	streamer.update_now()
	end_expect_errors(1)
	assert_eq(world.get_node("Sites").get_child_count(), 0)
	assert_eq(streamer.get("_warned").size(), 1, "un seul avertissement")
	await _settle(streamer)
	assert_true(streamer.loaded_chunk_count() > 0, "le terrain se charge quand même")


## G2-UX : brouillard de profondeur calé sur la distance de vue — net de près, repères lisibles à 200 m,
## bord des chunks chargés masqué ; nuit plus sombre que le jour sans être noire.
func test_fog_keeps_landmarks_and_hides_chunk_edge() -> void:
	var world := _make_world()
	var view := world.get_view_distance()
	assert_true(view >= 250.0, "distance de vue ≥ 250 m (%.0f)" % view)
	assert_true(world.fog_amount_at(60.0) < 0.01, "aucun voile à 60 m (%.3f)" % world.fog_amount_at(60.0))
	assert_true(world.fog_amount_at(200.0) < 0.5, "repère encore lisible à 200 m (%.2f)" % world.fog_amount_at(200.0))
	assert_true(world.fog_amount_at(view) > 0.95, "bord des chunks masqué (%.2f)" % world.fog_amount_at(view))


func test_night_is_darker_but_not_black() -> void:
	var world := _make_world()
	var env := (world.get_node("Environment") as WorldEnvironment).environment
	var sun := world.get_node("Sun") as DirectionalLight3D
	Game.set_time_of_day(0.35)
	await wait_frames(2)
	var day_amb := env.ambient_light_energy * env.ambient_light_color.get_luminance()
	var day_sun := sun.light_energy
	Game.set_time_of_day(0.85)
	await wait_frames(2)
	var night_amb := env.ambient_light_energy * env.ambient_light_color.get_luminance()
	assert_true(night_amb < day_amb * 0.6, "ambiance de nuit plus sombre (%.2f / %.2f)" % [night_amb, day_amb])
	assert_true(night_amb > 0.1, "nuit lisible : ambiance non nulle (%.2f)" % night_amb)
	assert_true(sun.light_energy < day_sun * 0.5, "lune plus faible que le soleil")
	Game.set_time_of_day(0.0)


## Régression G2 : une partie neuve démarre au lever (horloge 0, HUD « Jour ») ; elle commençait dans le noir.
## La lumière suit l'indicateur : plein jour dès que l'horloge dit jour, crépuscule pris sur la nuit.
func test_daylight_matches_day_indicator() -> void:
	var world := _make_world()
	var sun := world.get_node("Sun") as DirectionalLight3D
	var day_part := 1.0 - Db.world().night_fraction
	for tod: float in [0.0, 0.01, day_part - 0.001]:
		Game.set_time_of_day(tod)
		await wait_frames(2)
		assert_false(Game.is_night(), "horloge %.3f : jour" % tod)
		assert_true(absf(sun.light_energy - World.SUN_ENERGY_DAY) < 0.01, "horloge %.3f : soleil de jour (%.2f)" % [tod, sun.light_energy])
	Game.set_time_of_day(day_part + Db.world().night_fraction * 0.5)
	await wait_frames(2)
	assert_true(absf(sun.light_energy - World.SUN_ENERGY_NIGHT) < 0.01, "milieu de nuit : clair de lune (%.2f)" % sun.light_energy)
	Game.set_time_of_day(0.0)


## T20 M10 : un chunk dont le calcul échoue est journalisé (push_error), n'est pas retenté, ne bloque pas
## le streaming et ne fige pas le joueur (is_loaded_at vrai).
func test_failed_chunk_is_reported_and_does_not_freeze() -> void:
	var def := _make_def("")
	var streamer := ChunkStreamer.new()
	var chunks := Node.new()
	var sites := Node.new()
	add_child(chunks)
	add_child(sites)
	add_child(streamer)
	streamer.points_provider = func() -> Array: return [Vector3(100.0, 0.0, 100.0)]
	Vfx.force_display = false   # chemin sans affichage : c'est lui qui valide les hauteurs de build_chunk_heights
	begin_expect_errors()
	streamer.setup(def, _FailingGen.new(def), chunks, sites)
	await _settle(streamer)
	var n := end_expect_errors(1)
	assert_eq(streamer.loaded_chunk_count(), 0, "aucun chunk construit")
	assert_true(streamer.is_loaded_at(Vector3(100.0, 0.0, 100.0)), "le joueur n'attend pas un chunk qui ne viendra pas")
	# Pas de nouvelle tentative : l'échec est mémorisé.
	begin_expect_errors()
	streamer.update_now()
	await _settle(streamer)
	assert_eq(end_expect_errors(0), 0, "chunk en échec non retenté (%d premières erreurs)" % n)
	streamer.queue_free()
	chunks.queue_free()
	sites.queue_free()


## T20 B8, T22 : la couleur de la mer vient du biome local (water_color), fondue entre biomes ; plus du premier biome.
func test_water_color_comes_from_local_biome() -> void:
	var def := _make_def("")
	def.biomes[0].water_color = Color(0.9, 0.1, 0.2, 0.5)
	var other := BiomeDef.new()
	other.id = &"biome_essai_est"
	other.chunk_rect = Rect2i(20, 0, 6, 12)   # séparé du premier par 512 m de mer
	other.water_color = Color(0.1, 0.8, 0.3, 0.7)
	def.biomes.append(other)
	Db.register_test_def(def)
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(world)
	assert_true(world.water_color_at(-100.0, 300.0).is_equal_approx(Color(0.9, 0.1, 0.2, 0.5)), "à l'ouest : la mer du premier biome")
	assert_true(world.water_color_at(1800.0, 300.0).is_equal_approx(Color(0.1, 0.8, 0.3, 0.7)), "à l'est : la mer du second")
	var mid := world.water_color_at(1024.0, 300.0)   # à égale distance des deux
	assert_true(mid.is_equal_approx(Color(0.5, 0.45, 0.25, 0.6)), "entre les deux : fondu (%s)" % mid)
	var water := world.get_node("Water") as MeshInstance3D
	var arrays := (water.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_eq(verts.size(), colors.size(), "une couleur par sommet du plan d'eau")
	var seen_west := false
	var seen_east := false
	var wrong := 0
	for k in range(verts.size()):
		# Couleurs de sommet stockées sur 8 bits par canal : comparaison à 1/255 près.
		if not _near(colors[k], world.water_color_at(verts[k].x, verts[k].z)):
			wrong += 1
		seen_west = seen_west or _near(colors[k], Color(0.9, 0.1, 0.2, 0.5))
		seen_east = seen_east or _near(colors[k], Color(0.1, 0.8, 0.3, 0.7))
	assert_eq(wrong, 0, "chaque sommet du plan d'eau prend la couleur locale")
	assert_true(seen_west and seen_east, "les deux mers sont sur le plan d'eau")
	var mat := (water.mesh as ArrayMesh).surface_get_material(0) as StandardMaterial3D
	assert_true(mat.vertex_color_use_as_albedo and mat.vertex_color_is_srgb, "couleur par sommet, saisie en sRGB")
	assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "eau transparente (alpha de water_color)")
	assert_eq(water.global_position.y, def.sea_level, "au niveau de la mer")


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01 and absf(a.a - b.a) < 0.01


class _FailingGen extends WorldGen:
	func _init(def: WorldDef) -> void:
		super(def)

	func build_chunk_heights(_cx: int, _cz: int, _resolution: int) -> PackedFloat32Array:
		return PackedFloat32Array()


## T23 : l'eau et un fond marin lointain couvrent toute la zone vue (distance du brouillard) au-delà des chunks des
## biomes ; sans fond, une ligne nette apparaissait à la limite des chunks.
func test_sea_has_far_seabed_covering_fog_distance() -> void:
	var def := _make_def("")
	Db.register_test_def(def)
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(world)
	var seabed := world.get_node_or_null("Seabed") as MeshInstance3D
	assert_true(seabed != null, "fond marin lointain présent")
	if seabed != null:
		assert_true(seabed.position.y < def.sea_level - WorldGen.SEA_DEPTH, "sous le fond plat des chunks (pas de z-fighting)")
		var mat := (seabed.mesh as ArrayMesh).surface_get_material(0) as StandardMaterial3D
		assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED, "fond opaque")
	var view := world.get_view_distance()
	var land := Rect2()
	var first := true
	for biome: BiomeDef in def.biomes:
		var r := Rect2(Vector2(biome.chunk_rect.position) * def.chunk_size, Vector2(biome.chunk_rect.size) * def.chunk_size)
		land = r if first else land.merge(r)
		first = false
	assert_true(world.sea_bounds().encloses(land.grow(view * 2.0)), "eau et fond couvrent l'emprise + distance de vue (et bien au-delà)")
	world.queue_free()
