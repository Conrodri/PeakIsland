# Rôle : chargement et libération des chunks de terrain et des sites autour des points d'intérêt — ARCHI §15.
# Exécution : les deux (client : joueur local ; serveur : tous les joueurs).
# Le fil principal ne fait que ce qui touche l'arbre, dans un budget de temps par image (build_budget_ms) : au moins
# une unité de chaque travail par image (jamais de blocage), d'autres tant que le budget le permet.
# - Chunks : données calculées dans WorkerThreadPool, nœuds créés un par un ; libérés (nom changé tout de suite, nœud
#   démonté par morceaux) au-delà du rayon de libération.
# - Sites : scène lue en arrière-plan (ResourceLoader.load_threaded_request) dès load_radius + site_prefetch_margin,
#   instanciée hors de l'arbre dès qu'elle est lue, ajoutée en entrant dans load_radius, ses nœuds rattachés par lots
#   (conteneurs sans script détachés récursivement ; un nœud scripté garde ses enfants pour son _ready). Chemin
#   synchrone (tout, dans l'image) quand le joueur en a besoin : site non préchargé (apparition, réapparition,
#   téléportation, retour) ou joueur déjà dans la zone bâtie. Libération par morceaux, comme les chunks.
# Configuré par World._ready via setup() ; World règle aussi visibility_cap (distance de vue) : plafond de la plage de
# visibilité de la géométrie des sites et des décors des chunks, au-delà du brouillard plein.
class_name ChunkStreamer
extends Node

@export var load_radius_chunks: int = 4         # charge dans ce rayon (en chunks, carré)
@export var unload_radius_chunks: int = 5       # libère au-delà
@export var build_budget_ms: float = 3.0        # temps de travail sur l'arbre par image (au moins une unité par image)
@export var max_inflight: int = clampi(OS.get_processor_count() - 2, 2, 8)   # tâches de calcul simultanées
@export var site_unload_margin: float = 64.0    # un site est libéré au-delà de load_radius + cette marge
@export var site_prefetch_margin: float = 100.0 # sa scène est lue en arrière-plan dès load_radius + cette marge
@export var update_interval_s: float = 0.2

## Rattachement par lots seulement si le joueur le plus proche est au-delà de ce multiple de flatten_radius : plus près
## (dans la zone bâtie), le site est rattaché en entier dans l'image (collisions des bâtiments tout de suite).
const SITE_STAGED_MIN_FLATTEN := 2.0
## Plage de visibilité d'origine (scène du site ou règle de dispersion, 0 = aucune) d'une GeometryInstance3D plafonnée
## par visibility_cap, gardée en méta pour réappliquer un nouveau plafond à chaud.
const VIS_ORIG_META := &"_vis_orig"
const VISIBILITY_MARGIN := 0.1   # part de la plage en hystérésis (comme TerrainChunk)
const RELEASED_PREFIX := "_libere_"   # nom d'un chunk ou d'un site en cours de démontage (le nom d'origine est libre)

## Doublure pour les tests : Callable sans argument renvoyant un Array de Vector3 (remplace les joueurs).
var points_provider: Callable

## Plafond (m) de la plage de visibilité de la géométrie des sites et des décors des chunks (0 = aucun) : plage
## d'origine nulle → le plafond ; sinon la plus courte des deux (une plage d'auteur plus courte est gardée). Réglé par
## World d'après la distance de vue (au-delà du brouillard plein) ; réappliqué à chaud à tout ce qui est chargé.
var visibility_cap: float = 0.0:
	set(value):
		if is_equal_approx(value, visibility_cap):
			return
		visibility_cap = value
		_refresh_visibility()

