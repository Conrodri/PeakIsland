# Rôle : tests de l'écran de mort et des messages du HUD — ARCHI §8.2, §4.1.
# Exécution : lanceur de tests headless.
extends TestCase

const DeathScreenScript := preload("res://ui/hud/death_screen.gd")
const ToastScript := preload("res://ui/hud/toast.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")

var _screen: DeathScreenScript
var _choices: Array[StringName] = []


func before_each() -> void:
	_screen = (load("res://ui/hud/death_screen.tscn") as PackedScene).instantiate() as DeathScreenScript
	add_child(_screen)
	_screen.bind(_record)


func _record(choice: StringName) -> void:
	_choices.append(choice)


func test_hidden_until_requested() -> void:
	assert_false(_screen.is_open())
	assert_false(_screen._overlay.visible)


func test_tavern_disabled_without_rest_site() -> void:
	Events.death_screen_requested.emit({"tavern": "", "cemetery": "Blémont", "timeout_s": 15})
	assert_true(_screen.is_open(), "écran affiché")
	assert_true(_screen._overlay.visible)
	assert_true(_screen._tavern_button.disabled, "taverne grisée sans repos")
	assert_true(_screen._tavern_note.text.begins_with("Indisponible"), "explication affichée")
	assert_eq(_screen._cemetery_button.text, "Cimetière de Blémont")
	assert_true(_screen._cemetery_note.text.contains("50 %"), "PV du cimetière indiqués")
	assert_true(_screen._countdown.text.contains("15"), "compte à rebours (%s)" % _screen._countdown.text)
	Events.death_screen_closed.emit()
	assert_false(_screen.is_open())


func test_choice_calls_request_respawn() -> void:
	var closed: Array[int] = [0]
	var cb := func() -> void: closed[0] += 1
	Events.death_screen_closed.connect(cb)
	Events.death_screen_requested.emit({"tavern": "Port-Goujon", "cemetery": "Port-Goujon", "timeout_s": 15})
	assert_false(_screen._tavern_button.disabled, "taverne disponible")
	assert_eq(_screen._tavern_button.text, "Taverne de Port-Goujon")
	assert_true(_screen._tavern_note.text.contains("100 %"))
	_screen._tavern_button.pressed.emit()
	assert_eq(_choices, [&"tavern"], "Player.request_respawn(&\"tavern\")")
	assert_false(_screen.is_open(), "fermé après le choix")
	assert_eq(closed[0], 1, "death_screen_closed émis une fois")
	Events.death_screen_closed.disconnect(cb)


func test_countdown_closes_screen() -> void:
	Events.death_screen_requested.emit({"tavern": "", "cemetery": "Rocaille", "timeout_s": 1})
	await wait_seconds(1.3)
	assert_false(_screen.is_open(), "échéance : fermé (le serveur applique le cimetière)")
	assert_true(_choices.is_empty(), "aucun choix inventé par le client")


func test_toast_messages() -> void:
	Fixtures.register_basic()
	var toast := (load("res://ui/hud/toast.tscn") as PackedScene).instantiate() as ToastScript
	add_child(toast)
	Events.toast.emit("Bonjour")
	Events.card_obtained_local.emit(&"t_pain", 2)
	assert_eq(toast.message_count(), 2, "un message par événement")
	var last := (toast._list.get_child(1) as PanelContainer).get_child(0) as Label
	assert_eq(last.text, "Carte obtenue : Pain d'essai ×2")
