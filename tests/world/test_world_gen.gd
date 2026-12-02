# Rôle : tests de WorldGen (déterminisme, aplanissement des sites, lacs creusés, mer, routes, bords de chunk), de island.tres
# et de la dispersion déterministe des décors (TerrainChunk.compute).
# Exécution : lanceur de tests headless.
extends TestCase


# TerrainChunk ne calcule maillage, couleurs et décors qu'avec un affichage : simulé ici (remis à false ensuite).
func before_each() -> void:
	Vfx.force_display = true


func after_each() -> void:
	Vfx.force_display = false

const ISLAND := "res://data/world/island.tres"


func _island() -> WorldDef:
	return load(ISLAND) as WorldDef


func test_island_resource_loads() -> void:
	var def := _island()
	assert_not_null(def, "island.tres chargeable")
	if def == null:
		return
	assert_true(def.biomes.size() >= 2, "au moins la prairie et la lande (exemple de biome ajouté par T21)")
	var biome := def.biomes[0]
	assert_eq(biome.id, &"prairie")
	assert_eq(biome.chunk_rect, Rect2i(0, 0, 16, 16))
	var lande := def.biomes[1]
	assert_eq(lande.id, &"lande")
	assert_eq(lande.chunk_rect, Rect2i(4, 16, 8, 4), "accolée au sud de la prairie")
	assert_eq(lande.roads.size(), 1, "une route vers l'Anse aux Crabes, qui part de la prairie (T22)")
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
	var all_sites: Array[SiteDef] = []
	for b: BiomeDef in def.biomes:
		all_sites.append_array(b.sites)   # tous les biomes : l'Anse aux Crabes (lande, au bord de la mer) comprise
	for site in all_sites:
		var centre := gen.height_at(site.position.x, site.position.y)
		var worst := 0.0
		for k in range(64):
			var ang := k * TAU / 64.0
			for frac: float in [0.25, 0.5, 0.75, 1.0]:
				var r: float = site.flatten_radius * frac
				var px := site.position.x + cos(ang) * r
				var pz := site.position.y + sin(ang) * r
				if gen.lake_edge_distance(px, pz) < 0.0:
					continue   # un lac de site (SiteDef.lakes) est creusé exprès dans la zone aplanie : testé à part
				var h := gen.height_at(px, pz)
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
	assert_eq(gen.biome_at(500.0, 1100.0).id, &"lande", "au sud de la prairie : la lande (T21)")
	assert_null(gen.biome_at(900.0, 1100.0))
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


## Monde d'essai : un site plat avec un lac en ellipse (LakeDef), construit en code.
func _lake_world() -> WorldDef:
	var def := WorldDef.new()
	def.seed = 7
	var biome := BiomeDef.new()
	biome.chunk_rect = Rect2i(0, 0, 8, 8)
	biome.height_scale = 0.0
	var site := SiteDef.new()
	site.id = &"t_port"
	site.position = Vector2(256, 256)
	site.flatten_radius = 100.0
	var lake := LakeDef.new()
	lake.offset = Vector2(40, 0)
	lake.radii = Vector2(20, 30)
	lake.depth = 3.0
	lake.shore_width = 10.0
	site.lakes.append(lake)
	biome.sites.append(site)
	def.biomes.append(biome)
	return def


func test_lake_is_dug_below_flattened_ground() -> void:
	var gen := WorldGen.new(_lake_world())
	var flat := gen.height_at(256.0, 256.0)
	var c := Vector2(296, 256)
	assert_true(absf(gen.height_at(c.x, c.y) - (flat - 3.0)) < 0.01, "fond du lac = sol aplani − depth")
	assert_eq(gen.lake_depth_at(c.x, c.y), 3.0)
	assert_true(absf(gen.height_at(c.x + 20.0, c.y) - flat) < 0.01, "rive (demi-axe x) au niveau du sol")
	assert_true(absf(gen.height_at(c.x, c.y + 30.0) - flat) < 0.01, "rive (demi-axe z) au niveau du sol")
	assert_true(absf(gen.height_at(c.x + 25.0, c.y) - flat) < 0.01, "hors du lac : intact")
	var mid := gen.height_at(c.x + 15.0, c.y)   # 5 m dans le lac : sur la pente
	assert_true(mid < flat - 0.1 and mid > flat - 3.0, "pente de rive (%.2f)" % (mid - flat))
	assert_true(gen.lake_edge_distance(c.x, c.y) < 0.0 and gen.lake_edge_distance(c.x + 25.0, c.y) > 0.0)
	assert_not_null(gen.lake_at(c.x, c.y))
	assert_null(gen.lake_at(c.x + 25.0, c.y))
	assert_eq(gen.lake_beach_weight(c.x + 22.0, c.y, 2.0), 1.0, "plage autour de la rive")


