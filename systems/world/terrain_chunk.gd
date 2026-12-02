# Rôle : un chunk de terrain (maillage 33 x 33 coloré par sommet, HeightMapShape3D sur la couche WORLD, décors) — ARCHI §15.
# Exécution : les deux. compute() est pur et tourne dans WorkerThreadPool ; build() tourne sur le fil principal.
# Serveur sans affichage (Vfx.has_display() faux) : hauteurs et collisions seulement (sol et décors solides), ni maillage
# ni décors dessinés.
# Décors solides (ScatterRule.solid, §15.2) : formes du StaticBody3D de la scène du décor, mises à l'échelle du tirage
# et posées comme CollisionShape3D sur CE StaticBody (couche WORLD) : un seul corps par chunk, mêmes formes sur tous les
# pairs (le tirage est pur). Le corps propre de la scène d'un décor dessiné est retiré (il n'existerait que chez les
# clients).
class_name TerrainChunk
extends StaticBody3D

const RESOLUTION := 33
const LAKE_BEACH_FADE := 2.0        # m de fondu sable / herbe au bord de la plage d'un lac
const SAND_MAX_ABOVE_SEA := 1.2     # m au-dessus de la mer : sable
const SAND_FADE := 0.8              # m de fondu herbe / sable
const ROAD_FADE := 1.5              # m de fondu route / herbe
const CLUSTER_FADE := 0.08          # demi-largeur du fondu autour du seuil de regroupement (lisière des bosquets)
const VISIBILITY_MARGIN := 0.1      # part de visibility_range_end en hystérésis (pas de clignotement à la limite)
const SOLID_PREFIX := "Solide_"     # nom des formes de collision des décors solides (enfants du chunk)

static var _material: StandardMaterial3D
## Chemin de scène de décor → [{"shape": Shape3D, "xform": Transform3D}] : formes de son StaticBody3D, dans le repère de
## la racine du décor (fil principal seulement : build, warm_solid_shapes).
static var _solid_shapes: Dictionary = {}

var chunk_x: int
var chunk_z: int


## Calcule toutes les données d'un chunk (sans toucher à l'arbre ni aux ressources de rendu).
static func compute(gen: WorldGen, cx: int, cz: int) -> Dictionary:
	var def := gen.world_def
	var cs := def.chunk_size
	var step := cs / float(RESOLUTION - 1)
	var ox := cx * cs
	var oz := cz * cs
	# Serveur sans affichage : seules les hauteurs servent (collision, requêtes de sol) ; ni maillage, ni couleurs, ni décors.
	if not Vfx.has_display():
		var only := gen.build_chunk_heights(cx, cz, RESOLUTION)
		if only.size() != RESOLUTION * RESOLUTION:
			push_error("TerrainChunk.compute : hauteurs invalides pour le chunk (%d, %d) (%d valeurs, %d attendues)" % [cx, cz, only.size(), RESOLUTION * RESOLUTION])
			return {}
		# Décors solides seulement (positions et échelles) : la collision doit exister aussi sur le serveur.
		return {"cx": cx, "cz": cz, "heights": only, "solids": _compute_scatter(gen, cx, cz, true)}
	# Une seule grille (R + 2)² : le chunk plus un anneau d'un sommet autour, pour les normales (différences centrées).
	var grid_n := RESOLUTION + 2
	var grid := PackedFloat64Array()   # double : mêmes différences que height_at direct (pas d'arrondi float32)
	grid.resize(grid_n * grid_n)
	for gj in range(grid_n):
		for gi in range(grid_n):
			grid[gj * grid_n + gi] = gen.height_at(ox + (gi - 1) * step, oz + (gj - 1) * step)
	var heights := PackedFloat32Array()
	heights.resize(RESOLUTION * RESOLUTION)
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
			var g := (j + 1) * grid_n + (i + 1)
			heights[idx] = grid[g]
			var h := heights[idx]   # float32 comme build_chunk_heights : sommet, couleur et collision concordent
			vertices[idx] = Vector3(i * step, h, j * step)
			var dx := grid[g - 1] - grid[g + 1]
			var dz := grid[g - grid_n] - grid[g + grid_n]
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

	var visual := data.has("vertices")   # absent sur un serveur sans affichage (voir compute)
	if visual:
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

	var scatter: Array = data["scatter"] if visual else []
	var solids: Array = data.get("solids", []) if not visual else scatter
	for entry: Dictionary in solids:
		if entry["solid"]:
			_add_solid_shapes(chunk, entry, warned)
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
		_strip_bodies(inst)
		inst.name = entry["name"]
		inst.position = entry["pos"]
		inst.rotation.y = entry["yaw"]
		inst.scale = entry["scale"]
		var vis_end: float = entry["vis_end"]
		if vis_end > 0.0:
			_set_visibility_range(inst, vis_end)
		if not entry["cast_shadow"]:
			_set_no_shadow(inst)
		chunk.add_child(inst)
	return chunk


