# Rôle : tests de la variété de dispersion (ScatterRule : échelle, bande d'altitude, regroupement par bruit, écart minimal,
# distance de visibilité) : déterminisme, bornes, compatibilité avec la dispersion d'origine, validation par Db.
# Exécution : lanceur de tests headless.
extends TestCase


# TerrainChunk ne calcule maillage, couleurs et décors qu'avec un affichage : simulé ici (remis à false ensuite).
func before_each() -> void:
	Vfx.force_display = true


func after_each() -> void:
	Vfx.force_display = false

const ROCK := "res://visuals/props/rock.tscn"


## Monde d'essai : un biome de 4 × 4 chunks entouré de mer (côtes sur les bords), sans site ni route.
func _world(rule: ScatterRule) -> WorldDef:
	var def := WorldDef.new()
	def.seed = 4242
	var biome := BiomeDef.new()
	biome.id = &"t_biome"
	biome.chunk_rect = Rect2i(0, 0, 4, 4)
	biome.scatter = [rule] as Array[ScatterRule]
	def.biomes = [biome] as Array[BiomeDef]
	return def


func _rule(per_chunk: int) -> ScatterRule:
	var r := ScatterRule.new()
	r.scene_path = ROCK
	r.per_chunk = per_chunk
	r.salt = 3
	return r


func _scatter(def: WorldDef, cx: int, cz: int) -> Array:
	return TerrainChunk.compute(WorldGen.new(def), cx, cz)["scatter"]


## Copie de l'algorithme d'avant la variété (trois tirages par essai, au moins 0,5 m au-dessus de la mer).
func _original_scatter(gen: WorldGen, cx: int, cz: int) -> Array:
	var def := gen.world_def
	var cs := def.chunk_size
	var out: Array = []
	for bi in range(def.biomes.size()):
		var biome: BiomeDef = def.biomes[bi]
		for ri in range(biome.scatter.size()):
			var rule: ScatterRule = biome.scatter[ri]
			var rng := RandomNumberGenerator.new()
			rng.seed = def.seed * 73856093 ^ cx * 19349663 ^ cz * 83492791 ^ (rule.salt + 1) * 2654435761 ^ (bi * 31 + ri + 1) * 40503
			for n in range(rule.per_chunk):
				var x := (cx + rng.randf()) * cs
				var z := (cz + rng.randf()) * cs
				var yaw := rng.randf() * TAU
				if gen.biome_at(x, z) != biome or gen.road_edge_distance(x, z) < rule.min_road_distance \
						or gen.site_edge_distance(x, z) < rule.min_site_distance:
					continue
				var h := gen.height_at(x, z)
				if h < def.sea_level + 0.5:
					continue
				out.append({"name": "Scatter_%d_%d_%d" % [bi, ri, n], "pos": Vector3(x - cx * cs, h, z - cz * cs), "yaw": yaw})
	return out


func test_defaults_keep_original_scatter() -> void:
	var def := _world(_rule(20))
	var gen := WorldGen.new(def)
	var total := 0
	for cx in range(-1, 5):
		for cz in range(-1, 5):
			var got: Array = TerrainChunk.compute(gen, cx, cz)["scatter"]
			var want := _original_scatter(gen, cx, cz)
			assert_eq(got.size(), want.size(), "même nombre de décors (%d, %d)" % [cx, cz])
			for k in range(mini(got.size(), want.size())):
				var g: Dictionary = got[k]
				var w: Dictionary = want[k]
				assert_eq(g["name"], w["name"])
				assert_eq(g["pos"], w["pos"])
				assert_eq(g["yaw"], w["yaw"])
				assert_eq(g["scale"], Vector3.ONE, "échelle 1 par défaut")
				assert_eq(g["vis_end"], 0.0, "toujours visible par défaut")
			total += got.size()
	assert_true(total > 50, "des décors semés (%d)" % total)


func _full_rule() -> ScatterRule:
	var r := _rule(40)
	r.scale_min = 0.5
	r.scale_max = 1.5
	r.height_jitter = 0.2
	r.cluster_frequency = 0.02
	r.cluster_threshold = 0.5
	r.min_spacing = 3.0
	r.visibility_range_end = 80.0
	return r


func test_variety_is_deterministic() -> void:
	var def := _world(_full_rule())
	var count := 0
	for cx in range(4):
		for cz in range(4):
			var a := _scatter(def, cx, cz)
			var b := _scatter(def, cx, cz)
			assert_eq(a.size(), b.size(), "même nombre (%d, %d)" % [cx, cz])
			for k in range(mini(a.size(), b.size())):
				for key: String in ["name", "pos", "yaw", "scale", "vis_end"]:
					assert_eq((a[k] as Dictionary)[key], (b[k] as Dictionary)[key], "%s identique" % key)
			count += a.size()
	assert_true(count > 20, "des décors malgré les clairières (%d)" % count)


