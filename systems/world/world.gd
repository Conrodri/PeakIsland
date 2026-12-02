# Rôle : racine du monde (terrain par chunks, sites, joueurs, entités) et requêtes spatiales — ARCHI §15.
# Exécution : les deux (terrain et sites générés à l'identique sur chaque pair).
# Construit WorldGen depuis Db.world(), configure ChunkStreamer, le plan d'eau, le brouillard, le cycle jour/nuit et la
# météo (§15.1 : Weather module soleil, ambiante, brouillard et vent ; WeatherFx — ciel, pluie, éclairs — avec affichage).
# Réglages lus (Settings, à l'activation et à chaud — value_changed) : shadows (ombre du soleil et sa portée), ssao,
# view_distance (rayons du ChunkStreamer, donc brouillard et plafond de visibilité des sites et des décors). Défauts de
# Settings = rendu d'origine (aussi sans affichage).
# Chaque image : un seul calcul de météo, sans allocation (Weather.sample_into) ; soleil, ambiante et brouillard suivis
# en continu ; globaux de vent poussés seulement s'ils changent. Le ciel (WeatherFx) ne pousse ses uniforms qu'au-delà
# d'un seuil (voir weather_fx.gd).
class_name World
extends Node3D

const SUN_YAW_DEG := -35.0
const SUN_MIN_ELEVATION_DEG := 14.0     # la « lune » de nuit ne descend jamais sous cet angle
const SUN_ENERGY_DAY := 1.25
const SUN_ENERGY_NIGHT := 0.4           # clair de lune : ombres et volumes encore lisibles
const SUN_COLOR_DAY := Color(1.0, 0.95, 0.86)
const SUN_COLOR_NIGHT := Color(0.55, 0.66, 1.0)
# Lumière ambiante en couleur fixe (pas le ciel) : ombres lisibles le jour, nuit bleutée sombre mais jamais noire.
const AMBIENT_COLOR_DAY := Color(0.6, 0.66, 0.76)
const AMBIENT_COLOR_NIGHT := Color(0.24, 0.3, 0.48)
const AMBIENT_ENERGY_DAY := 1.0
const AMBIENT_ENERGY_NIGHT := 0.75
const SKY_ENERGY_NIGHT := 0.18
const TWILIGHT_ELEVATION := 0.2         # profondeur (sinus) sous l'horizon où la nuit est complète : ~23 s de crépuscule
# Brouillard de profondeur : net jusqu'à FOG_BEGIN_FRACTION de la distance de vue, puis montée en courbe jusqu'à
# FOG_END_FRACTION (bord des chunks chargés, entièrement masqué). Les repères des villes (moulin, phare, donjon)
# restent lisibles à 200 m. La couleur vient du ciel (perspective aérienne) : elle suit le jour et la nuit.
const FOG_BEGIN_FRACTION := 0.45
const FOG_END_FRACTION := 0.98
const FOG_CURVE := 2.6
const FOG_AERIAL := 0.85
# Ombres du soleil par niveau de réglage « shadows » (0 = coupées) : portée (m) ; le niveau 3 = rendu d'origine.
const SHADOW_MAX_DISTANCE: Array[float] = [100.0, 60.0, 80.0, 100.0]
# SSAO : scène extérieure, rayon large et effet modéré (ne ternit pas la lumière du jour ni la nuit bleutée).
const SSAO_RADIUS := 1.5
const SSAO_INTENSITY := 1.5
# Plus grande distance de vue permise (chunks, = dernier choix de « view_distance » dans Settings) : le plan d'eau est
# bâti pour elle une fois pour toutes, la mer reste complète quand la distance augmente en jeu.
const MAX_VIEW_CHUNKS := 6
const SEABED_DROP := 0.1                # m sous le fond plat des chunks
const SEA_FAR_MARGIN := 6000.0          # m de mer au-delà de l'emprise : plus loin que la portée de la caméra
const WATER_CELL := 32.0                # m entre deux sommets du plan d'eau (couleur par biome, fondue)
const FOG_COLOR := Color(0.66, 0.76, 0.88)
const FOG_COLOR_NIGHT := Color(0.12, 0.15, 0.25)  # brouillard de nuit : sans lui, une bande claire barre l'horizon
const FOG_STORM_DARKEN := 0.35                     # part assombrie du brouillard au gris maximal (orage)
const WEATHER_FX_PATH := "res://systems/weather/fx/weather_fx.tscn"
# Plafond de visibilité des sites et des décors (ChunkStreamer.visibility_cap) : au-delà du brouillard plein, même par
# le temps le plus clair (fog_distance max), hystérésis comprise ; jamais sous VISIBILITY_CAP_MIN (repères lisibles à
# 200 m). Rien de ce qu'il efface n'était visible : seulement moins d'objets à dessiner aux vues 3 à 5.
const VISIBILITY_CAP_MIN := 250.0
const WIND_EPS := 0.001                 # écart sous lequel les globaux de vent ne sont pas repoussés
# Sonde d'obstacle solide (solid_at) : cylindre posé au-dessus du sol, du genou à la tête.
const SOLID_PROBE_LIFT_M := 0.3
const SOLID_PROBE_HEIGHT_M := 1.5
const SOLID_PROBE_MAX_HITS := 8