func test_lake_chunk_heights_and_collision_follow_the_dig() -> void:
	var gen := WorldGen.new(_lake_world())
	# Chunk (4, 4) : origine (256, 256), contient le centre du lac (296, 256) au sommet i = 20, j = 0.
	var heights := gen.build_chunk_heights(4, 4, 33)
	assert_eq(heights[20], gen.height_at(296.0, 256.0), "le maillage et la HeightMapShape3D suivent le lac")
	assert_true(heights[20] < heights[0] - 2.9, "creux au centre du lac")


func test_port_goujon_lake_in_island() -> void:
	var def := _island()
	var site := def.find_site(&"port_goujon")
	assert_eq(site.lakes.size(), 1, "Port-Goujon a son lac")
	var gen := WorldGen.new(def)
	var flat := gen.height_at(site.position.x, site.position.y)
	var c := site.position + site.lakes[0].offset
	assert_true(flat - gen.height_at(c.x, c.y) >= 2.5, "lac de Port-Goujon creusé d'au moins 2,5 m (%.2f)" % (flat - gen.height_at(c.x, c.y)))
	for other: SiteDef in def.biomes[0].sites:
		if other != site:
			assert_eq(other.lakes.size(), 0, "%s : pas de lac" % other.id)


## T20 B6 : la graine d'un biome vient de son id, pas de son rang dans la liste.
func test_biome_seed_depends_on_id_not_index() -> void:
	var def_a := WorldDef.new()
	def_a.seed = 5
	var b1 := BiomeDef.new()
	b1.id = &"alpha"
	b1.chunk_rect = Rect2i(0, 0, 4, 4)
	var b2 := BiomeDef.new()
	b2.id = &"beta"
	b2.chunk_rect = Rect2i(4, 0, 4, 4)
	def_a.biomes = [b1, b2]
	var def_b := WorldDef.new()
	def_b.seed = 5
	def_b.biomes = [b2, b1]   # ordre inversé
	var gen_a := WorldGen.new(def_a)
	var gen_b := WorldGen.new(def_b)
	for p: Vector2 in [Vector2(20, 30), Vector2(100, 77), Vector2(400, 120), Vector2(300, 200)]:
		assert_true(is_equal_approx(gen_a.height_at(p.x, p.y), gen_b.height_at(p.x, p.y)), "même hauteur à %s malgré l'ordre" % p)
	# Deux biomes d'ids différents ont des bruits différents.
	var diff := 0
	for k in range(20):
		var ha := gen_a.height_at(10.0 + k * 9.0, 40.0)
		var hb := gen_a.height_at(256.0 + 10.0 + k * 9.0, 40.0)
		if not is_equal_approx(ha, hb):
			diff += 1
	assert_true(diff > 0, "biomes distincts, reliefs distincts")


## T20 B8 : les couleurs de terrain viennent de BiomeDef (fond de lac).
func test_lake_bed_color_comes_from_biome() -> void:
	var def := _lake_world()
	var biome := def.biomes[0]
	biome.lake_bed_color = Color(1.0, 0.0, 0.0, 1.0)
	var gen := WorldGen.new(def)
	var data := TerrainChunk.compute(gen, 4, 4)
	var c: Color = data["colors"][20]   # sommet (296, 256) : centre du lac, fond plein
	assert_true(c.is_equal_approx(Color(1.0, 0.0, 0.0, 1.0)), "fond de lac lu dans BiomeDef (%s)" % c)
	biome.lake_bed_color = Color(0.0, 1.0, 0.0, 1.0)
	data = TerrainChunk.compute(WorldGen.new(def), 4, 4)
	c = data["colors"][20]
	assert_true(c.is_equal_approx(Color(0.0, 1.0, 0.0, 1.0)), "changer le champ change la couleur (%s)" % c)