## Pose sur le chunk les formes de collision d'un décor solide : celles de sa scène, à l'échelle (s, sy, s) et au cap du
## tirage. Les dimensions sont recalculées (pas de CollisionShape3D mise à l'échelle, mal gérée par la physique).
static func _add_solid_shapes(chunk: TerrainChunk, entry: Dictionary, warned: Dictionary) -> void:
	var path: String = entry["scene"]
	var shapes := solid_shapes_of(path, warned)
	var scale: Vector3 = entry["scale"]
	var place := Transform3D(Basis(Vector3.UP, entry["yaw"]), entry["pos"])
	for i in range(shapes.size()):
		var src: Dictionary = shapes[i]
		var local: Transform3D = src["xform"]
		var cs := CollisionShape3D.new()
		cs.name = "%s%s_%d" % [SOLID_PREFIX, entry["name"], i]
		cs.shape = _scaled_shape(src["shape"], scale)
		cs.transform = Transform3D(place.basis * local.basis, place * (local.origin * scale))
		chunk.add_child(cs)


## Formes du StaticBody3D d'une scène de décor (repère de sa racine), lues une fois puis gardées. Seules les formes
## debout (rotation autour de Y seulement, sans échelle) sont prises : l'échelle (s, sy, s) du tirage s'y applique
## exactement. Scène sans corps : tableau vide (règle solid sans effet, signalée une fois).
static func solid_shapes_of(path: String, warned: Dictionary = {}) -> Array:
	if _solid_shapes.has(path):
		return _solid_shapes[path]
	var out: Array = []
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	var root := packed.instantiate() as Node3D if packed != null else null
	if root == null:
		push_error("TerrainChunk : scène de décor solide illisible '%s' (aucune collision)" % path)
	else:
		for body: Node in root.find_children("*", "StaticBody3D", true, false):
			for c: Node in body.get_children():
				var cs := c as CollisionShape3D
				if cs == null or cs.shape == null or cs.disabled:
					continue
				var xf := _relative_to(cs, root)
				if not xf.basis.y.is_equal_approx(Vector3.UP) or not is_equal_approx(xf.basis.x.length(), 1.0):
					push_error("TerrainChunk : forme %s de '%s' penchée ou mise à l'échelle, ignorée" % [cs.name, path])
					continue
				out.append({"shape": cs.shape, "xform": xf})
		root.free()
		if out.is_empty() and not warned.has("solid:" + path):
			warned["solid:" + path] = true
			push_warning("TerrainChunk : règle solide sur '%s', scène sans StaticBody3D : décor traversable" % path)
	_solid_shapes[path] = out
	return out


## Lit d'avance les formes de toutes les règles solides (au chargement du monde, pas pendant la construction d'un chunk).
static func warm_solid_shapes(def: WorldDef) -> void:
	for biome: BiomeDef in def.biomes:
		for rule: ScatterRule in biome.scatter:
			if rule.solid:
				solid_shapes_of(rule.scene_path)