var _def: WorldDef
var _gen: WorldGen
var _streamer: ChunkStreamer
var _env: Environment
var _sun: DirectionalLight3D
var _water: MeshInstance3D
var _fog_begin: float = 0.0             # distances de brouillard sans météo (_setup_fog)
var _fog_end: float = 0.0
var _weather: WeatherSample = WeatherSample.new()   # échantillon courant, mis à jour sur place à chaque image
var _mix: WeatherStateDef = WeatherStateDef.new()   # réglages fondus courants (réutilisés, voir Weather.sample_into)
var _weather_fx: WeatherFx
var _wind_set: bool = false             # globaux de vent modifiés : remis aux valeurs du projet en sortie
var _wind_dir_sent := Vector2.INF       # derniers globaux de vent poussés
var _wind_strength_sent: float = INF


func _ready() -> void:
	_def = Db.world()
	if _def == null:
		push_error("World : définition du monde introuvable, terrain non généré")
		return
	_gen = WorldGen.new(_def)
	_streamer = get_node_or_null("ChunkStreamer") as ChunkStreamer
	var chunks_root := get_node_or_null("Chunks")
	var sites_root := get_node_or_null("Sites")
	if _streamer == null or chunks_root == null or sites_root == null:
		push_error("World : arbre de world.tscn incomplet (ChunkStreamer, Chunks ou Sites manquant)")
		return
	_apply_view_distance(false)
	_streamer.setup(_def, _gen, chunks_root, sites_root)
	_sun = get_node_or_null("Sun") as DirectionalLight3D
	var we := get_node_or_null("Environment") as WorldEnvironment
	if we != null and we.environment != null:
		_env = we.environment
		_setup_fog()
	_apply_shadows()
	_apply_ssao()
	_build_water()
	Settings.value_changed.connect(_on_setting_changed)
	_setup_weather_fx()
	_update_lighting()


func _exit_tree() -> void:
	if Settings.value_changed.is_connected(_on_setting_changed):
		Settings.value_changed.disconnect(_on_setting_changed)
	if _wind_set:
		_wind_set = false
		for g: String in ["wind_direction", "wind_strength"]:
			var decl: Variant = ProjectSettings.get_setting("shader_globals/" + g, {})
			if decl is Dictionary and (decl as Dictionary).has("value"):
				RenderingServer.global_shader_parameter_set(StringName(g), (decl as Dictionary)["value"])


func _process(_delta: float) -> void:
	if _def != null:
		_update_lighting()


# --- Requêtes spatiales -------------------------------------------------------------------------------

func height_at(x: float, z: float) -> float:
	if _gen == null:
		push_error("World.height_at : monde non initialisé")
		return 0.0
	return _gen.height_at(x, z)


## Distance horizontale au bord du lac le plus proche (négative dans un lac) ; voir WorldGen.lake_edge_distance.
func lake_edge_distance(x: float, z: float) -> float:
	if _gen == null:
		push_error("World.lake_edge_distance : monde non initialisé")
		return INF
	return _gen.lake_edge_distance(x, z)


func snap_to_ground(pos: Vector3) -> Vector3:
	return Vector3(pos.x, height_at(pos.x, pos.z), pos.z)


