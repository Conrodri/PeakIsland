# Rôle : registre des joueurs, apparition d'entités répliquées, horloge jour/nuit, contexte (autoload Game) — ARCHI §4.4, §6.1.
# Exécution : les deux ; les fonctions marquées SERVEUR ne s'exécutent que sur le serveur.
# Monde : Net appelle open_world() au début de session (World ajouté sous /root, chemin identique sur tous les pairs)
# et close_world() à la fin. Joueurs : MultiplayerSpawner World/Players/Spawner à fonction personnalisée (nom =
# str(peer_id), position d'apparition transmise). Entités : World/Entities/Spawner, fonction personnalisée qui appelle
# net_setup(params) avant _ready ; params["net_id"] est un entier unique non nul, identique sur tous les pairs.
# Horloge : time_of_day() ∈ [0, 1[, 0 = lever du jour ; jour sur [0, 1 − night_fraction[, nuit sur
# [1 − night_fraction, 1[. Tenue par le serveur, envoyée à chaque client à son arrivée puis avancée localement.
extends Node

signal player_spawned(player: Player)
signal player_despawned(peer_id: int)
signal local_player_ready(player: Player)

const WORLD_SCENE_PATH := "res://systems/world/world.tscn"
const PLAYER_SCENE_PATH := "res://systems/player/player.tscn"
const WORLD_NODE_NAME := "World"
const CONTEXT_PERIOD_S := 1.0           # recalcul du contexte des joueurs (ARCHI §6.1)
const NET_ID_META := &"net_id"

# Accroche de test : les tests posent ici un monde doublure (tests/net/fake_world.tscn) avant open_world et la
# remettent à WORLD_SCENE_PATH après. Jamais modifiée par le code du jeu.
var _world_scene_path: String = WORLD_SCENE_PATH
var _world: World
var _world_def: WorldDef
var _sites: Dictionary = {}             # site_id (StringName) → SiteDef
var _player_scene: PackedScene
var _players: Dictionary = {}           # peer_id (int) → Player
var _entities: Dictionary = {}          # net_id (int) → Node
var _next_net_id: int = 1               # SERVEUR
var _contexts: Dictionary = {}          # SERVEUR : peer_id → dernier contexte {"site", "area"}
var _context_accum: float = 0.0
var _clock_tod: float = 0.0             # heure du jour au moment _clock_ticks_ms
var _clock_ticks_ms: int = 0
var _server_time_offset: float = 0.0    # CLIENT : horloge Unix du serveur − horloge locale (reçu avec _cl_clock)


func _ready() -> void:
	Net.peer_joined.connect(_on_peer_joined)
	Net.peer_left.connect(_on_peer_left)


func _process(delta: float) -> void:
	if _world == null or not Net.is_server():
		return
	_context_accum += delta
	if _context_accum >= CONTEXT_PERIOD_S:
		_context_accum = fmod(_context_accum, CONTEXT_PERIOD_S)
		_update_contexts()


func get_world() -> World:
	return _world


## null si absent.
func get_player(peer_id: int) -> Player:
	var v: Variant = _players.get(peer_id)
	return v as Player if is_instance_valid(v) else null


func get_players() -> Array[Player]:
	var out: Array[Player] = []
	for p: Variant in _players.values():
		if is_instance_valid(p):
			out.append(p as Player)
	return out


## null sur serveur dédié.
func get_local_player() -> Player:
	if Net.is_dedicated():
		return null
	return get_player(Net.local_id())


## Secondes Unix du serveur (expiration des cartes). Client : horloge locale recalée par le décalage reçu à
## l'arrivée (_cl_clock) ; la latence du message est négligée (affichage des durées seulement).
func server_time() -> float:
	return Time.get_unix_time_from_system() + _server_time_offset


## 0.0 à 1.0 ; horloge du serveur, recalée chez les clients à la connexion.
func time_of_day() -> float:
	if _world == null or _world_def == null or _world_def.day_length_s <= 0.0:
		return _clock_tod
	var elapsed := float(Time.get_ticks_msec() - _clock_ticks_ms) / 1000.0
	return fposmod(_clock_tod + elapsed / _world_def.day_length_s, 1.0)


