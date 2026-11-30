# Rôle : générateur de terrain pur et déterministe, sans nœud ; source unique des hauteurs — ARCHI §15.
# Exécution : les deux (appelable depuis WorkerThreadPool : lecture seule après _init).
# Hauteur = bruit du biome (fondu aux frontières, mer en dehors), adouci le long des routes (vers la base_height
# fondue des biomes : pas de marche à une frontière), puis aplani vers la hauteur du centre dans flatten_radius de
# chaque site, puis creusé par les lacs des sites (SiteDef.lakes : rive en ellipse, pente sur shore_width, fond plat
# à depth sous le sol aplani).
# Style local (couleurs, base_height des routes) : biome_weights + blend_color / blend_base_height, fondus sur
# ±BIOME_BLEND autour de chaque frontière, et pris sur les biomes les plus proches en mer (T22).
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
var _lakes: Array[LakeDef] = []
var _lake_centres: PackedVector2Array = PackedVector2Array()

static var _defaults: BiomeDef


func _init(def: WorldDef) -> void:
	world_def = def
	_chunk_size = def.chunk_size
	_default_biome()   # créé ici (fil principal en général), jamais en concurrence dans WorkerThreadPool
	for i in range(def.biomes.size()):
		var biome: BiomeDef = def.biomes[i]
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = def.seed + hash(biome.id)
		noise.frequency = biome.noise_frequency
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4
		_noises.append(noise)
		for road: RoadDef in biome.roads:
			_road_points.append(road.points)
			_road_half_widths.append(road.width * 0.5)
		for site: SiteDef in biome.sites:
			_sites.append(site)
			for lake: LakeDef in site.lakes:
				if lake == null or lake.radii.x <= 0.0 or lake.radii.y <= 0.0:
					push_error("WorldGen : lac invalide dans le site '%s' (nul ou demi-axe ≤ 0), ignoré" % site.id)
					continue
				_lakes.append(lake)
				_lake_centres.append(site.position + lake.offset)
	for site in _sites:
		var h := _apply_roads(site.position.x, site.position.y, _natural_height(site.position.x, site.position.y))
		_site_heights.append(h)


func height_at(x: float, z: float) -> float:
	var h := _natural_height(x, z)
	h = _apply_roads(x, z, h)
	return _apply_sites(x, z, h) - lake_depth_at(x, z)


## Profondeur (m, ≥ 0) creusée par les lacs en (x, z) sous le sol aplani ; 0 hors de tout lac.
func lake_depth_at(x: float, z: float) -> float:
	var best := 0.0
	for i in range(_lakes.size()):
		var lake := _lakes[i]
		var inside := -_lake_edge(i, x, z)
		if inside <= 0.0:
			continue
		best = maxf(best, lake.depth * smoothstep(0.0, maxf(lake.shore_width, 0.001), inside))
	return best


## Distance (m) à la rive du lac le plus proche (négative dans le lac) ; FAR sans lac.
func lake_edge_distance(x: float, z: float) -> float:
	var best := FAR
	for i in range(_lakes.size()):
		best = minf(best, _lake_edge(i, x, z))
	return best


## Plage autour des lacs : 1 jusqu'à beach_width de la rive (dedans compris), puis fondu sur fade m ; 0 au-delà.
func lake_beach_weight(x: float, z: float, fade: float) -> float:
	var best := 0.0
	for i in range(_lakes.size()):
		var d := _lake_edge(i, x, z)
		var w := _lakes[i].beach_width
		best = maxf(best, 1.0 - smoothstep(w, w + maxf(fade, 0.001), d))
	return best


## Lac (LakeDef) qui contient (x, z), null sinon.
func lake_at(x: float, z: float) -> LakeDef:
	for i in range(_lakes.size()):
		if _lake_edge(i, x, z) < 0.0:
			return _lakes[i]
	return null