## Un obstacle solide (décor solide d'un chunk, décor ou bâtiment d'un site : couche WORLD hors sol) occupe-t-il le
## cylindre vertical de ce rayon posé au sol en (pos.x, pos.z), de SOLID_PROBE_LIFT_M à SOLID_PROBE_LIFT_M +
## SOLID_PROBE_HEIGHT_M au-dessus du sol ? Le sol des chunks (HeightMapShape3D) n'est jamais compté. Sans espace
## physique (monde hors de l'arbre) : faux. Sert aux buts d'errance des monstres (§14) et aux vérifications de sol libre.
func solid_at(pos: Vector3, radius: float) -> bool:
	if not is_inside_tree():
		return false
	var shape := CylinderShape3D.new()
	shape.radius = maxf(radius, 0.05)
	shape.height = SOLID_PROBE_HEIGHT_M
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.WORLD
	q.transform = Transform3D(Basis.IDENTITY,
			snap_to_ground(pos) + Vector3(0.0, SOLID_PROBE_LIFT_M + SOLID_PROBE_HEIGHT_M * 0.5, 0.0))
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, SOLID_PROBE_MAX_HITS):
		if not _is_ground_hit(hit):
			return true
	return false


## Contact avec le sol d'un chunk (sa forme « Collision ») plutôt qu'avec un décor solide posé sur le même corps.
func _is_ground_hit(hit: Dictionary) -> bool:
	var chunk := hit.get("collider") as TerrainChunk
	if chunk == null:
		return false
	var owner_node := chunk.shape_owner_get_owner(chunk.shape_find_owner(int(hit.get("shape", -1)))) as Node
	return owner_node != null and owner_node.name == &"Collision"


## Résultat invalide de get_site_position / get_respawn_position (site inconnu) : à tester par is_finite(),
## jamais pris pour une position (§15).
const NO_POSITION := Vector3(INF, INF, INF)


## NO_POSITION + push_error si le site est inconnu.
func get_site_position(site_id: StringName) -> Vector3:
	var site := _find_site(site_id)
	if site == null:
		push_error("World.get_site_position : site inconnu '%s'" % site_id)
		return NO_POSITION
	return Vector3(site.position.x, height_at(site.position.x, site.position.y), site.position.y)


## kind = &"tavern" | &"cemetery" ; calculé depuis SiteDef, site chargé ou non. Hauteur = sol + offset.y.
## Site inconnu : NO_POSITION + push_error.
func get_respawn_position(site_id: StringName, kind: StringName) -> Vector3:
	var site := _find_site(site_id)
	if site == null:
		push_error("World.get_respawn_position : site inconnu '%s'" % site_id)
		return NO_POSITION
	var offset: Vector3
	if kind == &"tavern":
		offset = site.tavern_offset
	elif kind == &"cemetery":
		offset = site.cemetery_offset
	else:
		push_error("World.get_respawn_position : type inconnu '%s' (site '%s')" % [kind, site_id])
		return get_site_position(site_id)
	var x := site.position.x + offset.x
	var z := site.position.y + offset.z
	return Vector3(x, height_at(x, z) + offset.y, z)


## Site dont la zone aplanie (flatten_radius) contient pos ; le plus proche si plusieurs ; &"" si aucun.
func site_at(pos: Vector3) -> StringName:
	if _def == null:
		return &""
	var best := &""
	var best_d := INF
	for site in _def.all_sites():
		var d := Vector2(pos.x, pos.z).distance_to(site.position)
		if d <= site.flatten_radius and d < best_d:
			best = site.id
			best_d = d
	return best


## AreaTag contenant pos (le plus petit rayon), &"" si aucun. Test de distance horizontale.
func area_at(pos: Vector3) -> StringName:
	if not is_inside_tree():
		return &""
	var best := &""
	var best_radius := INF
	for node in get_tree().get_nodes_in_group(AreaTag.GROUP):
		var tag := node as AreaTag
		if tag == null or tag.area_id == &"":
			continue
		var c := tag.global_position
		if Vector2(pos.x, pos.z).distance_to(Vector2(c.x, c.z)) <= tag.radius and tag.radius < best_radius:
			best = tag.area_id
			best_radius = tag.radius
	return best