func test_scale_within_bounds_and_varied() -> void:
	var def := _world(_full_rule())
	var seen: Dictionary = {}
	for cx in range(4):
		for cz in range(4):
			for e: Dictionary in _scatter(def, cx, cz):
				var s: Vector3 = e["scale"]
				assert_true(s.x >= 0.5 - 1e-5 and s.x <= 1.5 + 1e-5, "échelle %.3f dans [0.5, 1.5]" % s.x)
				assert_eq(s.x, s.z, "échelle horizontale uniforme")
				var stretch := s.y / s.x
				assert_true(stretch >= 0.8 - 1e-5 and stretch <= 1.2 + 1e-5, "étirement %.3f dans [0.8, 1.2]" % stretch)
				seen[snappedf(s.x, 0.05)] = true
	assert_true(seen.size() >= 5, "échelles variées (%d valeurs distinctes)" % seen.size())


func test_height_band_respected() -> void:
	var r := _rule(200)
	r.min_height = 0.3
	r.max_height = 1.8
	var def := _world(r)
	var gen := WorldGen.new(def)
	var n := 0
	for cx in range(4):
		for cz in range(4):
			for e: Dictionary in TerrainChunk.compute(gen, cx, cz)["scatter"]:
				var above: float = (e["pos"] as Vector3).y - def.sea_level
				assert_true(above >= 0.3 - 1e-4 and above <= 1.8 + 1e-4, "%.2f m au-dessus de la mer, hors [0.3, 1.8]" % above)
				n += 1
	assert_true(n > 0, "des décors sur la bande côtière (%d)" % n)


func test_cluster_noise_deterministic_and_makes_groves() -> void:
	var r := _full_rule()
	var def := _world(r)
	var a := TerrainChunk.cluster_noise(def, r)
	var b := TerrainChunk.cluster_noise(def, r)
	assert_not_null(a, "bruit créé quand cluster_frequency > 0")
	var empty := 0
	var full := 0
	for i in range(64):
		for j in range(64):
			var x := i * 4.0
			var z := j * 4.0
			var da := TerrainChunk.cluster_density(a, r, x, z)
			assert_eq(da, TerrainChunk.cluster_density(b, r, x, z))
			if da <= 0.0:
				empty += 1
			elif da >= 1.0:
				full += 1
	assert_true(empty > 200 and full > 200, "clairières (%d) et bosquets (%d)" % [empty, full])
	# Tous les décors semés tombent hors des clairières.
	var cs := def.chunk_size
	for cx in range(4):
		for cz in range(4):
			for e: Dictionary in _scatter(def, cx, cz):
				var p: Vector3 = e["pos"]
				assert_true(TerrainChunk.cluster_density(a, r, p.x + cx * cs, p.z + cz * cs) > 0.0, "décor hors clairière")
	# Une autre carte de bosquets avec un autre cluster_salt ; aucune sans regroupement.
	var other := _full_rule()
	other.cluster_salt = 9
	var c := TerrainChunk.cluster_noise(def, other)
	var differ := 0
	for i in range(20):
		if not is_equal_approx(a.get_noise_2d(i * 13.0, 7.0), c.get_noise_2d(i * 13.0, 7.0)):
			differ += 1
	assert_true(differ > 10, "cluster_salt change la carte des bosquets")
	assert_null(TerrainChunk.cluster_noise(def, _rule(5)), "pas de bruit sans regroupement")


func test_min_spacing_within_chunk() -> void:
	var r := _rule(80)
	r.min_spacing = 7.0
	var def := _world(r)
	for cx in range(4):
		for cz in range(4):
			var list := _scatter(def, cx, cz)
			assert_true(list.size() < 80, "des essais rejetés pour l'écart")
			for i in range(list.size()):
				for j in range(i + 1, list.size()):
					var p: Vector3 = (list[i] as Dictionary)["pos"]
					var q: Vector3 = (list[j] as Dictionary)["pos"]
					assert_true(Vector2(p.x, p.z).distance_to(Vector2(q.x, q.z)) >= 7.0 - 1e-4, "écart minimal respecté")


