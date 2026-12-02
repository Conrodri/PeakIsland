# Rôle : tests des entrées du HUD — touches 1 à 9, clic gauche, molette, clic droit, attaque livre fermé,
# livre complet (B) et arbitre d'Échap dans l'ordre d'ARCHI §8.1.
# Exécution : lanceur de tests headless (hud.tscn complet, joueur remplacé par des doublures).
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
var _monster: Monster
var _closes: Array[int] = [0]
var _options: Array[int] = [0]


func before_each() -> void:
	Fixtures.register_basic()
	_book = FakeBook.new()
	_book.favorites = [&"t_caillou", &"t_hache"]
	_book.add_test_stack(1, &"t_caillou", 3)
	_equipment = Equipment.new()
	_health = Health.new()
	_health.hp = 100.0
	_targets = FakeParts.FakeTargets.new()
	_melee = FakeParts.FakeMelee.new()
	_hud = (load("res://ui/hud/hud.tscn") as PackedScene).instantiate() as CanvasLayer
	add_child(_hud)
	_hud.call("_bind_parts", _book, _equipment, _health, _targets, _melee, _aim, Callable())
	Events.ui_close_requested.connect(_on_close_requested)
	Events.options_open_requested.connect(_on_options_requested)


func after_each() -> void:
	Events.ui_close_requested.disconnect(_on_close_requested)
	Events.options_open_requested.disconnect(_on_options_requested)
	_hud.call("_bind_parts", null, null, null, null, null, Callable(), Callable())
	_hud.free()
	for n: Node in [_book, _equipment, _health, _targets, _melee]:
		n.free()
	if _monster != null:
		_monster.free()


func _aim() -> Dictionary:
	return {"origin": Vector3.ZERO, "dir": Vector3.FORWARD}


func _on_close_requested() -> void:
	_closes[0] += 1


func _on_options_requested() -> void:
	_options[0] += 1


func _press(action: StringName) -> bool:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return bool(_hud.call("_handle_input", e))


func test_slot_key_launches_when_open() -> void:
	_book.is_open = true
	assert_true(_press(&"card_slot_2"), "entrée consommée")
	assert_eq(_book.calls, ["use_slot:1"], "card_slot_2 livre ouvert → use_slot(1)")


func test_slot_key_does_nothing_when_closed() -> void:
	_press(&"card_slot_2")
	assert_true(_book.calls.is_empty(), "livre fermé : aucune demande (%s)" % [_book.calls])


func test_left_click_and_wheel_when_open() -> void:
	_book.is_open = true
	_book.selected_slot = 4
	_press(&"card_use")
	_press(&"card_next")
	_press(&"card_prev")
	assert_eq(_book.calls, ["use_slot:4", "select_step:1", "select_step:-1"])
	assert_true(_melee.attacks.is_empty(), "livre ouvert : le clic gauche ne frappe pas")


func test_left_click_attacks_when_closed() -> void:
	_targets.target = _new_monster()
	_press(&"attack")
	assert_eq(_melee.attacks.size(), 1, "livre fermé : attaque de l'arme")
	assert_true(_melee.attacks[0].is_equal_approx(Vector3.FORWARD), "direction de Player.get_aim()")
	assert_eq(_melee.target_ids[0], 7, "cible du TargetSelector transmise")
	assert_true(_book.calls.is_empty(), "aucune carte lancée")


func test_right_click_toggles_book() -> void:
	_press(&"book_toggle")
	assert_eq(_book.calls, ["set_open:true"])
	_book.is_open = true
	_press(&"book_toggle")
	assert_eq(_book.calls[1], "set_open:false")


func test_browse_opens_book_frees_cursor_and_keeps_book_open() -> void:
	var blocking: Array[bool] = []
	var cb := func(b: bool) -> void: blocking.append(b)
	Events.ui_blocking_changed.connect(cb)
	_press(&"book_browse")
	var book_ui: Node = _hud.get_node("BookUI")
	assert_true(bool(book_ui.call("is_browsing")), "B ouvre le livre complet")
	assert_eq(_book.calls, ["set_open:true"], "livre fermé : il s'ouvre")
	assert_eq(blocking, [true], "curseur libéré")
	_book.is_open = true
	_press(&"card_slot_1")
	assert_eq(_book.calls.size(), 1, "curseur libre : touches de jeu coupées")
	Events.ui_close_requested.emit()
	assert_false(bool(book_ui.call("is_browsing")), "ui_close_requested ferme le livre complet")
	assert_eq(blocking, [true, false], "curseur recapturé")
	assert_eq(_book.calls.size(), 1, "le livre reste ouvert (aucune demande de fermeture)")
	_press(&"book_browse")
	_press(&"book_browse")
	assert_false(bool(book_ui.call("is_browsing")), "B referme le livre complet")
	Events.ui_blocking_changed.disconnect(cb)


func test_escape_arbiter_in_order() -> void:
	# (1) Panneau à curseur libre ouvert → ui_close_requested, rien d'autre.
	_targets.target = _new_monster()
	_book.is_open = true
	Events.ui_blocking_changed.emit(true)
	_press(&"ui_cancel")
	assert_eq(_closes[0], 1, "(1) ui_close_requested émis")
	assert_eq(_targets.cleared, 0, "(1) la cible reste")
	assert_true(_book.calls.is_empty(), "(1) le livre reste ouvert")
	Events.ui_blocking_changed.emit(false)
	# (2) Cible sélectionnée → abandonnée.
	_press(&"ui_cancel")
	assert_eq(_targets.cleared, 1, "(2) cible abandonnée")
	assert_true(_book.calls.is_empty(), "(2) le livre reste ouvert")
	# (3) Livre ouvert → fermé.
	_press(&"ui_cancel")
	assert_eq(_book.calls, ["set_open:false"], "(3) request_set_open(false)")
	assert_eq(_options[0], 0, "(3) pas d'options")
	# (4) Rien → menu pause (les Options s'ouvrent depuis lui).
	_book.is_open = false
	_press(&"ui_cancel")
	assert_true(bool(_hud.get_node("PauseMenu").call("is_open")), "(4) menu pause ouvert")
	assert_eq(_options[0], 0, "(4) pas d'options_open_requested")
	assert_eq(_closes[0], 1, "un seul ui_close_requested en tout")


func test_dead_player_inputs_ignored() -> void:
	Events.death_screen_requested.emit({"tavern": "", "cemetery": "Essai", "timeout_s": 15})
	_book.is_open = true
	_press(&"card_slot_1")
	_press(&"ui_cancel")
	assert_true(_book.calls.is_empty(), "écran de mort : ni lancer ni fermeture du livre")
	assert_eq(_options[0], 0, "écran de mort : Échap n'ouvre pas les options")
	Events.death_screen_closed.emit()


func _new_monster() -> Monster:
	if _monster == null:
		_monster = Monster.new()
	return _monster