func is_loaded_at(pos: Vector3) -> bool:
	return _streamer != null and _streamer.is_loaded_at(pos)


func get_streamer() -> ChunkStreamer:
	return _streamer


# --- Interne ---------------------------------------------------------------------------------------------

func _find_site(site_id: StringName) -> SiteDef:
	if _def == null:
		return null
	return _def.find_site(site_id)


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	match key:
		&"shadows":
			_apply_shadows()
		&"ssao":
			_apply_ssao()
		&"view_distance":
			_apply_view_distance(true)


func _apply_shadows() -> void:
	if _sun == null:
		return
	var level: int = Settings.get_value(&"shadows")
	_sun.shadow_enabled = level > 0
	_sun.directional_shadow_max_distance = SHADOW_MAX_DISTANCE[level]


func _apply_ssao() -> void:
	if _env == null:
		return
	_env.ssao_enabled = Settings.get_value(&"ssao")
	_env.ssao_radius = SSAO_RADIUS
	_env.ssao_intensity = SSAO_INTENSITY


## Rayons de chargement / libération du ChunkStreamer d'après « view_distance » ; à chaud, le brouillard suit et le
## streamer charge ou libère les chunks à sa prochaine mise à jour (périodique). Le plafond de visibilité suit
## (réappliqué aussi à ce qui est déjà chargé).
func _apply_view_distance(live: bool) -> void:
	var chunks: int = Settings.get_value(&"view_distance")
	_streamer.load_radius_chunks = chunks
	_streamer.unload_radius_chunks = chunks + 1
	_streamer.visibility_cap = visibility_cap()
	if live and _env != null:
		_setup_fog()


## Plafond (m) de la plage de visibilité des sites et des décors : le brouillard est plein au-delà (même au facteur de
## brouillard le plus lointain de la météo), marge d'hystérésis comprise ; au moins VISIBILITY_CAP_MIN.
func visibility_cap() -> float:
	var fog_k := 1.0
	if _def != null and _def.weather != null:
		for st: WeatherStateDef in _def.weather.states():
			if st != null:
				fog_k = maxf(fog_k, clampf(st.fog_distance, 0.05, 2.0))
	var fog_full := get_view_distance() * FOG_END_FRACTION * fog_k
	return maxf(fog_full / (1.0 - ChunkStreamer.VISIBILITY_MARGIN), VISIBILITY_CAP_MIN)


func _setup_fog() -> void:
	var view := get_view_distance()
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_density = 1.0
	_fog_begin = view * FOG_BEGIN_FRACTION
	_fog_end = view * FOG_END_FRACTION
	_env.fog_depth_begin = _fog_begin
	_env.fog_depth_end = _fog_end
	_env.fog_depth_curve = FOG_CURVE
	_env.fog_aerial_perspective = FOG_AERIAL
	_env.fog_sky_affect = 0.0
	_env.fog_light_color = FOG_COLOR


## Distance de vue (m) : rayon des chunks chargés autour du joueur local.
func get_view_distance() -> float:
	if _streamer == null or _def == null:
		return 0.0
	return _streamer.load_radius_chunks * _def.chunk_size


## Part (0..1) du brouillard à la distance d (m), selon les réglages appliqués à l'environnement (météo comprise).
func fog_amount_at(d: float) -> float:
	if _env == null or not _env.fog_enabled:
		return 0.0
	# Même formule que le shader de scène de Godot (brouillard de profondeur).
	var z := smoothstep(_env.fog_depth_begin, _env.fog_depth_end, d)
	return pow(z, _env.fog_depth_curve) * _env.fog_density