## --- T22 : fondu entre biomes ---------------------------------------------------------------------------

const BLEND_RED := Color(0.8, 0.2, 0.1, 1.0)
const BLEND_BLUE := Color(0.1, 0.3, 0.8, 1.0)


## Deux biomes plats accolés en x = 256 (ouest : 4 × 4 chunks, est : 4 × 4 chunks), couleurs tranchées ;
## une route qui traverse la frontière en z = 128. east_base : base_height du biome est.
func _two_biomes(east_base: float) -> WorldDef:
	var def := WorldDef.new()
	def.seed = 11
	var west := BiomeDef.new()
	west.id = &"t_ouest"
	west.chunk_rect = Rect2i(0, 0, 4, 4)
	west.height_scale = 0.0
	west.base_height = 6.0
	west.ground_color = BLEND_RED
	west.sand_color = Color(0.9, 0.9, 0.1, 1.0)
	west.road_color = Color(0.2, 0.1, 0.0, 1.0)
	var east := BiomeDef.new()
	east.id = &"t_est"
	east.chunk_rect = Rect2i(4, 0, 4, 4)
	east.height_scale = 0.0
	east.base_height = east_base
	east.ground_color = BLEND_BLUE
	east.sand_color = Color(0.1, 0.1, 0.1, 1.0)
	east.road_color = Color(0.9, 0.9, 0.9, 1.0)
	var road := RoadDef.new()
	road.points = PackedVector2Array([Vector2(100, 128), Vector2(412, 128)])
	west.roads.append(road)
	def.biomes.append(west)
	def.biomes.append(east)
	return def


func _color_dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func test_biome_weights_sum_to_one_and_are_continuous() -> void:
	var gen := WorldGen.new(_two_biomes(6.0))
	var w := gen.biome_weights(100.0, 200.0)
	assert_eq(w.size(), 2)
	assert_eq(w[0], 1.0, "loin de la frontière : le biome seul")
	assert_eq(w[1], 0.0)
	w = gen.biome_weights(256.0, 200.0)
	assert_true(absf(w[0] - 0.5) < 0.001 and absf(w[1] - 0.5) < 0.001, "sur la frontière : moitié-moitié (%s)" % w)
	w = gen.biome_weights(-300.0, 200.0)
	assert_eq(w[0], 1.0, "en mer à l'ouest : le biome le plus proche")
	var prev := gen.biome_weights(150.0, 200.0)
	var worst := 0.0
	for k in range(1, 221):
		var cur := gen.biome_weights(150.0 + k * 1.0, 200.0)
		assert_true(absf(cur[0] + cur[1] - 1.0) < 0.0001, "somme 1 en x = %d" % (150 + k))
		worst = maxf(worst, absf(cur[1] - prev[1]))
		prev = cur
	assert_true(worst < 0.06, "fondu continu : variation max %.3f par mètre" % worst)
	var same := WorldGen.new(_two_biomes(6.0))
	assert_eq(same.biome_weights(250.5, 77.0), gen.biome_weights(250.5, 77.0), "déterministe")


func test_ground_color_fades_across_biome_border() -> void:
	var def := _two_biomes(6.0)
	def.biomes[0].roads.clear()
	var gen := WorldGen.new(def)
	var row: Array[Color] = []
	for cx: int in [2, 3, 4, 5]:
		var colors: PackedColorArray = TerrainChunk.compute(gen, cx, 1)["colors"]
		for i in range(TerrainChunk.RESOLUTION - (0 if cx == 5 else 1)):
			row.append(colors[10 * TerrainChunk.RESOLUTION + i])   # ligne z = 84, x de 128 à 384 m, tous les 2 m
	assert_true(row[0].is_equal_approx(BLEND_RED), "ouest, loin de la frontière : sa couleur (%s)" % row[0])
	assert_true(row[row.size() - 1].is_equal_approx(BLEND_BLUE), "est : sa couleur (%s)" % row[row.size() - 1])
	var jump := _color_dist(BLEND_RED, BLEND_BLUE)
	var worst := 0.0
	for k in range(1, row.size()):
		worst = maxf(worst, _color_dist(row[k], row[k - 1]))
	assert_true(worst < jump * 0.1, "pas de saut à la frontière : %.3f max entre deux sommets (saut franc : %.3f)" % [worst, jump])
	var again: PackedColorArray = TerrainChunk.compute(WorldGen.new(def), 4, 1)["colors"]
	assert_eq(again, TerrainChunk.compute(gen, 4, 1)["colors"], "même graine, mêmes couleurs (clients et serveur)")