var _def: WorldDef
var _gen: WorldGen
var _chunks_root: Node
var _sites_root: Node
var _chunks: Dictionary = {}       # Vector2i -> TerrainChunk
var _inflight: Dictionary = {}     # Vector2i -> id de tâche
var _results: Dictionary = {}      # Vector2i -> données (écrit par les tâches, sous _mutex)
var _queue: Array[Vector2i] = []   # chunks à calculer, les plus proches d'abord
var _sites: Dictionary = {}        # StringName -> Node3D (dans l'arbre)
var _site_requests: Dictionary = {}   # StringName -> chemin : lecture en arrière-plan en cours
var _site_ready: Dictionary = {}      # StringName -> Node3D : scène lue et instanciée, hors de l'arbre (préchargée)
var _staging: Dictionary = {}         # StringName -> Array de [parent, enfant] encore à rattacher, dans l'ordre
var _staging_owned: Dictionary = {}   # StringName -> Array[Node] : nœuds dont la racine du site était owner
var _dismantle: Array[Node] = []      # pile de nœuds à libérer par morceaux (chunks et sites libérés)
var _expanded: Dictionary = {}        # id d'instance -> true : enfants déjà empilés dans _dismantle
var _released: int = 0                # compteur des noms RELEASED_PREFIX
var _failed: Dictionary = {}       # Vector2i -> true : calcul invalide, chunk abandonné (jamais retenté)
var _warned: Dictionary = {}       # chemins de scène déjà signalés (décors) ; ids de sites en erreur (jamais retentés)
var _mutex := Mutex.new()
var _timer: float = 0.0
var _ready_to_stream: bool = false


func setup(def: WorldDef, gen: WorldGen, chunks_root: Node, sites_root: Node) -> void:
	_def = def
	_gen = gen
	_chunks_root = chunks_root
	_sites_root = sites_root
	_ready_to_stream = true
	update_now()


func _process(delta: float) -> void:
	if not _ready_to_stream:
		return
	_timer += delta
	if _timer >= update_interval_s:
		_timer = 0.0
		update_now()
	_pump()
	_poll_site_requests()
	var t0 := Time.get_ticks_usec()
	_integrate(t0)
	_attach_staged(t0)
	_dismantle_some(t0)


func _exit_tree() -> void:
	for key: Vector2i in _inflight:
		WorkerThreadPool.wait_for_task_completion(_inflight[key])
	_inflight.clear()
	# Lectures en arrière-plan : récupérées (au besoin en attendant) pour ne rien laisser en suspens dans ResourceLoader.
	for id: StringName in _site_requests:
		ResourceLoader.load_threaded_get(_site_requests[id])
	_site_requests.clear()
	for id: StringName in _site_ready:
		(_site_ready[id] as Node).free()
	_site_ready.clear()
	for id: StringName in _staging:
		_free_pending(id)
	_staging.clear()
	_staging_owned.clear()
	# Les nœuds en démontage sont encore dans l'arbre du monde : libérés avec lui.
	_dismantle.clear()
	_expanded.clear()


## Recalcule ce qui doit être chargé / libéré (appelé périodiquement ; public pour les tests).
func update_now() -> void:
	if not _ready_to_stream:
		return
	var points := _points()
	if points.is_empty():
		return
	_update_chunks(points)
	_update_sites(points)
	_pump()


func get_chunk(cx: int, cz: int) -> TerrainChunk:
	return _chunks.get(Vector2i(cx, cz))


func loaded_chunk_count() -> int:
	return _chunks.size()


## Vrai quand plus rien n'est en attente : calcul ou création de chunks, lecture ou rattachement de sites, démontage.
func is_settled() -> bool:
	_mutex.lock()
	var pending := _results.size()
	_mutex.unlock()
	return _queue.is_empty() and _inflight.is_empty() and pending == 0 and _site_requests.is_empty() \
			and _staging.is_empty() and _dismantle.is_empty()


func is_loaded_at(pos: Vector3) -> bool:
	if not _ready_to_stream:
		return false
	var key := _chunk_of(pos.x, pos.z)
	# Un chunk dont le calcul a échoué (erreur journalisée) ne viendra jamais : on ne fige pas le joueur à l'attendre.
	return _chunks.has(key) or _failed.has(key)


## Nœud du site s'il est chargé (dans l'arbre ; ses nœuds peuvent être encore en cours de rattachement, voir
## is_site_complete), sinon null.
func get_site_node(site_id: StringName) -> Node3D:
	return _sites.get(site_id)