static func _relative_to(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Copie d'une forme à l'échelle (s, sy, s) : rayon × s, hauteur × sy, boîte composante par composante.
static func _scaled_shape(shape: Shape3D, scale: Vector3) -> Shape3D:
	if shape is CylinderShape3D:
		var cyl := CylinderShape3D.new()
		cyl.radius = (shape as CylinderShape3D).radius * scale.x
		cyl.height = (shape as CylinderShape3D).height * scale.y
		return cyl
	if shape is BoxShape3D:
		var box := BoxShape3D.new()
		box.size = (shape as BoxShape3D).size * scale
		return box
	if shape is CapsuleShape3D:
		var cap := CapsuleShape3D.new()
		cap.radius = (shape as CapsuleShape3D).radius * scale.x
		cap.height = maxf((shape as CapsuleShape3D).height * scale.y, cap.radius * 2.0)
		return cap
	if shape is SphereShape3D:
		var sph := SphereShape3D.new()
		sph.radius = (shape as SphereShape3D).radius * scale.x
		return sph
	push_error("TerrainChunk : forme %s non mise à l'échelle (cylindre, boîte, capsule ou sphère attendus)" % shape.get_class())
	return shape


## Retire les corps propres d'un décor dessiné (StaticBody3D de sa scène) : sa collision est sur le chunk, identique
## sur tous les pairs, ou n'existe pas (règle non solide).
static func _strip_bodies(inst: Node) -> void:
	for body: Node in inst.find_children("*", "StaticBody3D", true, false):
		body.get_parent().remove_child(body)
		body.free()


## Distance de visibilité sur toute la géométrie d'un décor (petits décors : coût de rendu borné).
static func _set_visibility_range(node: Node, end: float) -> void:
	var gi := node as GeometryInstance3D
	if gi != null:
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = end * VISIBILITY_MARGIN
	for c: Node in node.get_children():
		_set_visibility_range(c, end)


## Retire l'ombre portée de toute la géométrie d'un décor (petits décors : l'ombre coûte plus qu'elle n'apporte).
static func _set_no_shadow(node: Node) -> void:
	var gi := node as GeometryInstance3D
	if gi != null:
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_set_no_shadow(c)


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
# Deux flux : `rng` (x, z, cap : celui d'origine, inchangé) et `vary` (échelle, étirement, regroupement), chacun
# consommé dans un ordre fixe à chaque essai, rejeté ou non : un rejet ne décale jamais les décors suivants, et une
# règle sans les champs de variété garde exactement ses positions d'origine.
## solid_only : seulement les règles solides (serveur sans affichage) ; leurs tirages sont identiques (un flux par règle).
static func _compute_scatter(gen: WorldGen, cx: int, cz: int, solid_only: bool = false) -> Array:
	var def := gen.world_def
	var cs := def.chunk_size
	var out: Array = []
	for bi in range(def.biomes.size()):
		var biome: BiomeDef = def.biomes[bi]
		for ri in range(biome.scatter.size()):
			var rule: ScatterRule = biome.scatter[ri]
			if solid_only and not rule.solid:
				continue
			var mix: int = def.seed * 73856093 ^ cx * 19349663 ^ cz * 83492791 ^ (rule.salt + 1) * 2654435761 ^ (bi * 31 + ri + 1) * 40503
			var rng := RandomNumberGenerator.new()
			rng.seed = mix
			var vary := RandomNumberGenerator.new()
			vary.seed = mix ^ 0x5DEECE66D
			var noise := cluster_noise(def, rule)
			var spacing2 := rule.min_spacing * rule.min_spacing
			var placed := PackedVector2Array()
			for n in range(rule.per_chunk):
				var x := (cx + rng.randf()) * cs
				var z := (cz + rng.randf()) * cs
				var yaw := rng.randf() * TAU
				var scale_roll := vary.randf()
				var stretch_roll := vary.randf()
				var cluster_roll := vary.randf()
				if noise != null and cluster_roll >= cluster_density(noise, rule, x, z):
					continue
				if gen.biome_at(x, z) != biome:
					continue
				if gen.road_edge_distance(x, z) < rule.min_road_distance:
					continue
				if gen.site_edge_distance(x, z) < rule.min_site_distance:
					continue
				var h := gen.height_at(x, z)
				if h < def.sea_level + rule.min_height:
					continue
				if rule.max_height > 0.0 and h > def.sea_level + rule.max_height:
					continue
				if spacing2 > 0.0 and _too_close(placed, Vector2(x, z), spacing2):
					continue
				placed.append(Vector2(x, z))
				var s := lerpf(rule.scale_min, rule.scale_max, scale_roll)
				var sy := s * (1.0 + (stretch_roll * 2.0 - 1.0) * rule.height_jitter)
				out.append({
					"scene": rule.scene_path,
					"name": "Scatter_%d_%d_%d" % [bi, ri, n],
					"pos": Vector3(x - cx * cs, h, z - cz * cs),
					"yaw": yaw,
					"scale": Vector3(s, sy, s),
					"vis_end": rule.visibility_range_end,
					"cast_shadow": rule.cast_shadow,
					"solid": rule.solid,
				})
	return out


## Bruit de regroupement d'une règle (null sans regroupement) : ne dépend que de la graine du monde et de cluster_salt,
## donc continu d'un chunk à l'autre et identique sur tous les pairs. Créé par appel (sûr dans WorkerThreadPool).
static func cluster_noise(def: WorldDef, rule: ScatterRule) -> FastNoiseLite:
	if rule.cluster_frequency <= 0.0 or rule.cluster_threshold <= 0.0:
		return null
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.seed = def.seed ^ ((rule.cluster_salt + 1) * 92821)
	noise.frequency = rule.cluster_frequency
	return noise


## Probabilité de garder un essai en (x, z) : 0 dans les clairières, 1 dans les bosquets, fondu sur la lisière.
static func cluster_density(noise: FastNoiseLite, rule: ScatterRule, x: float, z: float) -> float:
	var d := noise.get_noise_2d(x, z) * 0.5 + 0.5
	return smoothstep(rule.cluster_threshold - CLUSTER_FADE, rule.cluster_threshold + CLUSTER_FADE, d)


static func _too_close(placed: PackedVector2Array, p: Vector2, spacing2: float) -> bool:
	for q: Vector2 in placed:
		if p.distance_squared_to(q) < spacing2:
			return true
	return false
