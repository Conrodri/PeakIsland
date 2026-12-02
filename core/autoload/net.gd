# Rôle : session réseau — solo / héberger / rejoindre / quitter / serveur dédié (autoload Net) — ARCHI §4.3, §7.
# Exécution : les deux. Le serveur tient le registre des pairs ({name, token}) ; un client ne connaît que son profil.
# Déroulé d'une connexion (§7.5) : le client charge le monde dès join() (chemins identiques avant les apparitions
# répliquées), puis envoie _req_hello(name, token) ; le serveur valide, enregistre le pair et émet peer_joined
# (Game fait alors apparaître le joueur). Le solo (pair hors-ligne, id 1) et l'hôte passent par le même chemin.
# Profil local (nom, jeton) : user://profile.cfg, créé une fois ; « --profile=<nom> » en ligne de commande choisit
# user://profile_<nom>.cfg (plusieurs instances sur un même poste).
extends Node

const DEFAULT_PORT := 24565
const MAX_PLAYERS := 16

signal session_started(is_server: bool)
signal session_ended(reason: String)
signal peer_joined(peer_id: int, info: Dictionary)   # info = {"name": String, "token": String}
signal peer_left(peer_id: int)                       # SERVEUR ; émis AVANT l'effacement des infos du pair

enum Mode { NONE, SOLO, HOST, DEDICATED, CLIENT }

const PROFILE_PATH := "user://profile.cfg"
const PROFILE_SECTION := "profile"
const TOKEN_BYTES := 16                 # jeton = 32 caractères hexadécimaux
const MAX_NAME_LENGTH := 24
const HELLO_TIMEOUT_S := 10.0           # un pair connecté qui ne se présente pas est déconnecté
const KICK_DELAY_S := 0.5               # laisse partir le message de refus avant la déconnexion

var _mode: Mode = Mode.NONE
var _peers: Dictionary = {}             # SERVEUR : peer_id (int) → {"name": String, "token": String}
var _profile_path: String = PROFILE_PATH
var _profile_name: String = ""
var _profile_token: String = ""
var _reject_reason: String = ""         # CLIENT : motif de refus reçu du serveur
var _join_target: String = ""           # CLIENT : « adresse:port » pour les messages d'erreur


func _ready() -> void:
	var custom := _cmdline_value("--profile=")
	if custom != "":
		_profile_path = "user://profile_%s.cfg" % custom.validate_filename()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func start_solo() -> Error:
	if not _can_start("start_solo"):
		return ERR_ALREADY_IN_USE
	if not _ensure_profile():
		return ERR_FILE_CANT_WRITE
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	return _begin_server_session(Mode.SOLO)


func host(port: int = DEFAULT_PORT) -> Error:
	if not _can_start("host"):
		return ERR_ALREADY_IN_USE
	if not _ensure_profile():
		return ERR_FILE_CANT_WRITE
	return _start_enet_server(port, Mode.HOST)


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	if not _can_start("join"):
		return ERR_ALREADY_IN_USE
	address = address.strip_edges()
	if address == "":
		push_warning("Net.join : adresse vide")
		return ERR_INVALID_PARAMETER
	if not _valid_port(port):
		push_warning("Net.join : port invalide (%d)" % port)
		return ERR_INVALID_PARAMETER
	if not _ensure_profile():
		return ERR_FILE_CANT_WRITE
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		push_warning("Net.join : connexion à %s:%d impossible (%s)" % [address, port, error_string(err)])
		return err
	_reject_reason = ""
	_join_target = "%s:%d" % [address, port]
	multiplayer.multiplayer_peer = peer
	_mode = Mode.CLIENT
	# Le monde est chargé avant la connexion : les apparitions répliquées trouvent World/Players et World/Entities.
	err = Game.open_world()
	if err != OK:
		_reset_peer()
		_mode = Mode.NONE
		return err
	return OK


func leave() -> void:
	if _mode == Mode.NONE:
		return
	if is_server():
		Save.save_all()
	_end_session("")


func is_active() -> bool:
	return _mode != Mode.NONE


## Vrai en solo, en hôte et en dédié (pair hors-ligne : vrai).
func is_server() -> bool:
	return multiplayer.is_server()


func is_dedicated() -> bool:
	return _mode == Mode.DEDICATED


func local_id() -> int:
	return multiplayer.get_unique_id()


## get_remote_sender_id(), ou local_id() si 0 (appel local).
func sender_id() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else local_id()


## Garde commune des RPC « any_peer » d'un composant de joueur (livre, équipement, fabrication, interaction…) :
## vrai si l'on est le serveur et que l'expéditeur est owner_peer (> 0). Hors serveur : faux, sans message (rien à
## valider). Refus : un seul push_warning « <where> : demande du pair X refusée (propriétaire Y) ».
func accept_owner_request(owner_peer: int, where: String) -> bool:
	if not is_server():
		return false
	var sender := sender_id()
	if owner_peer <= 0 or sender != owner_peer:
		push_warning("%s : demande du pair %d refusée (propriétaire %d)" % [where, sender, owner_peer])
		return false
	return true