## Vrai si le site est chargé et tous ses nœuds rattachés.
func is_site_complete(site_id: StringName) -> bool:
	return _sites.has(site_id) and not _staging.has(site_id)


## Vrai si la scène du site est lue (et instanciée hors de l'arbre) en attendant d'entrer dans load_radius.
func is_site_prefetched(site_id: StringName) -> bool:
	return _site_ready.has(site_id)


## Vrai si la lecture en arrière-plan de la scène du site est en cours.
func is_site_requested(site_id: StringName) -> bool:
	return _site_requests.has(site_id)


# --- Budget ----------------------------------------------------------------------------------------

## Vrai tant que le budget de l'image (commencée à t0, en µs) n'est pas épuisé.
func _within_budget(t0: int) -> bool:
	return float(Time.get_ticks_usec() - t0) < build_budget_ms * 1000.0


# --- Chunks ----------------------------------------------------------------------------------------

func _chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / _def.chunk_size)), int(floor(z / _def.chunk_size)))


# Un chunk est utile s'il touche un biome (ou sa marge de fondu côté mer) ; ailleurs, seul le plan d'eau compte.
func _chunk_relevant(key: Vector2i) -> bool:
	for biome: BiomeDef in _def.biomes:
		if biome.chunk_rect.grow(1).has_point(key):
			return true
	return false


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _update_chunks(points: Array[Vector3]) -> void:
	var centres: Array[Vector2i] = []
	for p in points:
		centres.append(_chunk_of(p.x, p.z))
	# Libération : hors de _chunks tout de suite (nom libéré), démontage par morceaux ensuite.
	var to_free: Array[Vector2i] = []
	for key: Vector2i in _chunks:
		if not _within(key, centres, unload_radius_chunks):
			to_free.append(key)
	for key in to_free:
		var chunk: TerrainChunk = _chunks[key]
		_chunks.erase(key)
		_release(chunk)
	for key: Vector2i in _failed.keys():
		if not _within(key, centres, unload_radius_chunks):
			_failed.erase(key)
	# Demandes : les plus proches d'un point d'intérêt d'abord.
	var wanted: Dictionary = {}   # Vector2i -> distance² minimale
	for c in centres:
		for dz in range(-load_radius_chunks, load_radius_chunks + 1):
			for dx in range(-load_radius_chunks, load_radius_chunks + 1):
				var key := Vector2i(c.x + dx, c.y + dz)
				if _chunks.has(key) or _inflight.has(key) or _failed.has(key) or not _chunk_relevant(key):
					continue
				var d2 := dx * dx + dz * dz
				if not wanted.has(key) or d2 < int(wanted[key]):
					wanted[key] = d2
	_mutex.lock()
	for key: Vector2i in _results.keys():
		wanted.erase(key)
	_mutex.unlock()
	var keys: Array = wanted.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return int(wanted[a]) < int(wanted[b]))
	_queue.clear()
	for key: Vector2i in keys:
		_queue.append(key)


func _within(key: Vector2i, centres: Array[Vector2i], radius: int) -> bool:
	for c in centres:
		if _chebyshev(key, c) <= radius:
			return true
	return false


func _pump() -> void:
	while _inflight.size() < max_inflight and not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		_inflight[key] = WorkerThreadPool.add_task(_worker.bind(key), false, "chunk_%d_%d" % [key.x, key.y])


func _worker(key: Vector2i) -> void:
	var data := TerrainChunk.compute(_gen, key.x, key.y)
	if data.is_empty():
		push_error("ChunkStreamer : calcul du chunk (%d, %d) échoué, chunk abandonné" % [key.x, key.y])
	_mutex.lock()
	_results[key] = data
	_mutex.unlock()