func test_build_applies_scale_and_visibility_range() -> void:
	var def := _world(_full_rule())
	var data := TerrainChunk.compute(WorldGen.new(def), 1, 1)
	var entries: Array = data["scatter"]
	assert_true(entries.size() > 0, "des décors dans le chunk d'essai")
	var chunk := TerrainChunk.build(data, def.chunk_size, {})
	for e: Dictionary in entries:
		var inst := chunk.get_node_or_null(NodePath(String(e["name"]))) as Node3D
		assert_not_null(inst, "décor %s construit" % e["name"])
		if inst == null:
			continue
		assert_true(inst.scale.is_equal_approx(e["scale"]), "échelle appliquée")
		assert_true(inst.basis.orthonormalized().is_equal_approx(Basis(Vector3.UP, e["yaw"])), "cap conservé avec l'échelle")
		var geos := inst.find_children("*", "GeometryInstance3D", true, false)
		assert_true(geos.size() > 0, "géométrie du décor")
		for g: Node in geos:
			assert_eq((g as GeometryInstance3D).visibility_range_end, 80.0, "distance de visibilité")
	chunk.free()
	# Sans distance de visibilité : géométrie intacte.
	var plain := _world(_rule(20))
	var pdata := TerrainChunk.compute(WorldGen.new(plain), 1, 1)
	var pchunk := TerrainChunk.build(pdata, plain.chunk_size, {})
	for g: Node in pchunk.find_children("Scatter_*", "", false, false):
		for gi: Node in g.find_children("*", "GeometryInstance3D", true, false):
			assert_eq((gi as GeometryInstance3D).visibility_range_end, 0.0)
	pchunk.free()


# --- Validation par Db --------------------------------------------------------------------------

func _db_world(rules: Array[ScatterRule]) -> WorldDef:
	var w := WorldDef.new()
	var a := CardAmount.new()
	a.card_id = &"fx_coin"
	w.starting_cards = [a] as Array[CardAmount]
	w.currency_card = &"fx_coin"
	w.spawn_site = &"fx_town"
	var site := SiteDef.new()
	site.id = &"fx_town"
	var biome := BiomeDef.new()
	biome.id = &"fx_biome"
	biome.sites = [site] as Array[SiteDef]
	biome.scatter = rules
	w.biomes = [biome] as Array[BiomeDef]
	return w


func _validate_world(w: WorldDef) -> Array[String]:
	var db: Node = (load("res://core/autoload/db.gd") as GDScript).new()
	db.call("_reload_from", "res://tests/db/fixtures/valid")
	db.call("register_test_def", w)
	var out: Array[String] = []
	out.assign(db.call("validate"))
	db.free()
	return out


func test_db_accepts_sensible_variety() -> void:
	var r := _full_rule()
	r.min_height = 0.3
	r.max_height = 2.0
	assert_eq(_validate_world(_db_world([r, _rule(3)] as Array[ScatterRule])), [] as Array[String])


func test_db_reports_absurd_variety() -> void:
	var cases: Dictionary = {
		"per_chunk": func(r: ScatterRule) -> void: r.per_chunk = -1,
		"échelle": func(r: ScatterRule) -> void: r.scale_min = 0.0,
		"scale_max": func(r: ScatterRule) -> void: r.scale_max = 0.5,      # < scale_min (1)
		"height_jitter": func(r: ScatterRule) -> void: r.height_jitter = 0.8,
		"min_height": func(r: ScatterRule) -> void: r.min_height = -1.0,
		"max_height": func(r: ScatterRule) -> void: r.max_height = 0.2,    # ≤ min_height (0,5)
		"cluster_frequency": func(r: ScatterRule) -> void: r.cluster_frequency = -0.1,
		"cluster_threshold": func(r: ScatterRule) -> void: r.cluster_threshold = 1.0,
		"min_spacing": func(r: ScatterRule) -> void: r.min_spacing = -2.0,
		"visibility_range_end": func(r: ScatterRule) -> void: r.visibility_range_end = -5.0,
	}
	for label: String in cases:
		var r := _rule(3)
		(cases[label] as Callable).call(r)
		var msgs := _validate_world(_db_world([r] as Array[ScatterRule]))
		assert_eq(msgs.size(), 1, "%s : une faute signalée %s" % [label, msgs])
		if msgs.size() == 1:
			assert_true(msgs[0].contains("dispersion rock.tscn") and msgs[0].contains("fx_biome"), "message situé : %s" % msgs[0])
	var island := _validate_world(load("res://data/world/island.tres") as WorldDef)
	assert_eq(island.filter(func(m: String) -> bool: return m.contains("dispersion")), [], "island.tres : règles de dispersion valides")
