# Rôle : collisions des décors semés (ScatterRule.solid, ARCHI §15.2) — règles solides d'island.tres (troncs, rochers,
# souches, troncs couchés ; ni herbes, ni fleurs, ni buissons bas, ni cailloux), mêmes formes avec et sans affichage
# (le serveur sans affichage ne dessine aucun décor mais porte leurs collisions), formes à l'échelle du tirage, corps
# propre des scènes de décor retiré des décors dessinés, routes hors de portée des formes ; coût mesuré.
# Exécution : lanceur de tests headless (l'affichage est simulé par Vfx.force_display, remis à false après chaque test).
extends TestCase

const ISLAND := "res://data/world/island.tres"
## Scènes de décor qui bloquent (forme dans leur scène) et celles qu'on traverse (aucune forme, règle jamais solide).
const SOLID_SCENES: Array[String] = ["tree", "birch", "pine", "windswept_tree", "rock", "mossy_boulder", "stump", "fallen_log"]
const SOFT_SCENES: Array[String] = ["bush", "fern", "flower_patch", "reeds", "heather", "gorse", "dry_grass", "driftwood"]
const PEBBLE_MAX_SCALE := 0.5      # rock.tscn semé plus petit : cailloux, traversables
## Chunks de contrôle : cœur, forêt, lande, couture prairie / lande, ville, bord de mer.
const CHUNKS: Array[Vector2i] = [Vector2i(7, 7), Vector2i(8, 5), Vector2i(4, 19), Vector2i(6, 16), Vector2i(10, 10), Vector2i(3, 9), Vector2i(12, 4)]


func after_each() -> void:
	Vfx.force_display = false
	super.after_each()


func _rules(def: WorldDef) -> Array[ScatterRule]:
	var out: Array[ScatterRule] = []
	for b: BiomeDef in def.biomes:
		for r: ScatterRule in b.scatter:
			out.append(r)
	return out


func _scene_name(rule: ScatterRule) -> String:
	return rule.scene_path.get_file().get_basename()


func test_regles_solides_d_island() -> void:
	var def := load(ISLAND) as WorldDef
	var solid := 0
	for rule: ScatterRule in _rules(def):
		var scene := _scene_name(rule)
		var label := "%s (échelle %.2f à %.2f)" % [scene, rule.scale_min, rule.scale_max]
		if SOFT_SCENES.has(scene):
			assert_false(rule.solid, "traversable : %s" % label)
			assert_true(TerrainChunk.solid_shapes_of(rule.scene_path).is_empty(), "aucune forme dans la scène : %s" % label)
			continue
		assert_true(SOLID_SCENES.has(scene), "scène de décor classée (solide ou traversable) : %s" % label)
		var expected := not (scene == "rock" and rule.scale_max < PEBBLE_MAX_SCALE)
		assert_eq(rule.solid, expected, "solide : %s" % label)
		assert_false(TerrainChunk.solid_shapes_of(rule.scene_path).is_empty(), "forme de collision dans la scène : %s" % label)
		if rule.solid:
			solid += 1
	assert_true(solid >= 10, "règles solides (%d)" % solid)
	assert_false(ScatterRule.new().solid, "par défaut, un décor est traversable (comportement d'origine)")


## La forme la plus large d'un décor solide, à l'échelle maximale de sa règle, reste hors de la chaussée
## (min_road_distance se mesure depuis le BORD de la route : WorldGen.road_edge_distance).
func test_formes_solides_hors_des_routes() -> void:
	var def := load(ISLAND) as WorldDef
	for rule: ScatterRule in _rules(def):
		if not rule.solid:
			continue
		var reach := 0.0
		for s: Dictionary in TerrainChunk.solid_shapes_of(rule.scene_path):
			reach = maxf(reach, _footprint(s["shape"], s["xform"]))
		reach *= rule.scale_max
		assert_true(rule.min_road_distance >= reach,
			"%s : min_road_distance %.1f (depuis le bord) ≥ emprise %.2f" % [_scene_name(rule), rule.min_road_distance, reach])
		assert_true(rule.min_site_distance > 0.0, "%s : jamais dans un site (points d'apparition)" % _scene_name(rule))


