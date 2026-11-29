# Rôle : T18 — racine du test multijoueur à deux processus (lancé par tools/mp_test.ps1). La même scène tourne des
# deux côtés : le chemin /root/MpAutotest est identique, les RPC de pilotage du scénario s'y croisent. Le jeu réel
# (main.tscn : menu puis HUD à l'ouverture de session) tourne sous cette racine ; le rôle vient de la ligne de commande.
# Exécution : serveur hôte (--role=server, tests/mp/mp_server.gd, qui conduit le scénario) ou client
# (--role=client, tests/mp/mp_client.gd, qui exécute les étapes demandées). Headless.
# Arguments (après « -- ») :
#   --autotest                obligatoire (garde-fou : jamais lancé par erreur)
#   --role=server|client
#   --profile=<nom>           obligatoire : profil Net propre à ce processus (user://profile_<nom>.cfg, effacé à la fin)
#   --mp-port=<n>             client : port du serveur ; serveur : port d'écoute, 0 ou absent = port UDP libre
#   --ready-file=<chemin>     serveur : fichier où écrire le port une fois à l'écoute (attendu par mp_test.ps1)
#   --timeout=<s>             garde-fou global (défaut DEFAULT_TIMEOUT_S) : au-delà, le processus sort en erreur
# Sauvegardes : Save.save_dir = user://mp_saves_<pid>, propre au processus (user:// est partagé par les instances et
# par les worktrees qui testent en parallèle), effacé à la fin.
# RPC de pilotage (outillage de test, mêmes formes qu'ARCHI §7.2) : _cl_step (serveur → client : une étape) et
# _req_step_done (client → serveur : son résultat).
extends Node

const SERVER_SCRIPT := preload("res://tests/mp/mp_server.gd")
const CLIENT_SCRIPT := preload("res://tests/mp/mp_client.gd")
const LOG_SCRIPT := preload("res://tests/mp/mp_log.gd")
const MAIN_SCENE_PATH := "res://main.tscn"
const DEFAULT_TIMEOUT_S := 150.0
const QUIT_DELAY_S := 0.5               # laisse partir la déconnexion ENet avant de quitter

var log_capture: Logger
var is_server_role: bool = false
## Observé chez ce pair sur le joueur DISTANT (l'autre processus) : valeurs vues d'anim_state, de cast_card_id,
## et scènes tenues sous HandAnchor (scene_file_path).
var seen_anims: Dictionary = {}
var seen_cast_cards: Dictionary = {}
var seen_held: Dictionary = {}

var _role: Node
var _save_dir: String = ""
var _finishing: bool = false


func _ready() -> void:
	log_capture = LOG_SCRIPT.new()
	OS.add_logger(log_capture)
	if not has_flag("--autotest"):
		push_error("MpAutotest : --autotest absent, rien n'est lancé")
		get_tree().quit(2)
		return
	if arg_value("--profile=") == "":
		push_error("MpAutotest : --profile=<nom> obligatoire (profil propre au processus)")
		get_tree().quit(2)
		return
	_save_dir = "user://mp_saves_%d" % OS.get_process_id()
	Save.save_dir = _save_dir
	var role_name := arg_value("--role=")
	match role_name:
		"server":
			is_server_role = true
			_role = SERVER_SCRIPT.new()
		"client":
			_role = CLIENT_SCRIPT.new()
		_:
			push_error("MpAutotest : --role=server|client attendu (reçu « %s »)" % role_name)
			get_tree().quit(2)
			return
	var main_scene := load(MAIN_SCENE_PATH) as PackedScene
	if main_scene == null:
		push_error("MpAutotest : scène principale illisible (%s)" % MAIN_SCENE_PATH)
		get_tree().quit(2)
		return
	add_child(main_scene.instantiate())
	_role.name = "Role"
	add_child(_role)
	var timeout_s := DEFAULT_TIMEOUT_S
	var t := arg_value("--timeout=")
	if t.is_valid_float() and float(t) > 0.0:
		timeout_s = float(t)
	get_tree().create_timer(timeout_s).timeout.connect(_on_watchdog.bind(timeout_s))
	print("%s START pid=%d save_dir=%s profile=%s" % [prefix(), OS.get_process_id(), _save_dir, Net._profile_path])
	_role.call_deferred(&"run", self)


func prefix() -> String:
	return "MP_SERVER" if is_server_role else "MP_CLIENT"


func has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args() or flag in OS.get_cmdline_args()


func arg_value(arg_prefix: String) -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with(arg_prefix):
			return a.trim_prefix(arg_prefix)
	return ""


## Fin du processus : quitte la session, efface sauvegardes et profil de ce processus, sort avec ce code.
func finish(code: int, text: String) -> void:
	if _finishing:
		return
	_finishing = true
	print("%s %s (code %d)" % [prefix(), text, code])
	if Net.is_active():
		Net.leave()
	await get_tree().create_timer(QUIT_DELAY_S).timeout
	_cleanup()
	OS.remove_logger(log_capture)
	get_tree().quit(code)


func _on_watchdog(timeout_s: float) -> void:
	if _finishing:
		return
	push_error("MpAutotest : délai global de %.0f s dépassé (%s)" % [timeout_s, prefix()])
	finish(2, "TIMEOUT")


func _cleanup() -> void:
	_remove_dir_recursive(ProjectSettings.globalize_path(_save_dir))
	Save.save_dir = Save.DEFAULT_SAVE_DIR
	# Jamais le profil réel : --profile est obligatoire, le chemin est donc toujours user://profile_<nom>.cfg.
	if Net._profile_path != Net.PROFILE_PATH and FileAccess.file_exists(Net._profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Net._profile_path))


func _remove_dir_recursive(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	for sub: String in DirAccess.get_directories_at(abs_path):
		_remove_dir_recursive(abs_path.path_join(sub))
	for f: String in DirAccess.get_files_at(abs_path):
		DirAccess.remove_absolute(abs_path.path_join(f))
	DirAccess.remove_absolute(abs_path)


# --- Observation du joueur distant (les deux pairs) -------------------------------------------------

func _process(_delta: float) -> void:
	if not Net.is_active():
		return
	var remote: Player = null
	if multiplayer.is_server():
		for p: Player in Game.get_players():
			if not p.is_local():
				remote = p
	else:
		remote = Game.get_player(1)
	if remote == null:
		return
	seen_anims[String(remote.anim_state)] = true
	if remote.cast_card_id != &"":
		seen_cast_cards[String(remote.cast_card_id)] = true
	var anchor := remote.get_node_or_null("HandAnchor")
	if anchor != null:
		for c: Node in anchor.get_children():
			seen_held[c.scene_file_path] = true


func seen_report() -> Dictionary:
	return {"anims": seen_anims.keys(), "cast_cards": seen_cast_cards.keys(), "held": seen_held.keys()}


# --- RPC de pilotage ----------------------------------------------------------------------------------

## Serveur → client : exécuter une étape du scénario.
@rpc("authority", "call_remote", "reliable")
func _cl_step(step_id: int, step: String, args: Dictionary) -> void:
	if _role != null and _role.has_method(&"on_step"):
		_role.call(&"on_step", step_id, step, args)


## Client → serveur : résultat d'une étape.
@rpc("any_peer", "call_remote", "reliable")
func _req_step_done(step_id: int, result: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if _role != null and _role.has_method(&"on_step_done"):
		_role.call(&"on_step_done", multiplayer.get_remote_sender_id(), step_id, result)