# Plan d'eau au niveau de la mer, couvrant l'emprise des biomes plus la zone chargeable autour. Grille de
# WATER_CELL m dont chaque sommet prend le water_color du biome local, fondu entre biomes (WorldGen.biome_weights) :
# chaque biome a sa mer, sans couture.
func _build_water() -> void:
	var bounds := Rect2()
	var first := true
	for biome: BiomeDef in _def.biomes:
		if biome == null:
			continue
		var r := Rect2(Vector2(biome.chunk_rect.position) * _def.chunk_size, Vector2(biome.chunk_rect.size) * _def.chunk_size)
		bounds = r if first else bounds.merge(r)
		first = false
	bounds = bounds.grow((MAX_VIEW_CHUNKS + 2) * _def.chunk_size)
	_water = _add_grid(bounds, &"water_color", "Water", _def.sea_level, true)
	# Fond marin lointain : les chunks ne couvrent que les biomes (+ marge) ; au-delà, sans fond, l'eau translucide
	# se mélangerait au ciel et une ligne nette apparaîtrait à la limite des chunks. Légèrement sous le fond plat des
	# chunks (pas de z-fighting), même couleur (sable, comme le fond des chunks).
	_add_grid(bounds, &"sand_color", "Seabed", _def.sea_level - WorldGen.SEA_DEPTH - SEABED_DROP, false)


# Abscisses d'un axe : [début - marge, début, pas WATER_CELL…, fin, fin + marge].
func _grid_axis(start: float, size: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([start - SEA_FAR_MARGIN])
	var n := maxi(1, ceili(size / WATER_CELL))
	for i in range(n + 1):
		out.append(start + minf(i * WATER_CELL, size))
	out.append(start + size + SEA_FAR_MARGIN)
	return out


## Emprise (m) du plan d'eau et du fond marin lointain.
func sea_bounds() -> Rect2:
	var w := get_node_or_null("Water") as MeshInstance3D
	if w == null:
		return Rect2()
	var aabb := w.mesh.get_aabb()
	return Rect2(Vector2(aabb.position.x, aabb.position.z), Vector2(aabb.size.x, aabb.size.z))   # marge lointaine comprise


# Grille de WATER_CELL m, couleur par sommet = propriété de BiomeDef fondue entre biomes (sans couture).
func _add_grid(bounds: Rect2, color_prop: StringName, node_name: String, y: float, translucent: bool) -> MeshInstance3D:
	# Coordonnées de la grille : pas WATER_CELL dans l'emprise, puis un seul pas géant jusqu'à SEA_FAR_MARGIN de
	# l'emprise (au-delà de la portée de la caméra) : la mer atteint l'horizon pour 4 sommets de plus par axe.
	var xs := _grid_axis(bounds.position.x, bounds.size.x)
	var zs := _grid_axis(bounds.position.y, bounds.size.y)
	var nx := xs.size() - 1
	var nz := zs.size() - 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for j in range(nz + 1):
		for i in range(nx + 1):
			vertices.append(Vector3(xs[i], 0.0, zs[j]))
			normals.append(Vector3.UP)
			colors.append(_gen.blend_color(_gen.biome_weights(xs[i], zs[j]), color_prop))
	var indices := PackedInt32Array()
	for j in range(nz):
		for i in range(nx):
			var a := j * (nx + 1) + i
			var c := a + nx + 1
			indices.append_array([a, a + 1, c, a + 1, c + 1, c])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true   # couleurs saisies en sRGB
	if translucent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.15
	else:
		mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, y, 0.0)
	add_child(mi)
	return mi


## Couleur (sRGB, alpha compris) du plan d'eau de la mer en (x, z) : water_color du biome local, fondu entre biomes.
func water_color_at(x: float, z: float) -> Color:
	if _gen == null:
		push_error("World.water_color_at : monde non initialisé")
		return Color()
	return _gen.blend_color(_gen.biome_weights(x, z), &"water_color")