## Rayon horizontal, depuis le pied du décor, du point le plus éloigné de la forme.
func _footprint(shape: Shape3D, xf: Transform3D) -> float:
	var o := Vector2(xf.origin.x, xf.origin.z).length()
	if shape is CylinderShape3D:
		return o + (shape as CylinderShape3D).radius
	if shape is BoxShape3D:
		var h := (shape as BoxShape3D).size * 0.5
		return o + Vector2(h.x, h.z).length()
	return o + 1.0


func _solid_shapes(chunk: TerrainChunk) -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	for c: Node in chunk.get_children():
		if c is CollisionShape3D and String(c.name).begins_with(TerrainChunk.SOLID_PREFIX):
			out.append(c as CollisionShape3D)
	return out


func _describe(cs: CollisionShape3D) -> String:
	var dims := ""
	if cs.shape is CylinderShape3D:
		dims = "cyl %.4f %.4f" % [(cs.shape as CylinderShape3D).radius, (cs.shape as CylinderShape3D).height]
	elif cs.shape is BoxShape3D:
		dims = "box %s" % (cs.shape as BoxShape3D).size
	return "%s %s %s" % [cs.name, cs.transform, dims]


func test_memes_collisions_avec_et_sans_affichage() -> void:
	var def := load(ISLAND) as WorldDef
	var gen := WorldGen.new(def)
	var total := 0
	var with_trunk := 0
	for k: Vector2i in CHUNKS:
		Vfx.force_display = true
		var shown := TerrainChunk.build(TerrainChunk.compute(gen, k.x, k.y), def.chunk_size, {})
		Vfx.force_display = false
		var data := TerrainChunk.compute(gen, k.x, k.y)
		assert_false(data.has("scatter"), "serveur : aucun décor dessiné (%s)" % k)
		var bare := TerrainChunk.build(data, def.chunk_size, {})
		var a := _solid_shapes(shown).map(_describe)
		var b := _solid_shapes(bare).map(_describe)
		assert_eq(b, a, "mêmes formes solides avec et sans affichage, chunk %s" % k)
		total += a.size()
		for cs: CollisionShape3D in _solid_shapes(bare):
			if cs.shape is CylinderShape3D:
				with_trunk += 1
		assert_null(bare.get_node_or_null("Mesh"), "serveur : pas de maillage")
		for c: Node in bare.get_children():
			assert_true(c is CollisionShape3D, "serveur : seulement des formes (%s)" % c.name)
		# Décors dessinés : leur corps propre est retiré (la collision est sur le chunk, identique partout).
		for inst: Node in shown.find_children("Scatter_*", "", false, false):
			assert_true(inst.find_children("*", "StaticBody3D", true, false).is_empty(), "corps de décor retiré : %s" % inst.name)
		assert_eq(shown.collision_layer, Layers.WORLD, "couche WORLD : joueurs, monstres, caméra et projectiles")
		shown.free()
		bare.free()
	assert_true(total > 20, "formes solides sur les chunks de contrôle (%d)" % total)
	assert_true(with_trunk > 5, "troncs (cylindres) parmi elles (%d)" % with_trunk)


