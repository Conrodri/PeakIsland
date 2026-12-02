# Rôle : tests de la fluidité du streaming (ChunkStreamer) — budget de construction des chunks par image, sites lus en
# arrière-plan puis rattachés par lots, chemin synchrone (apparition, téléportation, zone bâtie), libération par
# morceaux, erreurs de lecture, plages de visibilité des sites suivant la distance de vue ; et WorldDef.all_sites — ARCHI §15.
# Exécution : lanceur de tests headless (pair hors-ligne = serveur). Scènes de sites écrites dans user:// puis effacées.
extends TestCase

const WORLD_SCENE := "res://systems/world/world.tscn"
const SITE_CHILDREN := 30
const TEST_CFG := "user://test_streamer_budget.cfg"

var _poi: Vector3 = Vector3(400.0, 0.0, 400.0)
var _paths: Array[String] = []


func before_each() -> void:
	Settings.settings_path = TEST_CFG
	Settings.reset_section(&"video")


func after_each() -> void:
	Settings.reset_section(&"video")
	Settings.settings_path = "user://settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	for p in _paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_paths.clear()


# Scène de site : racine Node3D, SITE_CHILDREN enfants (maillage dessous), plus un maillage à plage d'auteur (40 m).
func _site_scene(tag: String) -> String:
	var path := "user://t_streamer_site_%s_%d.tscn" % [tag, Time.get_ticks_usec()]
	var root := Node3D.new()
	root.name = "RacineSite"
	for i in range(SITE_CHILDREN):
		var child := Node3D.new()
		child.name = "Maison%02d" % i
		root.add_child(child)
		child.owner = root
		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		mi.mesh = BoxMesh.new()
		child.add_child(mi)
		mi.owner = root
	var authored := MeshInstance3D.new()
	authored.name = "Lanterne"
	authored.mesh = BoxMesh.new()
	authored.visibility_range_end = 40.0
	root.add_child(authored)
	authored.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	assert_eq(ResourceSaver.save(packed, path), OK)
	_paths.append(path)
	return path


func _make_def(site_scene: String) -> WorldDef:
	var site := SiteDef.new()
	site.id = &"ville_essai"
	site.display_name = "Ville d'essai"
	site.scene_path = site_scene
	site.position = Vector2(400.0, 400.0)
	site.flatten_radius = 30.0
	site.load_radius = 120.0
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


func _make_world(site_scene: String) -> World:
	Db.register_test_def(_make_def(site_scene))
	var world := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(world)
	world.get_streamer().points_provider = func() -> Array: return [_poi]
	return world


func _at(d: float) -> Vector3:
	return Vector3(400.0, 0.0, 400.0 - d)   # à d m au sud du centre du site


# --- Budget de construction des chunks ---------------------------------------------------------------

func test_max_inflight_follows_processor_count() -> void:
	var streamer := ChunkStreamer.new()
	assert_eq(streamer.max_inflight, clampi(OS.get_processor_count() - 2, 2, 8))
	streamer.free()


## Budget nul : exactement un chunk par image (jamais zéro : le streaming ne bloque pas) ; grand budget : tout ce qui
## est prêt dans la même image.
func test_build_budget_one_chunk_minimum_and_more_within_budget() -> void:
	_poi = Vector3(200.0, 0.0, 200.0)
	var world := _make_world("")
	var streamer := world.get_streamer()
	streamer.set_process(false)
	streamer.update_now()
	var done := await wait_until(func() -> bool:
		return (streamer.get("_results") as Dictionary).size() == (streamer.get("_inflight") as Dictionary).size(), 10.0)
	assert_true(done, "calculs terminés")
	var ready := (streamer.get("_results") as Dictionary).size()
	assert_true(ready >= 2, "plusieurs chunks prêts (%d)" % ready)
	streamer.build_budget_ms = 0.0
	var before := streamer.loaded_chunk_count()
	streamer.call("_process", 0.0)
	assert_eq(streamer.loaded_chunk_count(), before + 1, "budget épuisé : un chunk quand même")
	streamer.build_budget_ms = 100000.0
	streamer.call("_process", 0.0)
	assert_true(streamer.loaded_chunk_count() >= before + ready, "budget large : tous les chunks prêts")
	streamer.set_process(true)


# --- Sites en arrière-plan --------------------------------------------------------------------------