# Crée les chunks calculés : au moins un par image (jamais de blocage), d'autres tant que le budget le permet.
# Un chunk coûte 6 à 20 ms (décors compris) : en pratique un par image. Suite possible : construire terrain puis décors
# par lots (TerrainChunk.build en plusieurs temps).
func _integrate(t0: int) -> void:
	var centres: Array[Vector2i] = []
	var built := 0
	while built == 0 or _within_budget(t0):
		_mutex.lock()
		var keys: Array = _results.keys()
		var key: Vector2i = keys[0] if not keys.is_empty() else Vector2i.ZERO
		var data: Dictionary = {}
		if not keys.is_empty():
			data = _results[key]
			_results.erase(key)
		_mutex.unlock()
		if keys.is_empty():
			return
		WorkerThreadPool.wait_for_task_completion(_inflight[key])
		_inflight.erase(key)
		if centres.is_empty():
			for p in _points():
				centres.append(_chunk_of(p.x, p.z))
		if not _within(key, centres, unload_radius_chunks):
			continue   # plus voulu : abandonné sans coût de création
		if data.is_empty():
			_failed[key] = true
			continue
		var chunk := TerrainChunk.build(data, _def.chunk_size, _warned)
		_cap_chunk(chunk)
		_chunks[key] = chunk
		_chunks_root.add_child(chunk)
		built += 1


# --- Démontage -------------------------------------------------------------------------------------

# Nœud libéré (chunk ou racine de site, dans l'arbre) : renommé tout de suite (un nouveau chunk ou site du même nom peut
# entrer : les noms sont des identifiants, WorldState.id_for), puis démonté par morceaux par _dismantle_some.
func _release(node: Node) -> void:
	_released += 1
	node.name = "%s%d" % [RELEASED_PREFIX, _released]
	_dismantle.append(node)


# Libère des nœuds dans le budget (au moins un par image) : un nœud sans script (ou un chunk) voit d'abord ses enfants
# empilés, puis est libéré seul ; un nœud scripté est libéré avec ses enfants (son _exit_tree peut les lire).
func _dismantle_some(t0: int) -> void:
	var first := true
	while not _dismantle.is_empty() and (first or _within_budget(t0)):
		var node: Node = _dismantle.back()
		if not is_instance_valid(node):
			_dismantle.pop_back()
			continue
		var id := node.get_instance_id()
		var splittable := node.get_script() == null or node is TerrainChunk
		if splittable and node.get_child_count() > 0 and not _expanded.has(id):
			_expanded[id] = true
			for child: Node in node.get_children():
				_dismantle.append(child)
			continue
		_dismantle.pop_back()
		_expanded.erase(id)
		node.free()
		first = false


# --- Sites -----------------------------------------------------------------------------------------

func _update_sites(points: Array[Vector3]) -> void:
	for site in _def.all_sites():
		var nearest := INF
		for p in points:
			nearest = minf(nearest, Vector2(p.x, p.z).distance_to(site.position))
		if _sites.has(site.id):
			if nearest > site.load_radius + site_unload_margin:
				_unload_site(site)
			elif _staging.has(site.id) and nearest <= site.flatten_radius * SITE_STAGED_MIN_FLATTEN:
				_finish_staging(site.id)   # le joueur arrive dans la zone bâtie : tout le site, tout de suite
		elif nearest <= site.load_radius:
			_load_site(site, nearest)
		elif nearest <= site.load_radius + site_prefetch_margin:
			_prefetch_site(site)
		elif nearest > site.load_radius + site_prefetch_margin + site_unload_margin:
			_drop_prefetch(site.id)


# Chemin de scène utilisable ; site sans scène (repère de donnée, doublure de test) : faux sans erreur. Scène
# introuvable ou déjà en erreur : faux, signalé une seule fois.
func _site_path_ok(site: SiteDef) -> bool:
	if site.scene_path == "" or _warned.has(site.id):
		return false
	if not ResourceLoader.exists(site.scene_path):
		_warned[site.id] = true
		push_error("ChunkStreamer : scène du site '%s' introuvable ('%s'), site ignoré" % [site.id, site.scene_path])
		return false
	return true