func is_night() -> bool:
	if _world_def == null:
		return false
	return time_of_day() >= 1.0 - _world_def.night_fraction


## État de la météo du monde ouvert (&"sunny" | &"cloudy" | &"rain" | &"storm") : fonction pure de server_time() et de
## la graine (§15.1), identique sur tous les pairs. Sans monde ou sans météo : &"sunny".
func weather_state() -> StringName:
	if _world_def == null:
		return Weather.SUNNY
	return Weather.state_at(_world_def.weather, _world_def.seed, server_time())


## {"night": bool, "weather": StringName, "site": StringName, "area": StringName} — voir §6.1.
func get_context(peer_id: int) -> Dictionary:
	var ctx := {"night": is_night(), "weather": weather_state(), "site": &"", "area": &""}
	var p := get_player(peer_id)
	if p == null or _world == null:
		push_warning("Game.get_context : joueur %d absent" % peer_id)
		return ctx
	ctx["site"] = _world.site_at(p.global_position)
	ctx["area"] = _world.area_at(p.global_position)
	return ctx


# --- SERVEUR ---

func spawn_entity(scene_path: String, xform: Transform3D, params: Dictionary = {}) -> Node:
	if not Net.is_server():
		push_error("Game.spawn_entity('%s') appelé hors serveur" % scene_path)
		return null
	if _world == null:
		push_error("Game.spawn_entity('%s') : aucun monde chargé" % scene_path)
		return null
	if not ResourceLoader.exists(scene_path, "PackedScene"):
		push_error("Game.spawn_entity : scène introuvable '%s'" % scene_path)
		return null
	if not _is_serializable(params):
		push_error("Game.spawn_entity('%s') : params contient un objet (non sérialisable)" % scene_path)
		return null
	var p := params.duplicate(true)
	p["net_id"] = _next_net_id
	_next_net_id += 1
	var spawner := _entity_spawner()
	var node := spawner.spawn({"scene": scene_path, "xform": xform, "params": p})
	if node == null:
		push_error("Game.spawn_entity('%s') : échec du MultiplayerSpawner" % scene_path)
	return node


## Tous les pairs ; null si absente. Retrouve une entité par params["net_id"].
func get_entity(net_id: int) -> Node:
	var v: Variant = _entities.get(net_id)
	return v as Node if is_instance_valid(v) else null


## Tous les pairs ; identifiant réseau (params["net_id"]) d'une entité créée par spawn_entity, 0 sinon (sans erreur).
## Seule source de l'identifiant réseau d'une entité : ne pas lire Monster.net_id.
func net_id_of(node: Node) -> int:
	if node == null or not is_instance_valid(node) or not node.has_meta(NET_ID_META):
		return 0
	return int(node.get_meta(NET_ID_META))


func despawn_entity(node: Node) -> void:
	if not Net.is_server():
		push_error("Game.despawn_entity appelé hors serveur")
		return
	if node == null or not is_instance_valid(node):
		push_error("Game.despawn_entity : nœud nul ou libéré")
		return
	if not node.has_meta(NET_ID_META):
		push_error("Game.despawn_entity : %s n'a pas été créé par spawn_entity" % node.name)
		return
	if node.is_queued_for_deletion():
		push_warning("Game.despawn_entity : %s déjà en cours de suppression" % node.name)
		return
	_entities.erase(int(node.get_meta(NET_ID_META)))
	node.queue_free()   # sortie de l'arbre en fin d'image : sûr même depuis un rappel physique ; le spawner réplique


## SERVEUR : retire une entité — disparition répliquée (despawn_entity) si elle vient de spawn_entity, sinon (tests,
## instanciation directe) simple libération locale.
func despawn_or_free(node: Node) -> void:
	if net_id_of(node) != 0:
		despawn_entity(node)
	else:
		node.queue_free()


