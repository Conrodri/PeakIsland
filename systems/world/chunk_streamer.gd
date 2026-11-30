# Rôle : chargement et libération des chunks de terrain et des sites autour des points d'intérêt — ARCHI §15.
# Exécution : les deux (client : joueur local ; serveur : tous les joueurs).
# Les données d'un chunk sont calculées dans WorkerThreadPool ; les nœuds sont ajoutés sur le fil principal,
# au plus builds_per_frame par image. Configuré par World._ready via setup().
class_name ChunkStreamer
extends Node

@export var load_radius_chunks: int = 4         # charge dans ce rayon (en chunks, carré)
@export var unload_radius_chunks: int = 5       # libère au-delà
@export var builds_per_frame: int = 2           # budget de création de nœuds par image
@export var max_inflight: int = 4               # tâches de calcul simultanées
@export var site_unload_margin: float = 64.0    # un site est libéré au-delà de load_radius + cette marge
@export var update_interval_s: float = 0.2

## Doublure pour les tests : Callable sans argument renvoyant un Array de Vector3 (remplace les joueurs).
var points_provider: Callable

var _def: WorldDef
var _gen: WorldGen
var _chunks_root: Node
var _sites_root: Node
var _chunks: Dictionary = {}       # Vector2i -> TerrainChunk
var _inflight: Dictionary = {}     # Vector2i -> id de tâche
var _results: Dictionary = {}      # Vector2i -> données (écrit par les tâches, sous _mutex)
var _queue: Array[Vector2i] = []   # chunks à calculer, les plus proches d'abord
var _sites: Dictionary = {}        # StringName -> Node3D
var _failed: Dictionary = {}       # Vector2i -> true : calcul invalide, chunk abandonné (jamais retenté)
var _warned: Dictionary = {}       # chemins de scène déjà signalés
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
	_integrate()


func _exit_tree() -> void:
	for key: Vector2i in _inflight:
		WorkerThreadPool.wait_for_task_completion(_inflight[key])
	_inflight.clear()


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


## Vrai quand plus rien n'est en attente de calcul ni de création.
func is_settled() -> bool:
	_mutex.lock()
	var pending := _results.size()
	_mutex.unlock()
	return _queue.is_empty() and _inflight.is_empty() and pending == 0


func is_loaded_at(pos: Vector3) -> bool:
	if not _ready_to_stream:
		return false
	var key := _chunk_of(pos.x, pos.z)
	# Un chunk dont le calcul a échoué (erreur journalisée) ne viendra jamais : on ne fige pas le joueur à l'attendre.
	return _chunks.has(key) or _failed.has(key)


func get_site_node(site_id: StringName) -> Node3D:
	return _sites.get(site_id)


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
	# Libération.
	var to_free: Array[Vector2i] = []
	for key: Vector2i in _chunks:
		if not _within(key, centres, unload_radius_chunks):
			to_free.append(key)
	for key in to_free:
		var chunk: TerrainChunk = _chunks[key]
		_chunks.erase(key)
		_chunks_root.remove_child(chunk)
		chunk.queue_free()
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


func _integrate() -> void:
	var points := _points()
	var centres: Array[Vector2i] = []
	for p in points:
		centres.append(_chunk_of(p.x, p.z))
	var built := 0
	while built < builds_per_frame:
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
		if not _within(key, centres, unload_radius_chunks):
			continue   # plus voulu : abandonné sans coût de création
		if data.is_empty():
			_failed[key] = true
			continue
		var chunk := TerrainChunk.build(data, _def.chunk_size, _warned)
		_chunks[key] = chunk
		_chunks_root.add_child(chunk)
		built += 1


# --- Sites -----------------------------------------------------------------------------------------

func _update_sites(points: Array[Vector3]) -> void:
	for biome: BiomeDef in _def.biomes:
		for site: SiteDef in biome.sites:
			var nearest := INF
			for p in points:
				nearest = minf(nearest, Vector2(p.x, p.z).distance_to(site.position))
			var loaded := _sites.has(site.id)
			if not loaded and nearest <= site.load_radius:
				_load_site(site)
			elif loaded and nearest > site.load_radius + site_unload_margin:
				_unload_site(site)


func _load_site(site: SiteDef) -> void:
	var path := site.scene_path
	if path == "":
		return   # site sans scène par conception (repère de donnée, doublure de test) : rien à instancier
	if not ResourceLoader.exists(path):
		if not _warned.has(site.id):
			_warned[site.id] = true
			push_error("ChunkStreamer : scène du site '%s' introuvable ('%s'), site ignoré" % [site.id, path])
		return
	var packed := load(path) as PackedScene
	if packed == null:
		if not _warned.has(site.id):
			_warned[site.id] = true
			push_error("ChunkStreamer : '%s' n'est pas une scène chargeable (site '%s')" % [path, site.id])
		return
	var node := packed.instantiate() as Node3D
	if node == null:
		if not _warned.has(site.id):
			_warned[site.id] = true
			push_error("ChunkStreamer : la racine de la scène du site '%s' n'est pas un Node3D" % site.id)
		return
	node.name = String(site.id)
	node.position = Vector3(site.position.x, _gen.height_at(site.position.x, site.position.y), site.position.y)
	_sites[site.id] = node
	_sites_root.add_child(node)


func _unload_site(site: SiteDef) -> void:
	var node: Node3D = _sites[site.id]
	_sites.erase(site.id)
	_sites_root.remove_child(node)
	node.queue_free()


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