# Lecture en arrière-plan de la scène (une seule demande par site).
func _prefetch_site(site: SiteDef) -> void:
	if _site_requests.has(site.id) or _site_ready.has(site.id) or not _site_path_ok(site):
		return
	var err := ResourceLoader.load_threaded_request(site.scene_path, "PackedScene")
	if err != OK:
		_warned[site.id] = true
		push_error("ChunkStreamer : lecture en arrière-plan de '%s' refusée (site '%s', erreur %d)" % [site.scene_path, site.id, err])
		return
	_site_requests[site.id] = site.scene_path


# Chaque image : les lectures terminées sont récupérées et instanciées hors de l'arbre (le site est prêt à entrer).
func _poll_site_requests() -> void:
	if _site_requests.is_empty():
		return
	for id: StringName in _site_requests.keys():
		var path: String = _site_requests[id]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_site_requests.erase(id)
		# Récupérée même en échec (null) : ResourceLoader libère alors la tâche.
		var packed := ResourceLoader.load_threaded_get(path) as PackedScene
		var site := _def.find_site(id)
		if site == null:
			continue
		var node := _instantiate_site(site, packed)
		if node != null:
			_site_ready[id] = node


# Préchargé mais plus voulu (le joueur s'éloigne) : libéré (hors de l'arbre, sans coût de sortie).
func _drop_prefetch(id: StringName) -> void:
	if _site_ready.has(id):
		(_site_ready[id] as Node).free()
		_site_ready.erase(id)


# Le site entre dans load_radius : la scène préchargée est rattachée par lots (sauf joueur déjà dans la zone bâtie) ;
# sinon (apparition, réapparition, téléportation, lecture pas finie) elle est lue et rattachée tout de suite.
func _load_site(site: SiteDef, nearest: float) -> void:
	var node: Node3D = _site_ready.get(site.id)
	var staged := node != null and nearest > site.flatten_radius * SITE_STAGED_MIN_FLATTEN
	if node != null:
		_site_ready.erase(site.id)
	else:
		if not _site_path_ok(site):
			return
		var packed: PackedScene
		if _site_requests.has(site.id):
			packed = ResourceLoader.load_threaded_get(_site_requests[site.id]) as PackedScene   # attend la fin de la lecture
			_site_requests.erase(site.id)
		else:
			packed = load(site.scene_path) as PackedScene
		node = _instantiate_site(site, packed)
		if node == null:
			return
	if staged:
		_begin_staging(site.id, node)
	_sites[site.id] = node
	_sites_root.add_child(node)


# Instance (hors de l'arbre) placée au centre du site, plafond de visibilité posé ; null + erreur signalée une fois.
func _instantiate_site(site: SiteDef, packed: PackedScene) -> Node3D:
	if packed == null:
		if not _warned.has(site.id):
			_warned[site.id] = true
			push_error("ChunkStreamer : '%s' n'est pas une scène chargeable (site '%s')" % [site.scene_path, site.id])
		return null
	var inst := packed.instantiate()
	var node := inst as Node3D
	if node == null:
		if inst != null:
			inst.free()
		if not _warned.has(site.id):
			_warned[site.id] = true
			push_error("ChunkStreamer : la racine de la scène du site '%s' n'est pas un Node3D" % site.id)
		return null
	node.name = String(site.id)
	node.position = Vector3(site.position.x, _gen.height_at(site.position.x, site.position.y), site.position.y)
	_cap_visibility(node)
	return node


# Site libéré : hors de _sites tout de suite (lots en suspens libérés), démonté par morceaux.
func _unload_site(site: SiteDef) -> void:
	var node: Node3D = _sites[site.id]
	_sites.erase(site.id)
	if _staging.has(site.id):
		_free_pending(site.id)
		_staging.erase(site.id)
		_staging_owned.erase(site.id)
	_release(node)


# Détache les nœuds de la racine (rattachés ensuite par _attach_staged, dans l'ordre : parent avant enfants) ; les
# nœuds dont la racine était owner le redeviennent à la fin (remove_child l'efface).
func _begin_staging(id: StringName, root: Node3D) -> void:
	var owned: Array[Node] = []
	_collect_owned(root, root, owned)
	var pairs: Array = []
	_detach_children(root, pairs)
	_staging[id] = pairs
	_staging_owned[id] = owned


