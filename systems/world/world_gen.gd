# Rôle : générateur de terrain pur et déterministe, sans nœud ; source unique des hauteurs — ARCHI §15.
# Exécution : les deux (appelable depuis WorkerThreadPool : lecture seule après _init).
# Hauteur = bruit du biome (fondu aux frontières, mer en dehors), adouci le long des routes,
# puis aplani vers la hauteur du centre dans flatten_radius de chaque site.
class_name WorldGen
extends RefCounted

const BIOME_BLEND := 32.0       # demi-largeur (m) du fondu aux frontières de biome
const SEA_DEPTH := 12.0         # profondeur (m) sous le niveau de la mer hors de tout biome
const ROAD_BLEND := 14.0        # distance (m) depuis le bord de la route sur laquelle le relief revient
const ROAD_RELIEF := 0.25       # part du relief conservée sur la route
const FLATTEN_BLEND := 40.0     # largeur (m) du raccord après flatten_radius
const HEIGHT_AMPLITUDE := 0.5   # amplitude du bruit = height_scale * HEIGHT_AMPLITUDE
const FAR := 1.0e9

var world_def: WorldDef

var _chunk_size: float
var _noises: Array[FastNoiseLite] = []
var _sites: Array[SiteDef] = []
var _site_heights: PackedFloat32Array = PackedFloat32Array()
var _road_points: Array[PackedVector2Array] = []
var _road_half_widths: PackedFloat32Array = PackedFloat32Array()


func _init(def: WorldDef) -> void:
	world_def = def
	_chunk_size = def.chunk_size
	for i in range(def.biomes.size()):
		var biome: BiomeDef = def.biomes[i]
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = def.seed + i * 7919
		noise.frequency = biome.noise_frequency
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4
		_noises.append(noise)
		for road: RoadDef in biome.roads:
			_road_points.append(road.points)
			_road_half_widths.append(road.width * 0.5)
		for site: SiteDef in biome.sites:
			_sites.append(site)
	for site in _sites:
		var h := _apply_roads(site.position.x, site.position.y, _natural_height(site.position.x, site.position.y))
		_site_heights.append(h)


func height_at(x: float, z: float) -> float:
	var h := _natural_height(x, z)
	h = _apply_roads(x, z, h)
	return _apply_sites(x, z, h)


## null = mer.
func biome_at(x: float, z: float) -> BiomeDef:
	var cx := int(floor(x / _chunk_size))
	var cz := int(floor(z / _chunk_size))
	for biome: BiomeDef in world_def.biomes:
		if biome.chunk_rect.has_point(Vector2i(cx, cz)):
			return biome
	return null


## Distance (m) à l'axe de la route la plus proche ; FAR s'il n'y a aucune route.
func road_distance(x: float, z: float) -> float:
	var best := FAR
	var p := Vector2(x, z)
	for pts in _road_points:
		best = minf(best, _polyline_distance(p, pts))
	return best


## Distance (m) au bord de la route la plus proche (négative sur la chaussée) ; FAR s'il n'y a aucune route.
func road_edge_distance(x: float, z: float) -> float:
	var best := FAR
	var p := Vector2(x, z)
	for i in range(_road_points.size()):
		best = minf(best, _polyline_distance(p, _road_points[i]) - _road_half_widths[i])
	return best


## Distance (m) au bord de la zone aplanie du site le plus proche (négative à l'intérieur) ; FAR sans site.
func site_edge_distance(x: float, z: float) -> float:
	var best := FAR
	for site in _sites:
		best = minf(best, Vector2(x, z).distance_to(site.position) - site.flatten_radius)
	return best


## Hauteurs row-major (index = j * resolution + i, i selon x, j selon z) des resolution² sommets du chunk,
## sommets aux bords du chunk inclus (le chunk voisin partage ses sommets de bord).
func build_chunk_heights(cx: int, cz: int, resolution: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if resolution < 2:
		push_error("WorldGen.build_chunk_heights : résolution invalide (%d)" % resolution)
		return out
	out.resize(resolution * resolution)
	var step := _chunk_size / float(resolution - 1)
	var ox := cx * _chunk_size
	var oz := cz * _chunk_size
	for j in range(resolution):
		for i in range(resolution):
			out[j * resolution + i] = height_at(ox + i * step, oz + j * step)
	return out


# --- Interne ---------------------------------------------------------------------------------------

# Bruit des biomes fondus entre eux ; la mer prend le complément.
func _natural_height(x: float, z: float) -> float:
	var total := 0.0
	var h := 0.0
	for i in range(world_def.biomes.size()):
		var biome: BiomeDef = world_def.biomes[i]
		var w := smoothstep(-BIOME_BLEND, BIOME_BLEND, _inside_distance(biome, x, z))
		if w <= 0.0:
			continue
		h += w * (biome.base_height + _noises[i].get_noise_2d(x, z) * biome.height_scale * HEIGHT_AMPLITUDE)
		total += w
	if total > 1.0:
		return h / total
	return h + (1.0 - total) * (world_def.sea_level - SEA_DEPTH)


# Distance signée au bord de l'emprise du biome (positive à l'intérieur).
func _inside_distance(biome: BiomeDef, x: float, z: float) -> float:
	var r := biome.chunk_rect
	var x0 := r.position.x * _chunk_size
	var x1 := r.end.x * _chunk_size
	var z0 := r.position.y * _chunk_size
	var z1 := r.end.y * _chunk_size
	return minf(minf(x - x0, x1 - x), minf(z - z0, z1 - z))


func _apply_roads(x: float, z: float, h: float) -> float:
	if _road_points.is_empty():
		return h
	var edge := road_edge_distance(x, z)
	var w := 1.0 - smoothstep(0.0, ROAD_BLEND, edge)
	if w <= 0.0:
		return h
	var biome := biome_at(x, z)
	if biome == null:
		return h
	return lerpf(h, biome.base_height + (h - biome.base_height) * ROAD_RELIEF, w)


func _apply_sites(x: float, z: float, h: float) -> float:
	for i in range(_sites.size()):
		var site := _sites[i]
		var d := Vector2(x, z).distance_to(site.position)
		var w := 1.0 - smoothstep(site.flatten_radius, site.flatten_radius + FLATTEN_BLEND, d)
		if w > 0.0:
			h = lerpf(h, _site_heights[i], w)
	return h


func _polyline_distance(p: Vector2, pts: PackedVector2Array) -> float:
	if pts.size() == 0:
		return FAR
	if pts.size() == 1:
		return p.distance_to(pts[0])
	var best := FAR
	for i in range(pts.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best