## Formes à l'échelle (s, sy, s) et au cap du tirage, posées au pied du décor.
func test_formes_a_l_echelle_du_tirage() -> void:
	var def := load(ISLAND) as WorldDef
	var gen := WorldGen.new(def)
	var checked := 0
	for k: Vector2i in CHUNKS:
		var entries: Array = TerrainChunk._compute_scatter(gen, k.x, k.y, true)
		var chunk := TerrainChunk.build({"cx": k.x, "cz": k.y, "heights": gen.build_chunk_heights(k.x, k.y, TerrainChunk.RESOLUTION),
				"solids": entries}, def.chunk_size, {})
		for e: Dictionary in entries:
			var cs := chunk.get_node_or_null(NodePath("%s%s_0" % [TerrainChunk.SOLID_PREFIX, e["name"]])) as CollisionShape3D
			assert_not_null(cs, "forme de %s" % e["name"])
			if cs == null:
				continue
			var src: Dictionary = TerrainChunk.solid_shapes_of(e["scene"])[0]
			var scale: Vector3 = e["scale"]
			var src_shape: Shape3D = src["shape"]
			if src_shape is CylinderShape3D:
				assert_true(is_equal_approx((cs.shape as CylinderShape3D).radius, (src_shape as CylinderShape3D).radius * scale.x), "rayon × s")
				assert_true(is_equal_approx((cs.shape as CylinderShape3D).height, (src_shape as CylinderShape3D).height * scale.y), "hauteur × sy")
			elif src_shape is BoxShape3D:
				assert_true((cs.shape as BoxShape3D).size.is_equal_approx((src_shape as BoxShape3D).size * scale), "boîte × (s, sy, s)")
			var pos: Vector3 = e["pos"]
			var expect := pos + Basis(Vector3.UP, e["yaw"]) * ((src["xform"] as Transform3D).origin * scale)
			assert_true(cs.position.is_equal_approx(expect), "posée au pied du décor, au cap du tirage (%s)" % e["name"])
			assert_true(cs.position.y - _half_height(cs.shape) < pos.y, "enfoncée sous le sol (pentes) : %s" % e["name"])
			checked += 1
		chunk.free()
	assert_true(checked > 20, "formes vérifiées (%d)" % checked)


func _half_height(shape: Shape3D) -> float:
	if shape is CylinderShape3D:
		return (shape as CylinderShape3D).height * 0.5
	if shape is BoxShape3D:
		return (shape as BoxShape3D).size.y * 0.5
	return 0.0


## Coût (serveur sans affichage) : calcul des seules positions solides et construction des formes, mesurés et bornés.
func test_cout_des_collisions_de_decor() -> void:
	var def := load(ISLAND) as WorldDef
	var gen := WorldGen.new(def)
	TerrainChunk.warm_solid_shapes(def)
	var max_shapes := 0
	var total := 0
	var heights_us := 0
	var compute_us := 0
	var build_us := 0
	var n := 0
	for cz in range(2, 20, 2):
		for cx in range(2, 16, 2):
			var th := Time.get_ticks_usec()
			gen.build_chunk_heights(cx, cz, TerrainChunk.RESOLUTION)
			heights_us += Time.get_ticks_usec() - th
			var t0 := Time.get_ticks_usec()
			var data := TerrainChunk.compute(gen, cx, cz)
			var t1 := Time.get_ticks_usec()
			var chunk := TerrainChunk.build(data, def.chunk_size, {})
			var t2 := Time.get_ticks_usec()
			compute_us += t1 - t0
			build_us += t2 - t1
			var c := _solid_shapes(chunk).size()
			max_shapes = maxi(max_shapes, c)
			total += c
			n += 1
			chunk.free()
	print("  [mesure] décors solides : %d chunks, %.1f formes/chunk en moyenne, %d au plus ; calcul serveur %.2f ms/chunk (hauteurs seules %.2f, fil de travail), construction %.3f ms/chunk (fil principal)"
			% [n, float(total) / n, max_shapes, compute_us / 1000.0 / n, heights_us / 1000.0 / n, build_us / 1000.0 / n])
	assert_true(max_shapes <= 80, "formes par chunk bornées (%d)" % max_shapes)
	var streamer := ChunkStreamer.new()
	assert_true(build_us / 1000.0 / n < streamer.build_budget_ms, "construction sous le budget d'une image")
	streamer.free()