## → Events.toast chez ce client.
func notify(peer_id: int, text: String) -> void:
	if not Net.is_server():
		push_error("Game.notify appelé hors serveur")
		return
	if not _is_reachable(peer_id):
		push_warning("Game.notify : pair %d absent (« %s »)" % [peer_id, text])
		return
	_cl_notify.rpc_id(peer_id, text)


func open_trade(peer_id: int, station_id: StringName, station_net_id: StringName) -> void:
	if not Net.is_server():
		push_error("Game.open_trade appelé hors serveur")
		return
	if not _is_reachable(peer_id):
		push_warning("Game.open_trade : pair %d absent (station %s)" % [peer_id, station_id])
		return
	_cl_open_trade.rpc_id(peer_id, station_id, station_net_id)


# --- RPC (serveur → client) -----------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _cl_notify(text: String) -> void:
	Events.toast.emit(text)


@rpc("authority", "call_local", "reliable")
func _cl_open_trade(station_id: StringName, station_net_id: StringName) -> void:
	Events.trade_open_requested.emit(station_id, station_net_id)


## Recalage de l'horloge (à l'arrivée du client, ou quand le serveur règle l'heure).
@rpc("authority", "call_local", "reliable")
func _cl_clock(tod: float, server_unix: float) -> void:
	_apply_clock(tod)
	if not multiplayer.is_server():
		_server_time_offset = server_unix - Time.get_unix_time_from_system()


# --- Monde (public, mais réservé à Net : seul Net ouvre et ferme le monde) -------------------------------------------------------------

func open_world() -> Error:
	if _world != null:
		push_error("Game.open_world : un monde est déjà chargé")
		return ERR_ALREADY_IN_USE
	var def := Db.world()
	if def == null:
		push_error("Game.open_world : aucune définition de monde (Db.world)")
		return ERR_UNCONFIGURED
	var packed := load(_world_scene_path) as PackedScene
	if packed == null:
		push_error("Game.open_world : scène du monde illisible '%s'" % _world_scene_path)
		return ERR_FILE_CANT_OPEN
	_player_scene = load(PLAYER_SCENE_PATH) as PackedScene
	if _player_scene == null:
		push_error("Game.open_world : scène du joueur illisible '%s'" % PLAYER_SCENE_PATH)
		return ERR_FILE_CANT_OPEN
	var world := packed.instantiate() as World
	if world == null:
		push_error("Game.open_world : la racine de '%s' n'est pas un World" % _world_scene_path)
		return ERR_INVALID_DATA
	var player_spawner := world.get_node_or_null("Players/Spawner") as MultiplayerSpawner
	var entity_spawner := world.get_node_or_null("Entities/Spawner") as MultiplayerSpawner
	if player_spawner == null or entity_spawner == null:
		push_error("Game.open_world : World/Players/Spawner ou World/Entities/Spawner manquant")
		world.free()
		return ERR_INVALID_DATA
	# Fonctions d'apparition posées avant l'entrée dans l'arbre : prêtes avant toute apparition répliquée.
	player_spawner.spawn_function = _spawn_player_node
	player_spawner.spawned.connect(_register_player)
	entity_spawner.spawn_function = _spawn_entity_node
	_world_def = def
	_index_sites(def)
	_players.clear()
	_entities.clear()
	_contexts.clear()
	_next_net_id = 1
	_context_accum = 0.0
	_apply_clock(0.0)
	world.name = WORLD_NODE_NAME
	get_tree().root.add_child(world)
	if not world.is_inside_tree():
		# Racine occupée (session démarrée pendant un _ready) : l'appelant doit différer (call_deferred).
		push_error("Game.open_world : impossible d'ajouter le monde à la racine (appel pendant un _ready ?)")
		world.free()
		close_world()
		return ERR_BUSY
	_world = world
	return OK