## En approche : lecture en arrière-plan dès load_radius + marge, instance prête hors de l'arbre ; en entrant dans
## load_radius, le site entre et ses enfants sont rattachés par lots, owner rétabli à la fin.
func test_site_prefetched_then_attached_in_batches() -> void:
	var world := _make_world(_site_scene("lots"))
	var streamer := world.get_streamer()
	var sites := world.get_node("Sites")
	_poi = _at(200.0)   # au-delà de load_radius (120), dans la marge de préchargement (+100)
	streamer.update_now()
	assert_true(streamer.is_site_requested(&"ville_essai") or streamer.is_site_prefetched(&"ville_essai"), "lecture lancée")
	assert_null(sites.get_node_or_null("ville_essai"), "pas encore dans l'arbre")
	assert_true(await wait_until(func() -> bool: return streamer.is_site_prefetched(&"ville_essai")), "scène lue et instanciée")
	assert_null(sites.get_node_or_null("ville_essai"), "préchargé hors de l'arbre")
	streamer.set_process(false)
	streamer.build_budget_ms = 0.0
	_poi = _at(110.0)   # dans load_radius, hors de la zone bâtie (2 × flatten = 60 m)
	streamer.update_now()
	var node := sites.get_node_or_null("ville_essai") as Node3D
	assert_not_null(node, "site entré dans l'arbre")
	if node == null:
		return
	assert_false(streamer.is_site_complete(&"ville_essai"), "enfants rattachés par lots")
	assert_eq(node.get_child_count(), 0, "aucun enfant dans l'image d'entrée")
	streamer.call("_process", 0.0)
	assert_eq(node.get_child_count(), 1, "budget épuisé : un enfant par image")
	streamer.build_budget_ms = 100000.0
	streamer.call("_process", 0.0)
	assert_true(streamer.is_site_complete(&"ville_essai"), "rattachement terminé")
	assert_eq(node.get_child_count(), SITE_CHILDREN + 1, "tous les enfants")
	assert_true(node.get_node("Maison03/Mesh").owner == node, "owner rétabli après rattachement")
	assert_eq(node.position.y, world.height_at(400.0, 400.0), "posé au sol du centre")
	streamer.set_process(true)


## Apparition / téléportation : site non préchargé, entier dans la même image (chemin synchrone).
func test_site_loaded_synchronously_when_not_prefetched() -> void:
	var world := _make_world(_site_scene("sync"))
	var streamer := world.get_streamer()
	_poi = _at(100.0)
	streamer.update_now()
	var node := world.get_node("Sites").get_node_or_null("ville_essai") as Node3D
	assert_not_null(node, "chargé tout de suite")
	assert_true(streamer.is_site_complete(&"ville_essai"), "entier tout de suite")
	if node != null:
		assert_eq(node.get_child_count(), SITE_CHILDREN + 1)


## Lecture en arrière-plan pas finie quand le joueur entre : on l'attend (load_threaded_get), site entier.
func test_site_request_in_flight_is_awaited_on_entry() -> void:
	var world := _make_world(_site_scene("attente"))
	var streamer := world.get_streamer()
	_poi = _at(200.0)
	streamer.update_now()
	_poi = _at(100.0)
	streamer.update_now()   # même image : lecture peut-être en cours, jamais de site à moitié lu
	assert_true(streamer.is_site_complete(&"ville_essai"), "site présent et entier dans la même image")
	assert_false(streamer.is_site_requested(&"ville_essai"), "plus de lecture en suspens")


## Préchargé mais le joueur arrive dans la zone bâtie (téléportation) : tout de suite, en entier ; et un rattachement
## par lots en cours est terminé d'un coup si le joueur y entre.
func test_site_attached_at_once_inside_built_area() -> void:
	var world := _make_world(_site_scene("zone"))
	var streamer := world.get_streamer()
	_poi = _at(200.0)
	streamer.update_now()
	assert_true(await wait_until(func() -> bool: return streamer.is_site_prefetched(&"ville_essai")), "préchargé")
	streamer.set_process(false)
	streamer.build_budget_ms = 0.0
	_poi = _at(110.0)
	streamer.update_now()
	assert_false(streamer.is_site_complete(&"ville_essai"), "lots en cours")
	_poi = _at(10.0)
	streamer.update_now()
	assert_true(streamer.is_site_complete(&"ville_essai"), "joueur dans la zone bâtie : rattachement terminé")
	assert_eq(streamer.get_site_node(&"ville_essai").get_child_count(), SITE_CHILDREN + 1)
	streamer.set_process(true)


