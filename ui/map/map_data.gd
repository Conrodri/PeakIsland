# Rôle : image de la carte de l'île, calculée depuis WorldDef / WorldGen (relief ombré, courbes de niveau, mer, lacs,
# routes, emprise des villes), liste des lieux (sites) et conversions monde ↔ image — mini-carte et grande carte.
# Aucune entité (ni joueur, ni monstre) : seulement les données du monde. Aucune dépendance réseau.
# Exécution : client. build() est pur, appelable dans WorkerThreadPool, et calcule par lignes en parallèle (group task) ; get_texture() sur le fil principal.
class_name MapData
extends RefCounted

const METERS_PER_PIXEL := 2.0
const MARGIN_M := 96.0               # mer montrée autour de l'emprise des biomes
const SEA_DEPTH_SHADE := 12.0        # m sous la mer pour atteindre la couleur du large
const SAND_MAX_ABOVE_SEA := 1.2      # m au-dessus de la mer : plage
const CONTOUR_STEP := 6.0            # m entre deux courbes de niveau
const RELIEF_LIGHTEN_PER_M := 0.012  # éclaircissement par mètre d'altitude (teinte hypsométrique)
const RELIEF_LIGHTEN_MAX := 0.35
const HILLSHADE := 0.6               # force de l'ombrage du relief (lumière du nord-ouest)
const RELIEF_EXAGGERATION := 4.0     # pentes exagérées pour l'ombrage : le relief de l'île est doux (±7 m)
const TOWN_FOOTPRINT := 0.6          # part de flatten_radius peinte comme emprise de ville

# Mer peu profonde (water_color), lacs (lake_water_color), sable, sol et route viennent de BiomeDef, fondus entre biomes
# comme le terrain ; ici seulement le large et la ville.
const COLOR_SEA_DEEP := Color(0.11, 0.27, 0.42)
const COLOR_TOWN := Color(0.82, 0.7, 0.54)
const COLOR_TOWN_EDGE := Color(0.46, 0.34, 0.24)

## Emprise couverte par l'image, en (x, z) monde.
var world_rect: Rect2
var meters_per_pixel: float = METERS_PER_PIXEL
var image: Image
## Lieux de WorldDef, dans l'ordre des données : {id: StringName, name: String, pos: Vector2, is_town: bool, radius: float}.
var places: Array[Dictionary] = []

var _texture: ImageTexture
# État de calcul de _build (libéré à la fin) : partagé en lecture par les tâches de lignes.
var _gen: WorldGen
var _def: WorldDef
var _w: int = 0
var _h: int = 0
var _light: Vector3
var _heights: PackedFloat32Array = PackedFloat32Array()
var _rows: Array = []

static var _cache_def: WorldDef
static var _cache: MapData


## Calcule la carte de def (un pixel = mpp mètres). null (avec erreur) si def est nul ou mpp invalide.
static func build(def: WorldDef, mpp: float = METERS_PER_PIXEL) -> MapData:
	if def == null:
		push_error("MapData.build : WorldDef nul")
		return null
	if mpp <= 0.0:
		push_error("MapData.build : mètres par pixel invalide (%f)" % mpp)
		return null
	var data := MapData.new()
	data._build(def, mpp)
	return data


## Carte déjà calculée pour ce WorldDef (même instance), null sinon.
static func cached(def: WorldDef) -> MapData:
	return _cache if def != null and def == _cache_def else null


## Retient la carte de def (une seule à la fois : le monde ne change pas en cours de partie).
static func store_cache(def: WorldDef, data: MapData) -> void:
	_cache_def = def
	_cache = data


func get_size() -> Vector2i:
	return Vector2i(image.get_width(), image.get_height())


## Texture de l'image, créée au premier appel (fil principal).
func get_texture() -> ImageTexture:
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	return _texture


## (x, z) monde → pixel de l'image (non borné ; centre du pixel i à i + 0,5).
func world_to_pixel(p: Vector2) -> Vector2:
	return (p - world_rect.position) / meters_per_pixel


func pixel_to_world(px: Vector2) -> Vector2:
	return world_rect.position + px * meters_per_pixel