## Serveur : infos de tout pair enregistré. Client : seulement son propre profil. {} sinon.
func get_peer_info(peer_id: int) -> Dictionary:
	if _peers.has(peer_id):
		return (_peers[peer_id] as Dictionary).duplicate()
	if _mode == Mode.CLIENT and peer_id == local_id():
		return {"name": _profile_name, "token": _profile_token}
	return {}


# --- RPC -------------------------------------------------------------------------------------------

## Présentation d'un pair (client → serveur, aussi appelée en local par le solo et l'hôte).
@rpc("any_peer", "call_local", "reliable")
func _req_hello(player_name: String, token: String) -> void:
	if not Net.is_server():
		push_warning("Net._req_hello : reçu hors serveur (pair %d), ignoré" % Net.sender_id())
		return
	var sender := Net.sender_id()
	var refusal := _register_peer(sender, player_name, token)
	if refusal != "":
		_reject(sender, refusal)


## Valide et enregistre un pair. Renvoie "" si accepté (peer_joined émis), sinon le motif de refus à montrer au
## pair (""-vide aussi pour un doublon ou un cas ignoré : voir les avertissements). Séparée de _req_hello pour
## être testable sans second pair réel.
func _register_peer(sender: int, player_name: String, token: String) -> String:
	if _mode == Mode.NONE:
		push_warning("Net._req_hello : aucune session serveur (pair %d)" % sender)
		return ""
	if _peers.has(sender):
		push_warning("Net._req_hello : pair %d déjà présenté, ignoré" % sender)
		return ""
	if sender == 1 and _mode == Mode.DEDICATED:
		push_warning("Net._req_hello : le serveur dédié n'a pas de joueur local")
		return ""
	if not _valid_token(token):
		push_warning("Net._req_hello : jeton invalide du pair %d" % sender)
		return "Profil invalide : jeton refusé par le serveur."
	for info: Dictionary in _peers.values():
		if String(info["token"]).to_lower() == token.to_lower():
			push_warning("Net._req_hello : jeton déjà connecté (pair %d)" % sender)
			return "Ce profil est déjà connecté sur ce serveur."
	var record := {"name": _clean_name(player_name, sender), "token": token}
	_peers[sender] = record
	peer_joined.emit(sender, record.duplicate())
	return ""


## Refus de connexion (serveur → client) ; la déconnexion suit.
@rpc("authority", "call_local", "reliable")
func _cl_rejected(reason: String) -> void:
	_reject_reason = reason


# --- Interne : démarrage et fin de session ---------------------------------------------------------

## Serveur dédié (« --server », appelé par Main) : hôte sans joueur local.
func start_dedicated(port: int = DEFAULT_PORT) -> Error:
	if not _can_start("start_dedicated"):
		return ERR_ALREADY_IN_USE
	return _start_enet_server(port, Mode.DEDICATED)