func close_world() -> void:
	var world := _world
	_world = null
	if world != null and is_instance_valid(world):
		if world.is_inside_tree():
			world.get_parent().remove_child(world)   # les joueurs sortent de l'arbre : registre vidé, signaux émis
		world.queue_free()
	_players.clear()
	_entities.clear()
	_contexts.clear()
	_sites.clear()
	_world_def = null
	_next_net_id = 1
	_server_time_offset = 0.0
	_apply_clock(0.0)


# --- Interne : joueurs ----------------------------------------------------------------------------

## SERVEUR : un pair vient de se présenter → apparition, sauvegarde ou cartes de départ, horloge.
func _on_peer_joined(peer_id: int, _info: Dictionary) -> void:
	if not Net.is_server():
		return
	if _world == null:
		push_error("Game : pair %d présenté sans monde chargé, aucun joueur créé" % peer_id)
		return
	if _players.has(peer_id):
		push_error("Game : le joueur %d existe déjà" % peer_id)
		return
	var spawner := _world.get_node("Players/Spawner") as MultiplayerSpawner
	var player := spawner.spawn({"peer": peer_id, "pos": _spawn_position()}) as Player
	if player == null:
		push_error("Game : apparition du joueur %d impossible" % peer_id)
		return
	player.last_town = _world_def.spawn_site
	_register_player(player)
	var loaded := Save.load_player(peer_id)
	if loaded != Save.LoadResult.OK:
		_give_starting_cards(player)
	if loaded == Save.LoadResult.ERROR:
		notify(peer_id, "Ta sauvegarde est illisible : elle est conservée telle quelle, mais cette partie ne sera pas enregistrée.")
	if peer_id != Net.local_id():
		_cl_clock.rpc_id(peer_id, time_of_day(), server_time())


## SERVEUR : déconnexion → sauvegarde, disparition, oubli des quêtes (ARCHI §7.5).
func _on_peer_left(peer_id: int) -> void:
	if not Net.is_server():
		return
	var player := get_player(peer_id)
	if player != null:
		Save.save_player(peer_id)
		player.get_parent().remove_child(player)   # sortie immédiate : registre vidé, disparition répliquée
		player.queue_free()
	Quests.forget(peer_id)
	_contexts.erase(peer_id)


func _spawn_player_node(data: Variant) -> Node:
	if not (data is Dictionary) or not (data as Dictionary).has("peer"):
		push_error("Game : données d'apparition de joueur invalides (%s)" % [data])
		return null
	var d := data as Dictionary
	var player := _player_scene.instantiate() as Player
	player.name = str(int(d["peer"]))
	player.position = d.get("pos", Vector3.ZERO)
	return player


func _register_player(node: Node) -> void:
	var player := node as Player
	if player == null:
		push_error("Game : nœud apparu sous World/Players qui n'est pas un Player (%s)" % node)
		return
	var peer_id := player.name.to_int()
	if _players.has(peer_id):
		return
	player.peer_id = peer_id
	_players[peer_id] = player
	player.tree_exiting.connect(_unregister_player.bind(peer_id, player), CONNECT_ONE_SHOT)
	player_spawned.emit(player)
	if peer_id == Net.local_id() and not Net.is_dedicated():
		local_player_ready.emit(player)


func _unregister_player(peer_id: int, player: Player) -> void:
	if _players.get(peer_id) != player:
		return
	_players.erase(peer_id)
	_contexts.erase(peer_id)
	player_despawned.emit(peer_id)


func _spawn_position() -> Vector3:
	var site_id := _world_def.spawn_site
	if not _sites.has(site_id):
		push_error("Game : WorldDef.spawn_site '%s' ne désigne aucun site connu ; apparition à l'origine" % site_id)
		return _world.snap_to_ground(Vector3.ZERO)
	return _world.snap_to_ground(_world.get_site_position(site_id))


func _give_starting_cards(player: Player) -> void:
	for ca: CardAmount in _world_def.starting_cards:
		if ca == null or ca.card_id == &"" or ca.count <= 0:
			push_error("Game : entrée invalide dans WorldDef.starting_cards (%s)" % [ca])
			continue
		var added := player.book.add_card(ca.card_id, ca.count, Book.SOURCE_START)
		if added < ca.count:
			push_warning("Game : carte de départ %s — %d/%d ajoutée(s) au joueur %d" % [ca.card_id, added, ca.count, player.peer_id])