## Lieu dont la zone aplanie contient (x, z) — le plus proche si plusieurs ; {} si aucun.
func place_at(p: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for place in places:
		var d := p.distance_to(place["pos"])
		if d <= float(place["radius"]) and d < best_d:
			best = place
			best_d = d
	return best


# --- Interne -------------------------------------------------------------------------------------

func _build(def: WorldDef, mpp: float) -> void:
	meters_per_pixel = mpp
	var bounds := Rect2()
	var first := true
	for biome: BiomeDef in def.biomes:
		if biome == null:
			continue
		var r := Rect2(Vector2(biome.chunk_rect.position) * def.chunk_size, Vector2(biome.chunk_rect.size) * def.chunk_size)
		bounds = r if first else bounds.merge(r)
		first = false
		for site: SiteDef in biome.sites:
			if site == null:
				continue
			places.append({"id": site.id, "name": site.display_name, "pos": site.position, "is_town": site.is_town,
				"radius": site.flatten_radius})
	world_rect = bounds.grow(MARGIN_M)
	var w := maxi(1, ceili(world_rect.size.x / mpp))
	var h := maxi(1, ceili(world_rect.size.y / mpp))
	var gen := WorldGen.new(def)
	_gen = gen
	_def = def
	_w = w
	_h = h
	# Deux étages parallèles par lignes (WorldGen est en lecture seule après _init) : hauteurs, puis couleurs ; chaque
	# ligne écrit sa propre case, donc aucun partage en écriture. Le résultat est identique à un calcul séquentiel.
	_rows.resize(h)
	_run_rows(_height_row)
	_heights.resize(w * h)
	for j in range(h):
		var row: PackedFloat32Array = _rows[j]
		for i in range(w):
			_heights[j * w + i] = row[i]
	_light = Vector3(-1.0, 1.4, -1.0).normalized()
	_run_rows(_color_row)
	var bytes := PackedByteArray()
	for j in range(h):
		bytes.append_array(_rows[j] as PackedByteArray)
	image = Image.create_from_data(w, h, false, Image.FORMAT_RGB8, bytes)
	_rows.clear()
	_heights.clear()
	_gen = null
	_def = null


## Exécute fn(j) pour chaque ligne j, en parallèle (WorkerThreadPool).
func _run_rows(fn: Callable) -> void:
	var group := WorkerThreadPool.add_group_task(fn, _h, -1, true, "map_rows")
	WorkerThreadPool.wait_for_group_task_completion(group)


func _height_row(j: int) -> void:
	var row := PackedFloat32Array()
	row.resize(_w)
	for i in range(_w):
		var p := pixel_to_world(Vector2(i + 0.5, j + 0.5))
		row[i] = _gen.height_at(p.x, p.y)
	_rows[j] = row


## Octets RGB8 d'une ligne d'image (même conversion couleur → octets que Image.set_pixel).
func _color_row(j: int) -> void:
	var line := Image.create_empty(_w, 1, false, Image.FORMAT_RGB8)
	var flat_light := _light.y
	for i in range(_w):
		var p := pixel_to_world(Vector2(i + 0.5, j + 0.5))
		var hv := _heights[j * _w + i]
		line.set_pixel(i, 0, _pixel_color(_def, _gen, p, hv, _heights, _w, _h, i, j, _light, flat_light))
	_rows[j] = line.get_data()


func _pixel_color(def: WorldDef, gen: WorldGen, p: Vector2, hv: float, heights: PackedFloat32Array, w: int, h: int,
		i: int, j: int, light: Vector3, flat_light: float) -> Color:
	var sea := def.sea_level
	# Couleurs du biome local, fondues entre biomes comme le terrain (WorldGen.biome_weights) ; en mer, les plus proches.
	var weights := gen.biome_weights(p.x, p.y)
	if gen.lake_at(p.x, p.y) != null:
		return _opaque(gen.blend_color(weights, &"lake_water_color"))   # eau douce : distincte de la mer
	if hv < sea:
		var water := _opaque(gen.blend_color(weights, &"water_color"))
		return water.lerp(COLOR_SEA_DEEP, clampf((sea - hv) / SEA_DEPTH_SHADE, 0.0, 1.0))
	for place in places:
		if not place["is_town"]:
			continue
		var d := p.distance_to(place["pos"])
		var r := float(place["radius"]) * TOWN_FOOTPRINT
		if d <= r:
			return COLOR_TOWN_EDGE if d > r - meters_per_pixel else COLOR_TOWN
	if gen.road_edge_distance(p.x, p.y) < meters_per_pixel * 0.35:
		return _opaque(gen.blend_color(weights, &"road_color"))
	var c := gen.blend_color(weights, &"sand_color" if hv < sea + SAND_MAX_ABOVE_SEA else &"ground_color")
	c = c.lightened(clampf((hv - sea) * RELIEF_LIGHTEN_PER_M, 0.0, RELIEF_LIGHTEN_MAX))
	# Ombrage : normale du champ de hauteurs par différences centrées, lumière du nord-ouest.
	var hl := heights[j * w + maxi(i - 1, 0)]
	var hr := heights[j * w + mini(i + 1, w - 1)]
	var hu := heights[maxi(j - 1, 0) * w + i]
	var hd := heights[mini(j + 1, h - 1) * w + i]
	var k := RELIEF_EXAGGERATION / (2.0 * meters_per_pixel)
	var n := Vector3(-(hr - hl) * k, 1.0, -(hd - hu) * k).normalized()
	var shade := clampf(n.dot(light) / flat_light, 0.4, 1.4)
	c = c * lerpf(1.0, shade, HILLSHADE)
	# Courbe de niveau : un voisin (droite ou bas) dans une autre tranche d'altitude.
	var band := floorf(hv / CONTOUR_STEP)
	if floorf(hr / CONTOUR_STEP) != band or floorf(hd / CONTOUR_STEP) != band:
		c = c.darkened(0.12)
	return _opaque(c)


static func _opaque(c: Color) -> Color:
	c.a = 1.0
	return c
