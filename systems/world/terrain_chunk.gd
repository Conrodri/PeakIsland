# Rôle : un chunk de terrain (maillage 33 x 33 coloré par sommet, HeightMapShape3D sur la couche WORLD, décors) — ARCHI §15.
# Exécution : les deux. compute() est pur et tourne dans WorkerThreadPool ; build() tourne sur le fil principal.
class_name TerrainChunk
extends StaticBody3D

const RESOLUTION := 33
const LAKE_BEACH_FADE := 2.0        # m de fondu sable / herbe au bord de la plage d'un lac
const SAND_MAX_ABOVE_SEA := 1.2     # m au-dessus de la mer : sable
const SAND_FADE := 0.8              # m de fondu herbe / sable
const ROAD_FADE := 1.5              # m de fondu route / herbe
const SCATTER_MIN_ABOVE_SEA := 0.5  # pas de décor dans l'eau

static var _material: StandardMaterial3D

var chunk_x: int
var chunk_z: int


## Calcule toutes les données d'un chunk (sans toucher à l'arbre ni aux ressources de rendu).
static func compute(gen: WorldGen, cx: int, cz: int) -> Dictionary:
	var def := gen.world_def
	var cs := def.chunk_size
	var step := cs / float(RESOLUTION - 1)
	var ox := cx * cs
	var oz := cz * cs
	var heights := gen.build_chunk_heights(cx, cz, RESOLUTION)
	if heights.size() != RESOLUTION * RESOLUTION:
		push_error("TerrainChunk.compute : hauteurs invalides pour le chunk (%d, %d) (%d valeurs, %d attendues)" % [cx, cz, heights.size(), RESOLUTION * RESOLUTION])
		return {}
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(RESOLUTION * RESOLUTION)
	normals.resize(RESOLUTION * RESOLUTION)
	colors.resize(RESOLUTION * RESOLUTION)
	for j in range(RESOLUTION):
		for i in range(RESOLUTION):
			var idx := j * RESOLUTION + i
			var x := ox + i * step
			var z := oz + j * step
			var h := heights[idx]
			vertices[idx] = Vector3(i * step, h, j * step)
			var dx := gen.height_at(x - step, z) - gen.height_at(x + step, z)
			var dz := gen.height_at(x, z - step) - gen.height_at(x, z + step)
			normals[idx] = Vector3(dx, 2.0 * step, dz).normalized()
			colors[idx] = _vertex_color(gen, x, z, h)
	var indices := PackedInt32Array()
	indices.resize((RESOLUTION - 1) * (RESOLUTION - 1) * 6)
	var k := 0
	for j in range(RESOLUTION - 1):
		for i in range(RESOLUTION - 1):
			var a := j * RESOLUTION + i
			var b := a + 1
			var c := a + RESOLUTION
			var d := c + 1
			indices[k] = a
			indices[k + 1] = b
			indices[k + 2] = c
			indices[k + 3] = b
			indices[k + 4] = d
			indices[k + 5] = c
			k += 6
	return {
		"cx": cx, "cz": cz, "heights": heights, "vertices": vertices, "normals": normals,
		"colors": colors, "indices": indices, "scatter": _compute_scatter(gen, cx, cz),
	}


## Construit le nœud d'un chunk à partir des données de compute() ; warned évite de répéter un avertissement.
static func build(data: Dictionary, chunk_size: float, warned: Dictionary) -> TerrainChunk:
	var cx: int = data["cx"]
	var cz: int = data["cz"]
	var chunk := TerrainChunk.new()
	chunk.name = "Chunk_%d_%d" % [cx, cz]
	chunk.chunk_x = cx
	chunk.chunk_z = cz
	chunk.collision_layer = Layers.WORLD
	chunk.collision_mask = 0
	chunk.position = Vector3(cx * chunk_size, 0.0, cz * chunk_size)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_COLOR] = data["colors"]
	arrays[Mesh.ARRAY_INDEX] = data["indices"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = _get_material()
	chunk.add_child(mi)

	var shape := HeightMapShape3D.new()
	shape.map_width = RESOLUTION
	shape.map_depth = RESOLUTION
	shape.map_data = data["heights"]
	var cshape := CollisionShape3D.new()
	cshape.name = "Collision"
	cshape.shape = shape
	var unit := chunk_size / float(RESOLUTION - 1)
	cshape.scale = Vector3(unit, 1.0, unit)
	cshape.position = Vector3(chunk_size * 0.5, 0.0, chunk_size * 0.5)
	chunk.add_child(cshape)

	var scatter: Array = data["scatter"]
	for entry: Dictionary in scatter:
		var path: String = entry["scene"]
		var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
		if packed == null:
			if not warned.has(path):
				warned[path] = true
				push_error("TerrainChunk : scène de décor introuvable '%s' (dispersion ignorée)" % path)
			continue
		var inst := packed.instantiate() as Node3D
		if inst == null:
			if not warned.has(path):
				warned[path] = true
				push_error("TerrainChunk : la scène de décor '%s' n'est pas un Node3D" % path)
			continue
		inst.name = entry["name"]
		inst.position = entry["pos"]
		inst.rotation.y = entry["yaw"]
		chunk.add_child(inst)
	return chunk


static func _get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true   # couleurs des constantes et de BiomeDef saisies en sRGB : sinon délavées
		_material.roughness = 1.0
	return _material


## Couleur d'un sommet : sol, plage, route, fond et plage de lac, toutes fondues entre biomes (WorldGen.biome_weights) ;
## en mer, celles des biomes les plus proches.
static func _vertex_color(gen: WorldGen, x: float, z: float, h: float) -> Color:
	var weights := gen.biome_weights(x, z)
	var sand := gen.blend_color(weights, &"sand_color")
	var lake := gen.lake_at(x, z)
	if lake != null:
		var bed := gen.blend_color(weights, &"lake_bed_color")
		return sand.lerp(bed, clampf(gen.lake_depth_at(x, z) / maxf(lake.depth, 0.001), 0.0, 1.0))
	var sea := gen.world_def.sea_level
	var sand_w := 1.0 - smoothstep(sea + SAND_MAX_ABOVE_SEA - SAND_FADE, sea + SAND_MAX_ABOVE_SEA, h)
	var c := gen.blend_color(weights, &"ground_color").lerp(sand, sand_w)
	var road_w := 1.0 - smoothstep(0.0, ROAD_FADE, gen.road_edge_distance(x, z))
	if road_w > 0.0:
		c = c.lerp(gen.blend_color(weights, &"road_color"), road_w)
	return c.lerp(sand, gen.lake_beach_weight(x, z, LAKE_BEACH_FADE))


# Tirage déterministe : graine + coordonnées de chunk + salt de la règle (+ position de la règle dans la donnée).
static func _compute_scatter(gen: WorldGen, cx: int, cz: int) -> Array:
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
				# Les trois tirages sont toujours consommés : un rejet ne décale pas les décors suivants.
				var x := (cx + rng.randf()) * cs
				var z := (cz + rng.randf()) * cs
				var yaw := rng.randf() * TAU
				if gen.biome_at(x, z) != biome:
					continue
				if gen.road_edge_distance(x, z) < rule.min_road_distance:
					continue
				if gen.site_edge_distance(x, z) < rule.min_site_distance:
					continue
				var h := gen.height_at(x, z)
				if h < def.sea_level + SCATTER_MIN_ABOVE_SEA:
					continue
				out.append({
					"scene": rule.scene_path,
					"name": "Scatter_%d_%d_%d" % [bi, ri, n],
					"pos": Vector3(x - cx * cs, h, z - cz * cs),
					"yaw": yaw,
				})
	return out