## S'éloigner : site libéré (lots en suspens compris) puis préchargement abandonné ; rien en suspens.
func test_site_unloaded_while_staging_and_prefetch_dropped() -> void:
	var world := _make_world(_site_scene("libere"))
	var streamer := world.get_streamer()
	_poi = _at(200.0)
	streamer.update_now()
	assert_true(await wait_until(func() -> bool: return streamer.is_site_prefetched(&"ville_essai")), "préchargé")
	streamer.set_process(false)
	streamer.build_budget_ms = 0.0
	_poi = _at(110.0)
	streamer.update_now()
	_poi = _at(200.0)   # > load_radius + site_unload_margin (184)
	streamer.update_now()
	assert_null(streamer.get_site_node(&"ville_essai"), "site libéré")
	assert_false(streamer.is_site_complete(&"ville_essai"))
	_poi = _at(400.0)   # > 120 + 100 + 64 : préchargement abandonné
	streamer.update_now()
	assert_false(streamer.is_site_prefetched(&"ville_essai"), "plus d'instance préchargée")
	streamer.set_process(true)
	assert_false(streamer.is_site_requested(&"ville_essai"), "aucune lecture en suspens")
	assert_true((streamer.get("_staging") as Dictionary).is_empty(), "aucun rattachement en suspens")


## Site libéré : hors de _sites et son nom libéré dans la même image (un retour immédiat le recrée sous le même nom),
## nœud démonté par morceaux dans les images suivantes, un au moins par image.
func test_unloaded_site_dismantled_in_pieces_and_name_freed_at_once() -> void:
	var world := _make_world(_site_scene("demonte"))
	var streamer := world.get_streamer()
	var sites := world.get_node("Sites")
	_poi = _at(100.0)
	streamer.update_now()
	var node := streamer.get_site_node(&"ville_essai")
	assert_not_null(node, "site chargé")
	if node == null:
		return
	streamer.set_process(false)
	streamer.build_budget_ms = 0.0
	_poi = _at(400.0)
	streamer.update_now()
	assert_null(sites.get_node_or_null("ville_essai"), "nom libéré tout de suite")
	assert_true(is_instance_valid(node), "nœud pas encore libéré")
	assert_false(streamer.is_settled(), "démontage en suspens")
	streamer.call("_process", 0.0)
	assert_true(is_instance_valid(node), "budget épuisé : un morceau, pas tout")
	_poi = _at(100.0)
	streamer.update_now()
	var again := streamer.get_site_node(&"ville_essai")
	assert_true(again != null and again != node, "retour : nouvelle instance")
	assert_eq(String(again.name), "ville_essai", "sous son nom (identifiant)")
	streamer.build_budget_ms = 100000.0
	streamer.call("_process", 0.0)
	assert_false(is_instance_valid(node), "budget large : démontage terminé")
	assert_true(is_instance_valid(again) and again.is_inside_tree(), "le site revenu n'est pas touché")
	streamer.set_process(true)


## Chunk libéré : retiré de la grille tout de suite, démonté par morceaux (au moins un par image).
func test_unloaded_chunk_dismantled_in_pieces() -> void:
	_poi = Vector3(200.0, 0.0, 200.0)
	var world := _make_world("")
	var streamer := world.get_streamer()
	streamer.update_now()
	assert_true(await wait_until(func() -> bool: return streamer.is_settled(), 20.0), "chunks chargés")
	var key: Vector2i = streamer.call("_chunk_of", _poi.x, _poi.z)
	var chunk := streamer.get_chunk(key.x, key.y)
	assert_not_null(chunk, "chunk du point d'intérêt chargé")
	if chunk == null:
		return
	streamer.set_process(false)
	streamer.build_budget_ms = 0.0
	_poi = Vector3(2000.0, 0.0, 2000.0)
	streamer.update_now()
	assert_null(streamer.get_chunk(key.x, key.y), "hors de la grille tout de suite")
	assert_eq(streamer.loaded_chunk_count(), 0, "tous libérés")
	assert_true(is_instance_valid(chunk), "démontage pas encore fait")
	streamer.call("_process", 0.0)
	assert_false(streamer.is_settled(), "un morceau par image avec un budget nul")
	streamer.build_budget_ms = 100000.0
	streamer.call("_process", 0.0)
	assert_false(is_instance_valid(chunk), "budget large : chunk libéré")
	assert_eq(world.get_node("Chunks").get_child_count(), 0, "plus aucun chunk dans l'arbre")
	streamer.set_process(true)


## Scène illisible (fichier présent, contenu invalide) : erreur signalée une fois par le chemin en arrière-plan, jamais
## retentée ; le site reste absent, le terrain se charge.
func test_unreadable_site_scene_reported_once() -> void:
	var path := "user://t_streamer_site_casse_%d.tscn" % Time.get_ticks_usec()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("ceci n'est pas une scène")
	f.close()
	_paths.append(path)
	var world := _make_world(path)
	var streamer := world.get_streamer()
	_poi = _at(200.0)
	begin_expect_errors()
	streamer.update_now()
	await wait_until(func() -> bool: return not streamer.is_site_requested(&"ville_essai"))
	_poi = _at(100.0)
	streamer.update_now()
	streamer.update_now()
	var n := end_expect_errors(1)
	assert_true(n >= 1, "erreur de lecture signalée")
	assert_null(streamer.get_site_node(&"ville_essai"), "site absent")
	assert_true((streamer.get("_warned") as Dictionary).has(&"ville_essai"), "site marqué en erreur, jamais retenté")


