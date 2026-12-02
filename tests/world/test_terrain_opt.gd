# Rôle : tests des optimisations de TerrainChunk (normales depuis une seule grille de hauteurs, serveur sans affichage,
# ombre des petits décors) : résultats identiques à l'ancien calcul, rien de visuel sans affichage.
# Exécution : lanceur de tests headless (l'affichage est simulé par Vfx.force_display, remis à false après chaque test).
extends TestCase

const ISLAND := "res://data/world/island.tres"


func before_each() -> void:
	super.before_each()
	Vfx.force_display = true


func after_each() -> void:
	Vfx.force_display = false
	super.after_each()


## Ancien calcul : quatre height_at de plus par sommet.
func _legacy_normals(gen: WorldGen, cx: int, cz: int) -> PackedVector3Array:
	var res := TerrainChunk.RESOLUTION
	var step := gen.world_def.chunk_size / float(res - 1)
	var ox := cx * gen.world_def.chunk_size
	var oz := cz * gen.world_def.chunk_size
	var out := PackedVector3Array()
	out.resize(res * res)
	for j in range(res):
		for i in range(res):
			var x := ox + i * step
			var z := oz + j * step
			var dx := gen.height_at(x - step, z) - gen.height_at(x + step, z)
			var dz := gen.height_at(x, z - step) - gen.height_at(x, z + step)
			out[j * res + i] = Vector3(dx, 2.0 * step, dz).normalized()
	return out


func test_normals_identical_to_legacy_computation() -> void:
	var def := load(ISLAND) as WorldDef
	var gen := WorldGen.new(def)
	# Cœur, bords de l'île, mer, couture prairie / lande, chunk d'une ville.
	for k: Vector2i in [Vector2i(7, 7), Vector2i(0, 0), Vector2i(15, 15), Vector2i(-1, 3), Vector2i(6, 16), Vector2i(8, 5), Vector2i(4, 19)]:
		var data := TerrainChunk.compute(gen, k.x, k.y)
		assert_true((data["normals"] as PackedVector3Array) == _legacy_normals(gen, k.x, k.y), "normales identiques au chunk %s" % k)
		assert_true((data["heights"] as PackedFloat32Array) == gen.build_chunk_heights(k.x, k.y, TerrainChunk.RESOLUTION),
			"hauteurs identiques au chunk %s" % k)


func test_headless_server_computes_heights_only() -> void:
	Vfx.force_display = false
	var def := load(ISLAND) as WorldDef
	var gen := WorldGen.new(def)
	var data := TerrainChunk.compute(gen, 7, 7)
	assert_true(data["heights"] == gen.build_chunk_heights(7, 7, TerrainChunk.RESOLUTION), "hauteurs calculées")
	for key: String in ["vertices", "normals", "colors", "indices", "scatter"]:
		assert_false(data.has(key), "pas de %s sans affichage" % key)
	var chunk := TerrainChunk.build(data, def.chunk_size, {})
	assert_not_null(chunk.get_node_or_null("Collision"), "collision conservée")
	assert_eq(((chunk.get_node("Collision") as CollisionShape3D).shape as HeightMapShape3D).map_data.size(), 33 * 33)
	assert_null(chunk.get_node_or_null("Mesh"), "pas de maillage")
	# Décors solides (§15.2) : leurs formes de collision seulement, aucun décor dessiné.
	assert_true(data.has("solids"), "positions des décors solides calculées")
	assert_eq(chunk.get_child_count(), 1 + chunk.find_children(TerrainChunk.SOLID_PREFIX + "*", "CollisionShape3D", false, false).size(),
		"ni maillage ni décor : sol et formes des décors solides")
	chunk.free()


func test_scatter_cast_shadow_flag() -> void:
	var def := load(ISLAND) as WorldDef
	var gen := WorldGen.new(def)
	var data := TerrainChunk.compute(gen, 7, 7)
	var chunk := TerrainChunk.build(data, def.chunk_size, {})
	var off := 0
	var on := 0
	for g: Node in chunk.find_children("Scatter_*", "", false, false):
		for gi: Node in g.find_children("*", "GeometryInstance3D", true, false):
			if (gi as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				off += 1
			else:
				on += 1
	assert_true(off > 0, "petits décors sans ombre portée")
	assert_true(on > 0, "arbres et rochers gardent leur ombre")
	chunk.free()
	# Règle par défaut : ombre conservée.
	assert_true(ScatterRule.new().cast_shadow)