# Détache les enfants de parent et les note ([parent, enfant]) ; descend dans les conteneurs sans script (un nœud
# scripté garde ses enfants : son _ready les trouve).
func _detach_children(parent: Node, pairs: Array) -> void:
	var children: Array[Node] = []
	for child: Node in parent.get_children():
		children.append(child)
	for child in children:
		parent.remove_child(child)
		pairs.append([parent, child])
		if child.get_script() == null and child.get_child_count() > 0:
			_detach_children(child, pairs)


func _collect_owned(node: Node, root: Node, out: Array[Node]) -> void:
	for child: Node in node.get_children():
		if child.owner == root:
			out.append(child)
		_collect_owned(child, root, out)


# Rattache les nœuds en attente dans le budget de l'image (au moins un par image, pour toujours avancer).
func _attach_staged(t0: int) -> void:
	if _staging.is_empty():
		return
	var first := true
	for id: StringName in _staging.keys():
		var pairs: Array = _staging[id]
		while not pairs.is_empty() and (first or _within_budget(t0)):
			first = false
			var pair: Array = pairs.pop_front()
			(pair[0] as Node).add_child(pair[1])
		if not pairs.is_empty():
			return
		_end_staging(id)


func _finish_staging(id: StringName) -> void:
	var pairs: Array = _staging[id]
	for pair: Array in pairs:
		(pair[0] as Node).add_child(pair[1])
	pairs.clear()
	_end_staging(id)


func _end_staging(id: StringName) -> void:
	var root: Node = _sites[id]
	for n: Node in _staging_owned[id]:
		n.owner = root
	_staging.erase(id)
	_staging_owned.erase(id)


# Lots jamais rattachés : nœuds hors de l'arbre, libérés tout de suite (chacun ; leurs enfants détachés sont eux-mêmes
# dans la liste).
func _free_pending(id: StringName) -> void:
	for pair: Array in _staging[id]:
		(pair[1] as Node).free()


# --- Plafond de visibilité --------------------------------------------------------------------------

# Plafonne toute la géométrie sous node (voir visibility_cap) ; la plage d'origine est gardée en méta.
func _cap_visibility(node: Node) -> void:
	var gi := node as GeometryInstance3D
	if gi != null:
		if not gi.has_meta(VIS_ORIG_META):
			gi.set_meta(VIS_ORIG_META, gi.visibility_range_end)
		var orig: float = gi.get_meta(VIS_ORIG_META)
		var end := orig
		if visibility_cap > 0.0:
			end = visibility_cap if orig <= 0.0 else minf(orig, visibility_cap)
		if gi.visibility_range_end != end:
			gi.visibility_range_end = end
			gi.visibility_range_end_margin = end * VISIBILITY_MARGIN
	for child: Node in node.get_children():
		_cap_visibility(child)


# Décors d'un chunk (tout sauf le maillage du terrain, qui reste visible jusqu'au bord).
func _cap_chunk(chunk: TerrainChunk) -> void:
	var ground := chunk.get_node_or_null("Mesh")
	for child: Node in chunk.get_children():
		if child != ground:
			_cap_visibility(child)


func _refresh_visibility() -> void:
	for key: Vector2i in _chunks:
		_cap_chunk(_chunks[key])
	for id: StringName in _sites:
		_cap_visibility(_sites[id])
	for id: StringName in _site_ready:
		_cap_visibility(_site_ready[id])
	for id: StringName in _staging:
		for pair: Array in _staging[id]:
			_cap_visibility(pair[1])


# --- Points d'intérêt ------------------------------------------------------------------------------

func _points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if points_provider.is_valid():
		for v: Vector3 in points_provider.call():
			out.append(v)
		return out
	if Net.is_server():
		for player in Game.get_players():
			if player.is_inside_tree():
				out.append(player.global_position)
	else:
		var local := Game.get_local_player()
		if local != null and local.is_inside_tree():
			out.append(local.global_position)
	return out
