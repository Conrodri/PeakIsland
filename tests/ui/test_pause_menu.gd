# Rôle : tests du menu pause en jeu — Échap l'ouvre quand rien d'autre n'est ouvert et le referme, Options puis retour
# à la pause sans à-coup du curseur, confirmation de l'hôte avant de déconnecter les autres joueurs, fermeture à la
# mort — ARCHI §8.1, §9.2.
# Exécution : lanceur de tests headless (hud.tscn complet, joueur remplacé par des doublures ; quitter la session et le
# processus sont remplacés par des enregistreurs).
extends TestCase

const FakeBook := preload("res://tests/ui/fake_book.gd")
const FakeParts := preload("res://tests/ui/fake_parts.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")

var _hud: CanvasLayer
var _book: FakeBook
var _equipment: Equipment
var _health: Health
var _targets: FakeParts.FakeTargets
var _melee: FakeParts.FakeMelee
var _pause: Control
var _options: Control
var _calls: Array[String] = []
var _others: Array[int] = [0]
var _blocking: Array[bool] = []


func before_each() -> void:
	Fixtures.register_basic()
	_book = FakeBook.new()
	_equipment = Equipment.new()
	_health = Health.new()
	_health.hp = 100.0
	_targets = FakeParts.FakeTargets.new()
	_melee = FakeParts.FakeMelee.new()
	_hud = (load("res://ui/hud/hud.tscn") as PackedScene).instantiate() as CanvasLayer
	add_child(_hud)
	_hud.call("_bind_parts", _book, _equipment, _health, _targets, _melee, Callable(), Callable())
	_pause = _hud.get_node("PauseMenu") as Control
	_options = _hud.get_node("OptionsMenu") as Control
	_pause.set("leave_session", func() -> void: _calls.append("leave"))
	_pause.set("quit_game", func() -> void: _calls.append("quit"))
	_pause.set("count_other_players", func() -> int: return _others[0])
	Events.ui_blocking_changed.connect(_on_blocking)


func after_each() -> void:
	Events.ui_blocking_changed.disconnect(_on_blocking)
	_hud.call("_bind_parts", null, null, null, null, null, Callable(), Callable())
	_hud.free()
	for n: Node in [_book, _equipment, _health, _targets, _melee]:
		n.free()


func _on_blocking(b: bool) -> void:
	_blocking.append(b)


func _escape() -> void:
	var e := InputEventAction.new()
	e.action = &"ui_cancel"
	e.pressed = true
	_hud.call("_handle_input", e)


## Bouton du menu pause (ou des Options si in_options).
func _press(node_name: String, in_options: bool = false) -> void:
	var b := (_options if in_options else _pause).find_child(node_name, true, false) as Button
	assert_not_null(b, "bouton " + node_name)
	if b != null:
		b.pressed.emit()


func test_escape_opens_then_closes_pause() -> void:
	_escape()
	assert_true(_pause.call(&"is_open"), "Échap sans rien d'ouvert : menu pause")
	assert_true(_pause.visible)
	assert_false(_options.call(&"is_open"), "pas les Options directement")
	assert_eq(_blocking, [true] as Array[bool], "curseur libre (source &\"pause\")")
	assert_false(get_tree().paused, "l'arbre n'est jamais mis en pause (jeu en réseau)")
	_escape()
	assert_false(_pause.call(&"is_open"), "Échap referme la pause")
	assert_eq(_blocking, [true, false] as Array[bool], "curseur rendu au jeu")


func test_resume_button_closes() -> void:
	_escape()
	_press("ResumeButton")
	assert_false(_pause.call(&"is_open"))
	assert_false(Events.is_ui_blocking())


func test_escape_closes_book_before_pause() -> void:
	_book.is_open = true
	_escape()
	assert_false(_pause.call(&"is_open"), "le livre ouvert passe avant")
	assert_eq(_book.calls, ["set_open:false"])


func test_options_from_pause_return_to_pause() -> void:
	_escape()
	_press("OptionsButton")
	assert_true(_options.call(&"is_open"), "Options ouvertes")
	assert_false(_pause.visible, "pause masquée")
	assert_true(_pause.call(&"is_open"), "mais toujours ouverte (elle garde le curseur)")
	_escape()                                         # Échap ferme les Options, pas la pause
	assert_false(_options.call(&"is_open"))
	assert_true(_pause.call(&"is_open"), "la même pression d'Échap ne ferme pas la pause")
	await wait_frames(1)
	assert_true(_pause.visible, "retour à la pause")
	_press("OptionsButton")
	_press("CloseButton", true)                       # « Fermer » des Options
	await wait_frames(1)
	assert_true(_pause.visible, "retour à la pause après « Fermer »")
	assert_eq(_blocking, [true] as Array[bool], "aucun à-coup du curseur pendant les allers-retours")
	_escape()
	assert_false(_pause.call(&"is_open"))
	assert_eq(_blocking, [true, false] as Array[bool])


func test_quit_without_other_players_leaves_at_once() -> void:
	_escape()
	_press("MenuButton")
	assert_eq(_calls, ["leave"] as Array[String], "menu principal : Net.leave seul")
	_calls.clear()
	_press("QuitButton")
	assert_eq(_calls, ["leave", "quit"] as Array[String], "quitter le jeu : session quittée d'abord")


func test_host_with_players_confirms_in_panel() -> void:
	_others[0] = 2
	_escape()
	_press("QuitButton")
	assert_true(_calls.is_empty(), "rien avant la confirmation")
	var confirm := _pause.find_child("Confirm", true, false) as Control
	var main := _pause.find_child("Main", true, false) as Control
	assert_true(confirm.visible and not main.visible, "confirmation affichée dans le panneau")
	assert_true((confirm.find_child("Text", true, false) as Label).text.contains("2 autres joueurs"))
	_press("CancelButton")
	assert_true(main.visible and not confirm.visible, "Annuler : retour aux boutons")
	assert_true(_calls.is_empty())
	_press("QuitButton")
	_press("ConfirmButton")
	assert_eq(_calls, ["leave", "quit"] as Array[String], "confirmé : session quittée puis jeu quitté")
	_calls.clear()
	_others[0] = 1
	_press("MenuButton")
	assert_true(_calls.is_empty())
	_press("ConfirmButton")
	assert_eq(_calls, ["leave"] as Array[String], "vers le menu principal : sans quitter le processus")


func test_death_closes_pause_and_blocks_it() -> void:
	_escape()
	Events.death_screen_requested.emit({"tavern": "", "cemetery": "Blémont", "timeout_s": 15})
	assert_false(_pause.call(&"is_open"), "la mort ferme la pause")
	_escape()
	assert_false(_pause.call(&"is_open"), "écran de mort prioritaire : Échap n'ouvre rien")
	Events.death_screen_closed.emit()


func test_default_count_is_zero_without_session() -> void:
	var fresh: Control = (load("res://ui/pause/pause_menu.tscn") as PackedScene).instantiate()
	add_child(fresh)
	assert_eq(int((fresh.get("count_other_players") as Callable).call()), 0, "hors session (ou solo) : personne à prévenir")
	fresh.free()