# --- Visibilité des sites ----------------------------------------------------------------------------

## La géométrie d'un site s'efface au-delà du brouillard plein (marge comprise), jamais en deçà de 250 m ; la plage
## d'auteur est gardée ; la distance de vue la change à chaud.
func test_site_visibility_range_follows_view_distance() -> void:
	var world := _make_world(_site_scene("vis"))
	var streamer := world.get_streamer()
	_poi = _at(100.0)
	streamer.update_now()
	var node := streamer.get_site_node(&"ville_essai")
	assert_not_null(node)
	if node == null:
		return
	var mi := node.get_node("Maison00/Mesh") as MeshInstance3D
	var end := world.visibility_cap()
	assert_eq(streamer.visibility_cap, end, "plage réglée par World")
	assert_eq(mi.visibility_range_end, end, "plage posée sur la géométrie du site")
	assert_true(end * (1.0 - ChunkStreamer.VISIBILITY_MARGIN) >= world.get_view_distance() * World.FOG_END_FRACTION - 0.01,
			"jamais effacé avant le brouillard plein")
	assert_true(end * (1.0 - ChunkStreamer.VISIBILITY_MARGIN) >= 200.0, "repère lisible à 200 m")
	assert_eq((node.get_node("Lanterne") as MeshInstance3D).visibility_range_end, 40.0, "plage d'auteur gardée")
	Settings.set_value(&"view_distance", 6)
	assert_true(world.visibility_cap() > end, "plus loin à 6 chunks")
	assert_eq(mi.visibility_range_end, world.visibility_cap(), "appliqué à chaud au site chargé")
	Settings.set_value(&"view_distance", 3)
	assert_eq(world.visibility_cap(), World.VISIBILITY_CAP_MIN, "plancher des repères à 3 chunks")


## Décors d'un chunk (arbres à 380 m dans island.tres) : plafonnés comme les sites (la plus courte des deux plages),
## jamais le sol du chunk ; réappliqué à chaud.
func test_chunk_decor_capped_but_not_ground() -> void:
	var streamer := ChunkStreamer.new()
	add_child(streamer)
	var chunk := TerrainChunk.new()
	var ground := MeshInstance3D.new()
	ground.name = "Mesh"
	chunk.add_child(ground)
	var tree := MeshInstance3D.new()
	tree.name = "Arbre"
	tree.visibility_range_end = 380.0
	chunk.add_child(tree)
	var bush := MeshInstance3D.new()
	bush.name = "Buisson"
	bush.visibility_range_end = 90.0
	chunk.add_child(bush)
	streamer.visibility_cap = 300.0
	streamer.call("_cap_chunk", chunk)
	assert_eq(tree.visibility_range_end, 300.0, "arbre plafonné au brouillard")
	assert_eq(tree.visibility_range_end_margin, 30.0, "marge d'hystérésis")
	assert_eq(bush.visibility_range_end, 90.0, "plage de règle plus courte gardée")
	assert_eq(ground.visibility_range_end, 0.0, "sol jamais effacé")
	(streamer.get("_chunks") as Dictionary)[Vector2i.ZERO] = chunk
	streamer.visibility_cap = 500.0
	assert_eq(tree.visibility_range_end, 380.0, "plafond relevé : plage de la règle retrouvée")
	(streamer.get("_chunks") as Dictionary).clear()
	chunk.free()
	streamer.queue_free()


# --- WorldDef.all_sites ---------------------------------------------------------------------------------

func test_all_sites_skips_nulls_and_keeps_order() -> void:
	var a := SiteDef.new()
	a.id = &"a"
	var b := SiteDef.new()
	b.id = &"b"
	var c := SiteDef.new()
	c.id = &"c"
	var b1 := BiomeDef.new()
	b1.sites = [a, null, b]
	var b2 := BiomeDef.new()
	b2.sites = [c]
	var def := WorldDef.new()
	def.biomes = [b1, null, b2]
	var ids: Array[StringName] = []
	for s in def.all_sites():
		ids.append(s.id)
	assert_eq(ids, [&"a", &"b", &"c"] as Array[StringName], "tous les sites, dans l'ordre, sans null")
	assert_true(def.find_site(&"c") == c, "find_site s'appuie sur all_sites")
	assert_null(def.find_site(&"z"))
	assert_eq(WorldDef.new().all_sites().size(), 0, "monde vide")
