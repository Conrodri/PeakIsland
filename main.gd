# Rôle : point d'entrée — menu principal, ou serveur dédié si --server ; bascule menu ↔ HUD selon la session — ARCHI §3, §4.3.
# Exécution : les deux. Ligne de commande : « --server » (serveur dédié sans joueur local), « --port=<n> » (port du
# serveur dédié, défaut Net.DEFAULT_PORT). Acceptés avant ou après « -- ».
extends Node

const MENU_SCENE := preload("res://ui/menu/main_menu.tscn")
const HUD_SCENE_PATH := "res://ui/hud/hud.tscn"

var _menu: Control
var _hud: Node


func _ready() -> void:
	Net.session_started.connect(_on_session_started)
	Net.session_ended.connect(_on_session_ended)
	if _has_arg("--server"):
		_start_dedicated.call_deferred()
	else:
		_show_menu("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and Net.is_active():
		Net.leave()   # sauvegarde côté serveur, déconnexion propre côté client


func _start_dedicated() -> void:
	var port := Net.DEFAULT_PORT
	var port_arg := _arg_value("--port=")
	if port_arg != "":
		if not port_arg.is_valid_int():
			push_error("Main : --port invalide (« %s »)" % port_arg)
			get_tree().quit(1)
			return
		port = port_arg.to_int()
	var err := Net._start_dedicated(port)
	if err != OK:
		push_error("Main : démarrage du serveur dédié impossible sur le port %d (%s)" % [port, error_string(err)])
		get_tree().quit(1)
		return
	print("Serveur dédié PeakIsland à l'écoute sur le port %d" % port)


func _on_session_started(_is_server: bool) -> void:
	_free_menu()
	if Net.is_dedicated():
		return
	var packed := load(HUD_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Main : HUD illisible (%s)" % HUD_SCENE_PATH)
		return
	_hud = packed.instantiate()
	add_child(_hud)


func _on_session_ended(reason: String) -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.queue_free()
	_hud = null
	if _has_arg("--server"):
		print("Serveur dédié arrêté. %s" % reason)
		get_tree().quit()
		return
	Events.clear_ui_blocking()   # les panneaux du HUD libéré ne rendront pas leur source
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_menu(reason)


func _show_menu(message: String) -> void:
	_free_menu()
	_menu = MENU_SCENE.instantiate() as Control
	add_child(_menu)
	if message != "":
		_menu.call(&"show_error", message)


func _free_menu() -> void:
	if _menu != null and is_instance_valid(_menu):
		_menu.queue_free()
	_menu = null


func _has_arg(flag: String) -> bool:
	return flag in OS.get_cmdline_args() or flag in OS.get_cmdline_user_args()


func _arg_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""