func _start_enet_server(port: int, mode: Mode) -> Error:
	if not _valid_port(port):
		push_warning("Net : port invalide (%d)" % port)
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var max_clients := MAX_PLAYERS if mode == Mode.DEDICATED else MAX_PLAYERS - 1
	var err := peer.create_server(port, max_clients)
	if err != OK:
		push_warning("Net : impossible d'ouvrir le port %d (%s)" % [port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	return _begin_server_session(mode)


func _begin_server_session(mode: Mode) -> Error:
	_mode = mode
	_peers.clear()
	WorldState.clear()   # aucun état d'une session précédente
	var err := Game.open_world()
	if err != OK:
		_mode = Mode.NONE
		_reset_peer()
		return err
	Save.load_world()
	session_started.emit(true)
	if mode != Mode.DEDICATED:
		_req_hello.rpc_id(1, _profile_name, _profile_token)
		if not _peers.has(1):
			push_error("Net : le joueur local n'a pas pu être enregistré")
			_end_session("Le joueur local n'a pas pu être enregistré.")
			return ERR_CANT_CREATE
	return OK


func _end_session(reason: String) -> void:
	if _mode == Mode.NONE:
		return
	_mode = Mode.NONE
	_peers.clear()
	_reset_peer()
	Game.close_world()
	WorldState.clear()
	session_ended.emit(reason)


## Ferme le pair réseau et rend le pair hors-ligne (id 1, serveur) : état neutre, celui des tests.
func _reset_peer() -> void:
	var old := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if old != null and not (old is OfflineMultiplayerPeer):
		old.close()


func _can_start(what: String) -> bool:
	if _mode != Mode.NONE:
		push_warning("Net.%s : une session est déjà active" % what)
		return false
	return true


func _reject(peer_id: int, reason: String) -> void:
	if peer_id == local_id():
		push_error("Net : joueur local refusé — %s" % reason)
		return
	_cl_rejected.rpc_id(peer_id, reason)
	get_tree().create_timer(KICK_DELAY_S).timeout.connect(_kick.bind(peer_id))


func _kick(peer_id: int) -> void:
	var peer := multiplayer.multiplayer_peer
	if _mode == Mode.NONE or peer is OfflineMultiplayerPeer:
		push_warning("Net._kick : pair %d non déconnecté (pas de session réseau)" % peer_id)
		return
	if peer_id in multiplayer.get_peers():
		peer.disconnect_peer(peer_id)


# --- Interne : signaux de MultiplayerAPI -----------------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	if _mode == Mode.NONE or not is_server():
		push_warning("Net : pair %d connecté hors session serveur, ignoré" % peer_id)
		return
	get_tree().create_timer(HELLO_TIMEOUT_S).timeout.connect(_check_hello.bind(peer_id))


func _check_hello(peer_id: int) -> void:
	if _mode == Mode.NONE or not is_server() or _peers.has(peer_id):
		return
	if peer_id in multiplayer.get_peers():
		push_warning("Net : pair %d sans présentation après %.0f s, déconnecté" % [peer_id, HELLO_TIMEOUT_S])
		_kick(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if _mode == Mode.NONE or not is_server():
		return
	if not _peers.has(peer_id):
		return
	peer_left.emit(peer_id)
	_peers.erase(peer_id)


func _on_connected_to_server() -> void:
	if _mode != Mode.CLIENT:
		return
	session_started.emit(false)
	_req_hello.rpc_id(1, _profile_name, _profile_token)


func _on_connection_failed() -> void:
	if _mode != Mode.CLIENT:
		return
	push_warning("Net : connexion à %s échouée" % _join_target)
	_end_session("Impossible de joindre le serveur %s." % _join_target)


func _on_server_disconnected() -> void:
	if _mode != Mode.CLIENT:
		return
	var reason := _reject_reason if _reject_reason != "" else "Connexion au serveur perdue."
	push_warning("Net : déconnecté du serveur — %s" % reason)
	_end_session(reason)


# --- Interne : profil local ------------------------------------------------------------------------

## Lit (ou crée une fois) le profil local. Faux si le fichier ne peut pas être écrit.
func _ensure_profile() -> bool:
	if _profile_token != "":
		return true
	var cfg := ConfigFile.new()
	var err := cfg.load(_profile_path)
	if err == OK:
		_profile_name = str(cfg.get_value(PROFILE_SECTION, "name", ""))
		_profile_token = str(cfg.get_value(PROFILE_SECTION, "token", ""))
		if _valid_token(_profile_token):
			return true
		push_error("Net : jeton invalide dans %s, nouveau jeton créé" % _profile_path)
	elif err != ERR_FILE_NOT_FOUND:
		push_error("Net : profil %s illisible (%s), nouveau profil créé" % [_profile_path, error_string(err)])
	_profile_token = Crypto.new().generate_random_bytes(TOKEN_BYTES).hex_encode()
	return _save_profile()


func _save_profile() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value(PROFILE_SECTION, "name", _profile_name)
	cfg.set_value(PROFILE_SECTION, "token", _profile_token)
	var err := cfg.save(_profile_path)
	if err != OK:
		push_error("Net : écriture du profil %s impossible (%s)" % [_profile_path, error_string(err)])
		return false
	return true


## Nom du joueur local (menu principal) ; enregistré dans le profil.
func get_player_name() -> String:
	_ensure_profile()
	return _profile_name


## Change le nom du joueur local (tronqué à MAX_NAME_LENGTH) et l'écrit dans le profil ; faux si l'écriture échoue.
## Pris en compte à la prochaine session (envoyé dans _req_hello).
func set_player_name(player_name: String) -> bool:
	if not _ensure_profile():
		return false
	_profile_name = player_name.strip_edges().left(MAX_NAME_LENGTH)
	return _save_profile()


## Oublie le profil en mémoire (tests : changement de _profile_path).
func _forget_profile() -> void:
	_profile_name = ""
	_profile_token = ""


# --- Interne : utilitaires -------------------------------------------------------------------------

func _clean_name(player_name: String, peer_id: int) -> String:
	var clean := ""
	for c in player_name.strip_edges():
		if c.unicode_at(0) >= 32:
			clean += c
	clean = clean.left(MAX_NAME_LENGTH)
	return clean if clean != "" else "Joueur %d" % peer_id


func _valid_token(token: String) -> bool:
	if token.length() != TOKEN_BYTES * 2:
		return false
	for c in token:
		if not ("0123456789abcdefABCDEF".contains(c)):
			return false
	return true


func _valid_port(port: int) -> bool:
	return port >= 1 and port <= 65535


func _cmdline_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""