## Poids des biomes en (x, z), alignés sur world_def.biomes, de somme 1 (vide si le monde n'a aucun biome).
## Continus partout : fondu sur ±BIOME_BLEND autour de chaque frontière ; en mer, les biomes les plus proches
## (même fondu entre eux). 1 pour un seul biome à plus de BIOME_BLEND de tout autre. Pur, déterministe.
func biome_weights(x: float, z: float) -> PackedFloat32Array:
	var n := world_def.biomes.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var best := -FAR
	for i in range(n):
		var biome: BiomeDef = world_def.biomes[i]
		if biome != null:
			out[i] = _inside_distance(biome, x, z)
			best = maxf(best, out[i])
	var total := 0.0
	for i in range(n):
		if world_def.biomes[i] == null:
			out[i] = 0.0
			continue
		# Le biome le plus « intérieur » vaut 1 ; un autre biome pèse s'il est à moins de 2 × BIOME_BLEND derrière lui.
		out[i] = smoothstep(-BIOME_BLEND, BIOME_BLEND, out[i] - best + BIOME_BLEND)
		total += out[i]
	if total > 0.0:
		for i in range(n):
			out[i] /= total
	return out


## Couleur field de BiomeDef (sand_color, water_color…) mélangée selon weights (biome_weights) ;
## valeur par défaut de BiomeDef si aucun poids.
func blend_color(weights: PackedFloat32Array, field: StringName) -> Color:
	var c := Color(0.0, 0.0, 0.0, 0.0)
	var total := 0.0
	for i in range(mini(weights.size(), world_def.biomes.size())):
		var w := weights[i]
		if w <= 0.0:
			continue
		var v: Color = world_def.biomes[i].get(field)
		if w >= 1.0:
			return v
		c += v * w
		total += w
	if total <= 0.0:
		return _default_biome().get(field)
	return c


## base_height des biomes mélangée selon weights ; celle de BiomeDef par défaut si aucun poids.
func blend_base_height(weights: PackedFloat32Array) -> float:
	var h := 0.0
	var total := 0.0
	for i in range(mini(weights.size(), world_def.biomes.size())):
		if weights[i] > 0.0:
			h += weights[i] * world_def.biomes[i].base_height
			total += weights[i]
	return h if total > 0.0 else _default_biome().base_height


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


# Réglages par défaut de BiomeDef (monde sans biome) : créés une fois, en lecture seule ensuite.
static func _default_biome() -> BiomeDef:
	if _defaults == null:
		_defaults = BiomeDef.new()
	return _defaults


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
	# Pondéré par la part de terre : en mer, la route ne relève pas le fond (pas de chaussée émergée).
	w *= _land_weight(x, z)
	if w <= 0.0:
		return h
	# Base fondue entre biomes (et non celle du biome sous le point) : continue à travers une frontière.
	var base := blend_base_height(biome_weights(x, z))
	return lerpf(h, base + (h - base) * ROAD_RELIEF, w)


# Part de terre en (x, z) dans [0, 1] : somme des fondus de biome de _natural_height, plafonnée à 1 (le reste est la mer).
func _land_weight(x: float, z: float) -> float:
	var total := 0.0
	for biome: BiomeDef in world_def.biomes:
		total += smoothstep(-BIOME_BLEND, BIOME_BLEND, _inside_distance(biome, x, z))
	return minf(total, 1.0)


func _apply_sites(x: float, z: float, h: float) -> float:
	for i in range(_sites.size()):
		var site := _sites[i]
		var d := Vector2(x, z).distance_to(site.position)
		var w := 1.0 - smoothstep(site.flatten_radius, site.flatten_radius + FLATTEN_BLEND, d)
		if w > 0.0:
			h = lerpf(h, _site_heights[i], w)
	return h


# Distance (m) approchée à la rive elliptique du lac i, mesurée le long du rayon depuis le centre ; négative dedans.
func _lake_edge(i: int, x: float, z: float) -> float:
	var lake := _lakes[i]
	var rel := Vector2(x, z) - _lake_centres[i]
	var q := Vector2(rel.x / lake.radii.x, rel.y / lake.radii.y).length()
	if q < 0.000001:
		return -minf(lake.radii.x, lake.radii.y)
	var r := rel.length()
	return r - r / q


func _polyline_distance(p: Vector2, pts: PackedVector2Array) -> float:
	if pts.size() == 0:
		return FAR
	if pts.size() == 1:
		return p.distance_to(pts[0])
	var best := FAR
	for i in range(pts.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best