func test_road_has_no_step_between_biomes_of_different_heights() -> void:
	var gen := WorldGen.new(_two_biomes(12.0))
	assert_true(absf(gen.height_at(110.0, 128.0) - 6.0) < 0.01, "route à l'ouest : base_height de l'ouest")
	assert_true(absf(gen.height_at(400.0, 128.0) - 12.0) < 0.01, "route à l'est : base_height de l'est")
	var worst := 0.0
	var prev := gen.height_at(150.0, 128.0)
	for k in range(1, 441):
		var h := gen.height_at(150.0 + k * 0.5, 128.0)
		worst = maxf(worst, absf(h - prev))
		prev = h
	assert_true(worst < 0.2, "pas de marche : %.3f m max tous les 0,5 m" % worst)
	var road_c := TerrainChunk._vertex_color(gen, 256.0, 128.0, gen.height_at(256.0, 128.0))
	var mid := Color(0.55, 0.5, 0.45, 1.0)
	assert_true(_color_dist(road_c, mid) < 0.02, "couleur de route fondue sur la frontière (%s)" % road_c)


func test_road_leaving_biome_does_not_raise_seabed_above_sea() -> void:
	var def := _two_biomes(6.0)
	def.biomes.remove_at(1)
	def.biomes[0].roads[0].points = PackedVector2Array([Vector2(100, 128), Vector2(-300, 128)])   # sort du biome vers la mer
	var gen := WorldGen.new(def)
	assert_true(absf(gen.height_at(100.0, 128.0) - 6.0) < 0.01, "route sur la terre : base_height du biome")
	for x: float in [-20.0, -60.0, -100.0, -200.0, -280.0]:
		assert_true(gen.height_at(x, 128.0) < def.sea_level, "route en mer immergée à x = %d (%.2f m)" % [x, gen.height_at(x, 128.0)])
	assert_eq(gen.height_at(-100.0, 128.0), WorldGen.new(def).height_at(-100.0, 128.0), "déterministe")


func test_sea_and_beach_take_the_local_biome_colors() -> void:
	var def := _two_biomes(6.0)
	def.biomes[0].roads.clear()
	def.biomes[1].chunk_rect = Rect2i(8, 0, 4, 4)   # écarté : de la mer entre les deux (256 → 512 m)
	var gen := WorldGen.new(def)
	var west_sea: PackedColorArray = TerrainChunk.compute(gen, -1, 1)["colors"]
	var east_sea: PackedColorArray = TerrainChunk.compute(gen, 12, 1)["colors"]
	for k: int in [0, 300, west_sea.size() - 1]:
		assert_true(west_sea[k].is_equal_approx(def.biomes[0].sand_color), "fond de mer à l'ouest : sable de l'ouest (%s)" % west_sea[k])
		assert_true(east_sea[k].is_equal_approx(def.biomes[1].sand_color), "fond de mer à l'est : sable de l'est (%s)" % east_sea[k])
	var mid := TerrainChunk.compute(gen, 6, 1)["colors"] as PackedColorArray   # 384 m : à mi-chemin
	var c := mid[10 * TerrainChunk.RESOLUTION]
	assert_false(c.is_equal_approx(def.biomes[0].sand_color), "pas de couleur du premier biome loin de lui")


## T20 M10 : hauteurs invalides → compute renvoie {} et journalise une erreur.
func test_compute_rejects_invalid_heights() -> void:
	var gen := _FailingGen.new(_lake_world())
	Vfx.force_display = false   # chemin sans affichage : c'est lui qui valide les hauteurs de build_chunk_heights
	begin_expect_errors()
	var data := TerrainChunk.compute(gen, 0, 0)
	end_expect_errors(1)
	assert_true(data.is_empty(), "données vides")


class _FailingGen extends WorldGen:
	func _init(def: WorldDef) -> void:
		super(def)

	func build_chunk_heights(_cx: int, _cz: int, _resolution: int) -> PackedFloat32Array:
		return PackedFloat32Array()
