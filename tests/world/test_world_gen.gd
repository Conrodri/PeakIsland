# Rôle : tests de WorldGen (déterminisme, aplanissement des sites, mer, routes, bords de chunk), de island.tres
# et de la dispersion déterministe des décors (TerrainChunk.compute).
# Exécution : lanceur de tests headless.
extends TestCase

const ISLAND := "res://data/world/island.tres"


func _island() -> WorldDef:
	return load(ISLAND) as WorldDef


func test_island_resource_loads() -> void:
	var def := _island()
	assert_not_null(def, "island.tres chargeable")
	if def == null:
		return
	assert_eq(def.biomes.size(), 1)
	var biome := def.biomes[0]
	assert_eq(biome.id, &"prairie")
	assert_eq(biome.chunk_rect, Rect2i(0, 0, 16, 16))
	assert_eq(biome.sites.filter(func(s: SiteDef) -> bool: return s.is_town).size(), 3, "trois villes (T14 ajoute les autres lieux)")
	assert_eq(biome.roads.size(), 3)
	assert_true(biome.scatter.size() >= 2, "une règle d'arbres et une de rochers")
	assert_eq(def.spawn_site, &"blemont")


func test_same_def_same_heights() -> void:
	var def := _island()
	var a := WorldGen.new(def)
	var b := WorldGen.new(def)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(100):
		var x := rng.randf_range(-100.0, 1100.0)
		var z := rng.randf_range(-100.0, 1100.0)
		assert_eq(a.height_at(x, z), b.height_at(x, z), "point %d" % i)


func test_different_seed_changes_heights() -> void:
	var def := _island()
	var other := def.duplicate() as WorldDef
	other.seed = def.seed + 1
	var a := WorldGen.new(def)
	var b := WorldGen.new(other)
	var differ := 0
	for i in range(20):
		var x := 100.0 + i * 37.0
		if not is_equal_approx(a.height_at(x, 400.0), b.height_at(x, 400.0)):
			differ += 1
	assert_true(differ > 10, "une autre graine donne un autre relief")


func test_sites_are_flat() -> void:
	var def := _island()
	var gen := WorldGen.new(def)
	for site in def.biomes[0].sites:
		var centre := gen.height_at(site.position.x, site.position.y)
		var worst := 0.0
		for k in range(64):
			var ang := k * TAU / 64.0
			for frac: float in [0.25, 0.5, 0.75, 1.0]:
				var r: float = site.flatten_radius * frac
				var h := gen.height_at(site.position.x + cos(ang) * r, site.position.y + sin(ang) * r)
				worst = maxf(worst, absf(h - centre))
		assert_true(worst < 0.2, "site %s : écart max %.3f m" % [site.id, worst])
		assert_true(centre > def.sea_level, "site %s au-dessus de la mer (%.2f)" % [site.id, centre])


func test_town_distances() -> void:
	var def := _island()
	var sites: Array[SiteDef] = []
	sites.assign(def.biomes[0].sites.filter(func(s: SiteDef) -> bool: return s.is_town))
	for i in range(sites.size()):
		for j in range(i + 1, sites.size()):
			var d := sites[i].position.distance_to(sites[j].position)
			assert_true(d >= 570.0 and d <= 630.0, "%s – %s : %.1f m" % [sites[i].id, sites[j].id, d])


func test_biome_and_sea() -> void:
	var def := _island()
	var gen := WorldGen.new(def)
	assert_not_null(gen.biome_at(500.0, 500.0))
	assert_eq(gen.biome_at(500.0, 500.0).id, &"prairie")
	assert_null(gen.biome_at(-10.0, 500.0), "hors emprise = mer")
	assert_null(gen.biome_at(500.0, 1100.0))
	assert_true(gen.height_at(-200.0, 500.0) < def.sea_level, "sous la mer hors de tout biome")
	assert_true(gen.height_at(1300.0, 1300.0) < def.sea_level)


func test_road_distance() -> void:
	var def := _island()
	var gen := WorldGen.new(def)
	assert_true(gen.road_distance(212.0, 700.0) < 0.01, "sur le centre de Blémont")
	assert_true(gen.road_distance(400.0, 730.0) < 0.01, "sur un point de route")
	assert_true(gen.road_distance(100.0, 100.0) > 50.0, "loin des routes")
	assert_true(gen.road_edge_distance(400.0, 730.0) < 0.0, "sur la chaussée : négatif")


func test_chunk_heights_shape_and_shared_edges() -> void:
	var gen := WorldGen.new(_island())
	var a := gen.build_chunk_heights(3, 4, 33)
	var b := gen.build_chunk_heights(4, 4, 33)
	var c := gen.build_chunk_heights(3, 5, 33)
	assert_eq(a.size(), 33 * 33)
	for j in range(33):
		assert_eq(a[j * 33 + 32], b[j * 33 + 0], "bord est/ouest, ligne %d" % j)
	for i in range(33):
		assert_eq(a[32 * 33 + i], c[i], "bord sud/nord, colonne %d" % i)
	assert_eq(a[5 * 33 + 7], gen.height_at(3 * 64.0 + 7 * 2.0, 4 * 64.0 + 5 * 2.0))


func test_scatter_deterministic_and_respects_distances() -> void:
	var def := _island()
	var gen := WorldGen.new(def)
	var first := TerrainChunk.compute(gen, 5, 8)
	var second := TerrainChunk.compute(WorldGen.new(def), 5, 8)
	var s1: Array = first["scatter"]
	var s2: Array = second["scatter"]
	assert_true(s1.size() > 0, "des décors dans un chunk ordinaire")
	assert_eq(s1.size(), s2.size())
	for k in range(mini(s1.size(), s2.size())):
		assert_eq((s1[k] as Dictionary)["pos"], (s2[k] as Dictionary)["pos"])
		assert_eq((s1[k] as Dictionary)["name"], (s2[k] as Dictionary)["name"])
	# Distances : pour tous les chunks proches de Blémont, aucun décor sur la route ni dans la ville.
	var cs := def.chunk_size
	for cx in range(1, 6):
		for cz in range(9, 13):
			var data := TerrainChunk.compute(gen, cx, cz)
			for entry: Dictionary in data["scatter"]:
				var p: Vector3 = entry["pos"]
				var x := p.x + cx * cs
				var z := p.z + cz * cs
				assert_true(gen.road_edge_distance(x, z) >= 4.0, "décor hors route (%d,%d)" % [cx, cz])
				assert_true(gen.site_edge_distance(x, z) >= 10.0, "décor hors ville (%d,%d)" % [cx, cz])
				assert_true(is_equal_approx(p.y, gen.height_at(x, z)), "décor posé sur le sol")