# Jour = [0, 1 - night_fraction) du cycle (lever du soleil à 0), nuit = le reste. Puis la météo (§15.1) module le
# résultat : soleil plus faible et ombres adoucies sous les nuages, ambiante plus grise, brouillard plus proche, vent.
func _update_lighting() -> void:
	var t := fposmod(Game.time_of_day(), 1.0)
	var day_part := 1.0 - _def.night_fraction
	var elevation: float
	if t < day_part and day_part > 0.0:
		var a := t / day_part * PI
		elevation = sin(a)
	else:
		var night_part := maxf(_def.night_fraction, 0.0001)
		elevation = -sin((t - day_part) / night_part * PI)
	# Crépuscule et aube pris sur la NUIT : tant que l'horloge (et l'indicateur du HUD) dit « jour », la lumière est
	# celle du jour. Avant G2, l'aube était prise sur le jour : une partie neuve (horloge à 0 = lever) commençait dans
	# le noir sous un indicateur « Jour ».
	var day_amount := smoothstep(-TWILIGHT_ELEVATION, 0.0, elevation)
	# Un seul calcul, sur place ; mix null : pas de météo, aucune modulation.
	var mix: WeatherStateDef = _mix if Weather.sample_into(_weather, _mix, _def.weather, _def.seed, Game.server_time(), day_amount) else null
	var min_elev := deg_to_rad(SUN_MIN_ELEVATION_DEG)
	var angle := maxf(asin(clampf(absf(elevation), 0.0, 1.0)), min_elev)
	if _sun != null:
		_sun.basis = Basis(Vector3.UP, deg_to_rad(SUN_YAW_DEG)) * Basis(Vector3.RIGHT, -angle)
		_sun.light_energy = lerpf(SUN_ENERGY_NIGHT, SUN_ENERGY_DAY, day_amount) * (mix.sun_energy if mix != null else 1.0)
		_sun.light_color = SUN_COLOR_NIGHT.lerp(SUN_COLOR_DAY, day_amount)
		_sun.shadow_opacity = clampf(mix.shadow_opacity, 0.0, 1.0) if mix != null else 1.0
	if _env != null:
		var grey := clampf(mix.ambient_grey, 0.0, 1.0) if mix != null else 0.0
		_env.ambient_light_color = _greyed(AMBIENT_COLOR_NIGHT.lerp(AMBIENT_COLOR_DAY, day_amount), grey)
		_env.ambient_light_energy = lerpf(AMBIENT_ENERGY_NIGHT, AMBIENT_ENERGY_DAY, day_amount) * (mix.ambient_energy if mix != null else 1.0)
		var bg := lerpf(SKY_ENERGY_NIGHT, 1.0, day_amount)
		if not is_equal_approx(_env.background_energy_multiplier, bg):
			_env.background_energy_multiplier = bg
		if _fog_end > 0.0:
			var fog_k := clampf(mix.fog_distance, 0.05, 2.0) if mix != null else 1.0
			_env.fog_depth_begin = _fog_begin * fog_k
			_env.fog_depth_end = _fog_end * fog_k
			var fog := _greyed(FOG_COLOR_NIGHT.lerp(FOG_COLOR, day_amount), grey)
			_env.fog_light_color = fog.darkened(FOG_STORM_DARKEN * grey)
	if mix != null and Vfx.has_display():
		var strength := _weather.wind.length()
		if strength > 0.0001:
			var dir := _weather.wind / strength
			if _wind_dir_sent.distance_to(dir) > WIND_EPS:   # INF au départ : toujours poussé la première fois
				RenderingServer.global_shader_parameter_set(&"wind_direction", dir)
				_wind_dir_sent = dir
		if absf(strength - _wind_strength_sent) > WIND_EPS:
			RenderingServer.global_shader_parameter_set(&"wind_strength", strength)
			_wind_strength_sent = strength
		_wind_set = true
	if _weather_fx != null:
		_weather_fx.apply(_weather, get_viewport().get_camera_3d() if is_inside_tree() else null)


## Dernier échantillon de météo appliqué (jamais null ; ensoleillé sans WorldDef.weather) — ARCHI §15.1. Objet
## réutilisé, mis à jour sur place à chaque image : copier les valeurs à garder.
func get_weather() -> WeatherSample:
	return _weather


# Effets de météo (ciel nuageux, pluie, éclairs) : client avec affichage et monde avec météo seulement.
func _setup_weather_fx() -> void:
	if _def.weather == null or not Vfx.has_display():
		return
	var packed := load(WEATHER_FX_PATH) as PackedScene
	var node := packed.instantiate() if packed != null else null
	var fx := node as WeatherFx
	if fx == null:
		if node != null:
			node.free()
		push_error("World : effets de météo illisibles '%s' (racine WeatherFx attendue)" % WEATHER_FX_PATH)
		return
	fx.name = "WeatherFx"
	add_child(fx)
	_weather_fx = fx
	if _env != null:
		fx.setup(_env, _sun)


# Couleur c tirée vers le gris de même luminance (part k).
static func _greyed(c: Color, k: float) -> Color:
	var l := c.get_luminance()
	return c.lerp(Color(l, l, l, c.a), k)