# --- Interne : entités ----------------------------------------------------------------------------

func _entity_spawner() -> MultiplayerSpawner:
	return _world.get_node("Entities/Spawner") as MultiplayerSpawner


## Tous les pairs : instancie, place, appelle net_setup(params) AVANT l'entrée dans l'arbre (donc avant _ready).
func _spawn_entity_node(data: Variant) -> Node:
	if not (data is Dictionary):
		push_error("Game : données d'apparition d'entité invalides (%s)" % [data])
		return null
	var d := data as Dictionary
	var path: String = d.get("scene", "")
	var params: Dictionary = d.get("params", {})
	var net_id: int = params.get("net_id", 0)
	var packed := load(path) as PackedScene
	if packed == null or net_id == 0:
		push_error("Game : apparition d'entité impossible (scène '%s', net_id %d)" % [path, net_id])
		return null
	var node := packed.instantiate()
	node.name = "%s_%d" % [path.get_file().get_basename(), net_id]
	if node is Node3D:
		(node as Node3D).transform = d.get("xform", Transform3D.IDENTITY)
	node.set_meta(NET_ID_META, net_id)
	if node.has_method(&"net_setup"):
		node.call(&"net_setup", params)
	_entities[net_id] = node
	node.tree_exiting.connect(_unregister_entity.bind(net_id, node), CONNECT_ONE_SHOT)
	return node


func _unregister_entity(net_id: int, node: Node) -> void:
	if _entities.get(net_id) == node:
		_entities.erase(net_id)


func _is_serializable(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_DICTIONARY:
			for k: Variant in (v as Dictionary).keys():
				if not _is_serializable(k) or not _is_serializable((v as Dictionary)[k]):
					return false
		TYPE_ARRAY:
			for e: Variant in (v as Array):
				if not _is_serializable(e):
					return false
	return true


func _is_reachable(peer_id: int) -> bool:
	return peer_id == Net.local_id() or peer_id in multiplayer.get_peers()


# --- Interne : horloge et contexte ----------------------------------------------------------------

func _apply_clock(tod: float) -> void:
	_clock_tod = fposmod(tod, 1.0)
	_clock_ticks_ms = Time.get_ticks_msec()


## SERVEUR : règle l'heure du jour (ramenée dans [0, 1[) et la diffuse à tous les clients (sauvegarde du monde, T15).
func set_time_of_day(tod: float) -> void:
	if not Net.is_server():
		push_error("Game.set_time_of_day appelé hors serveur")
		return
	if _world != null and multiplayer.get_peers().size() > 0:
		_cl_clock.rpc(tod, server_time())   # call_local : applique aussi ici
	else:
		_apply_clock(tod)


func _index_sites(def: WorldDef) -> void:
	_sites.clear()
	for biome: BiomeDef in def.biomes:
		if biome == null:
			continue
		for site: SiteDef in biome.sites:
			if site != null:
				_sites[site.id] = site


## SERVEUR : recalcule le contexte de chaque joueur ; site_entered / area_entered au changement, last_town.
func _update_contexts() -> void:
	if not Net.is_server() or _world == null:
		return
	for player: Player in get_players():
		var pos := player.global_position
		var site := _world.site_at(pos)
		var area := _world.area_at(pos)
		var prev: Dictionary = _contexts.get(player.peer_id, {"site": &"", "area": &""})
		_contexts[player.peer_id] = {"site": site, "area": area}
		if site != prev["site"] and site != &"":
			var def: SiteDef = _sites.get(site) as SiteDef
			if def != null and def.is_town:
				player.last_town = site
			Events.emit_game(&"site_entered", player.peer_id, {"site_id": site})
		if area != prev["area"] and area != &"":
			Events.emit_game(&"area_entered", player.peer_id, {"area_id": area})
