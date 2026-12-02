# Rôle : tests du menu pause comme point d'entrée (boutons Livre, Journal des quêtes, Carte avec la touche actuelle),
# du bouton « Menu » du HUD et de son aide des touches, et du journal des quêtes complet (quest_log_toggle) — ARCHI
# §4.6, §8.1, §9.2.
# Exécution : lanceur de tests headless (hud.tscn complet, joueur remplacé par des doublures ; serveur, pair hors-ligne
# id 1 pour le journal des quêtes ; fichier de réglages temporaire).
extends TestCase

const FakeBook := preload("res://tests/ui/fake_book.gd")
const FakeParts := preload("res://tests/ui/fake_parts.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")
const Doubles := preload("res://tests/quests/quest_doubles.gd")
const TMP := "user://test_hub_settings.cfg"
const PEER := 1

var _hud: CanvasLayer
var _book: FakeBook
var _equipment: Equipment
var _health: Health
var _targets: FakeParts.FakeTargets
var _melee: FakeParts.FakeMelee
var _pause: Control
var _blocking: Array[bool] = []
var _old_path: String
var _quest_player: Player


func before_each() -> void:
	_old_path = Settings.settings_path
	Settings.settings_path = TMP
	Settings.reset_defaults()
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
	_pause.set("leave_session", func() -> void: pass)
	_pause.set("quit_game", func() -> void: pass)
	Events.ui_blocking_changed.connect(_on_blocking)


func after_each() -> void:
	Events.ui_blocking_changed.disconnect(_on_blocking)
	_hud.call("_bind_parts", null, null, null, null, null, Callable(), Callable())
	_hud.free()
	for n: Node in [_book, _equipment, _health, _targets, _melee]:
		n.free()
	if _quest_player != null:
		Quests._player_source = Callable()
		Quests._context_source = Callable()
		Quests.forget(PEER)
		Quests._cl_log([])
		_quest_player.free()
		_quest_player = null
	Settings.reset_defaults()
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	Settings.settings_path = _old_path


func _on_blocking(b: bool) -> void:
	_blocking.append(b)


func _press(action: StringName) -> bool:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return bool(_hud.call("_handle_input", e))


func _hub_button(node_name: String) -> Button:
	var b := _pause.find_child(node_name, true, false) as Button
	assert_not_null(b, "bouton " + node_name)
	return b


func _click(node_name: String) -> void:
	var b := _hub_button(node_name)
	if b != null:
		b.pressed.emit()


func _key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	return k


func _journal() -> Control:
	return _hud.get_node("QuestJournal") as Control


func _map() -> Control:
	return _hud.get_node("MapUI") as Control


func _book_ui() -> Control:
	return _hud.get_node("BookUI") as Control


func _hud_menu() -> Control:
	return _hud.get_node("HudMenu") as Control


# --- Menu pause : boutons à touche ----------------------------------------------------------------

func test_hub_buttons_show_current_keys() -> void:
	assert_eq(_hub_button("BookButton").text, "Livre  [B]")
	assert_eq(_hub_button("JournalButton").text, "Journal des quêtes  [J]")
	assert_eq(_hub_button("MapButton").text, "Carte  [M]")
	assert_eq(_hub_button("ResumeButton").text, "Reprendre  [%s]" % Settings.get_binding_text(&"ui_cancel"))
	assert_not_null(_hub_button("OptionsButton"), "Options toujours là")
	assert_not_null(_hub_button("QuitButton"))


func test_hub_texts_follow_rebind() -> void:
	Settings.rebind(&"map_toggle", _key(KEY_N))
	assert_eq(_hub_button("MapButton").text, "Carte  [N]", "après remappage")
	Settings.rebind(&"quest_log_toggle", _key(KEY_B))      # B appartenait à book_browse : échange
	assert_eq(_hub_button("JournalButton").text, "Journal des quêtes  [B]")
	assert_eq(_hub_button("BookButton").text, "Livre  [J]", "l'action qui perd sa touche est relue aussi")
	var lines: Array[String] = _hud_menu().call(&"get_help_lines")
	assert_true(lines.has("N Carte"), "aide du HUD à jour (%s)" % [lines])
	assert_true(lines.has("B Journal des quêtes"), "aide du HUD à jour (%s)" % [lines])
	Settings.reset_defaults()
	assert_eq(_hub_button("MapButton").text, "Carte  [M]", "touches par défaut")


# --- Menu pause : chaque bouton ouvre son panneau, par le chemin des touches -------------------------

func test_map_button_opens_map_and_closes_hub() -> void:
	_press(&"ui_cancel")
	assert_true(_pause.call(&"is_open"), "Échap : menu pause")
	_click("MapButton")
	assert_true(_map().call(&"is_open"), "Carte ouverte")
	assert_false(_pause.call(&"is_open"), "menu pause fermé")
	assert_true(Events.is_ui_blocking(), "curseur toujours libre")
	assert_eq(_blocking, [true] as Array[bool], "aucun à-coup du curseur entre la pause et la carte")
	_press(&"ui_cancel")
	assert_false(_map().call(&"is_open"), "Échap ferme la carte…")
	assert_false(_pause.call(&"is_open"), "… et rend le jeu (pas de retour au menu)")
	assert_eq(_blocking, [true, false] as Array[bool], "curseur rendu au jeu")


func test_journal_button_opens_journal_and_closes_hub() -> void:
	_press(&"ui_cancel")
	_click("JournalButton")
	assert_true(_journal().call(&"is_open"), "journal ouvert")
	assert_false(_pause.call(&"is_open"))
	assert_eq(_blocking, [true] as Array[bool])
	_press(&"ui_cancel")
	assert_false(_journal().call(&"is_open"), "Échap ferme le journal")
	assert_false(Events.is_ui_blocking())


func test_book_button_opens_full_book_and_closes_hub() -> void:
	_press(&"ui_cancel")
	_click("BookButton")
	assert_true(bool(_book_ui().call(&"is_browsing")), "livre complet ouvert")
	await wait_frames(1)
	assert_false((_hud_menu().call(&"get_button") as Button).visible, "le livre complet couvre l'écran : bouton masqué")
	assert_true(_hud.get_node("QuestLog").get_index() < _book_ui().get_index(), "résumé des quêtes sous le livre")
	assert_eq(_book.calls, ["set_open:true"], "le livre s'ouvre, comme avec B")
	assert_false(_pause.call(&"is_open"))
	assert_eq(_blocking, [true] as Array[bool])
	_press(&"ui_cancel")
	assert_false(bool(_book_ui().call(&"is_browsing")), "Échap ferme le livre complet")
	assert_false(Events.is_ui_blocking())
	await wait_frames(1)
	assert_true((_hud_menu().call(&"get_button") as Button).visible, "bouton de retour")


func test_panel_key_with_hub_open_goes_through_hub() -> void:
	_press(&"ui_cancel")
	assert_true(_press(&"map_toggle"), "M consommée")
	assert_true(_map().call(&"is_open"), "M dans le menu pause : la carte s'ouvre")
	assert_false(_pause.call(&"is_open"), "et le menu se ferme")
	_press(&"ui_cancel")
	_press(&"ui_cancel")
	_press(&"book_browse")
	assert_true(bool(_book_ui().call(&"is_browsing")), "B dans le menu pause : livre complet")
	assert_false(_pause.call(&"is_open"), "plus de livre caché sous la pause")


func test_hub_buttons_inert_while_dead() -> void:
	_press(&"ui_cancel")
	Events.death_screen_requested.emit({"tavern": "", "cemetery": "Blémont", "timeout_s": 15})
	assert_false(_pause.call(&"is_open"), "la mort ferme le menu")
	_pause.emit_signal(&"panel_requested", &"map_toggle")
	assert_false(_map().call(&"is_open"), "écran de mort prioritaire : aucun panneau")
	_press(&"quest_log_toggle")
	assert_false(_journal().call(&"is_open"), "ni par la touche")
	(_hud_menu().call(&"get_button") as Button).pressed.emit()
	assert_false(_pause.call(&"is_open"), "ni le menu par le bouton du HUD")
	Events.death_screen_closed.emit()


# --- Bouton « Menu » du HUD -----------------------------------------------------------------------

func test_hud_menu_button_opens_hub() -> void:
	var button := _hud_menu().call(&"get_button") as Button
	assert_eq(button.text, "Menu (%s)" % Settings.get_binding_text(&"ui_cancel"))
	assert_eq(button.focus_mode, Control.FOCUS_NONE, "jamais de focus : Espace ne le déclenche pas")
	assert_true(_hud_menu().get_index() > _map().get_index(), "au-dessus de la carte : cliquable curseur libre")
	assert_true(_hud_menu().get_index() < _pause.get_index(), "sous le menu pause")
	assert_true(_hud_menu().get_index() < _hud.get_node("DeathScreen").get_index(), "sous l'écran de mort")
	button.pressed.emit()
	assert_true(_pause.call(&"is_open"), "le bouton ouvre le menu")
	assert_eq(_blocking, [true] as Array[bool])
	_press(&"ui_cancel")
	assert_false(_pause.call(&"is_open"))


func test_hud_menu_button_over_open_panel() -> void:
	assert_true(_hud_menu().call(&"is_help_shown"), "aide visible en jeu")
	_press(&"map_toggle")
	assert_true(_map().call(&"is_open"))
	assert_false(_hud_menu().call(&"is_help_shown"), "aide masquée sur un panneau ouvert (le bouton reste)")
	(_hud_menu().call(&"get_button") as Button).pressed.emit()
	assert_false(_map().call(&"is_open"), "le panneau ouvert se ferme")
	assert_true(_pause.call(&"is_open"), "le menu s'ouvre")
	assert_eq(_blocking, [true] as Array[bool], "curseur libre sans interruption")
	_press(&"ui_cancel")
	assert_eq(_blocking, [true, false] as Array[bool])
	assert_true(_hud_menu().call(&"is_help_shown"), "aide de retour en jeu")


func test_hud_help_lists_main_keys() -> void:
	var lines: Array[String] = _hud_menu().call(&"get_help_lines")
	for expected: String in ["E Interagir", "Clic droit Sortir le livre", "B Livre complet", "J Journal des quêtes",
			"M Carte"]:
		assert_true(lines.has(expected), "aide : %s (%s)" % [expected, lines])


# --- Journal des quêtes complet -------------------------------------------------------------------

func test_quest_log_toggle_action_defaults_to_j() -> void:
	assert_true(Settings.get_remappable_actions().has(&"quest_log_toggle"), "réassignable")
	assert_eq(Settings.get_binding_text(&"quest_log_toggle"), "J")
	for action: StringName in Settings.get_remappable_actions():
		if action != &"quest_log_toggle":
			assert_true(Settings.get_binding_text(action) != "J", "J libre par ailleurs (%s)" % action)


func test_journal_key_toggles_and_respects_other_panels() -> void:
	assert_true(_press(&"quest_log_toggle"), "J consommée")
	assert_true(_journal().call(&"is_open"), "J ouvre le journal")
	assert_eq(_blocking, [true] as Array[bool], "curseur libre (source &\"quest_journal\")")
	_press(&"book_browse")
	assert_false(bool(_book_ui().call(&"is_browsing")), "pas de livre complet par-dessus le journal")
	_press(&"map_toggle")
	assert_false(_map().call(&"is_open"), "pas de carte par-dessus le journal")
	_book.is_open = true
	_press(&"card_slot_1")
	assert_true(_book.calls.is_empty(), "curseur libre : entrées de jeu coupées")
	_book.is_open = false
	_press(&"quest_log_toggle")
	assert_false(_journal().call(&"is_open"), "J referme le journal")
	assert_eq(_blocking, [true, false] as Array[bool])
	Events.set_ui_blocking(&"t_autre", true)
	_press(&"quest_log_toggle")
	assert_false(_journal().call(&"is_open"), "un autre panneau à curseur libre est ouvert : pas de journal")
	Events.set_ui_blocking(&"t_autre", false)


func test_journal_close_button() -> void:
	_press(&"quest_log_toggle")
	(_journal().find_child("CloseButton", true, false) as Button).pressed.emit()
	assert_false(_journal().call(&"is_open"), "« Fermer »")
	assert_false(Events.is_ui_blocking())


func test_journal_lists_visible_quests_not_hidden() -> void:
	Quests.forget(PEER)
	_quest_player = Doubles.make_player(PEER)
	Quests._player_source = func(id: int) -> Player: return _quest_player if id == PEER else null
	Quests._context_source = func(_id: int) -> Dictionary: return {"night": false, "site": &"", "area": &""}
	_quest(&"test_hub_q_hidden", 1, true)
	_quest(&"test_hub_q_active", 3, false)
	_quest(&"test_hub_q_done", 1, false)
	Quests.start_quest(PEER, &"test_hub_q_hidden")
	Quests.start_quest(PEER, &"test_hub_q_active")
	Quests.start_quest(PEER, &"test_hub_q_done")
	Events.emit_game(&"test_hub_ping", PEER, {})
	assert_eq(Quests.get_state(PEER, &"test_hub_q_done"), &"done", "quête d'un objectif terminée")
	assert_eq(Quests.get_state(PEER, &"test_hub_q_hidden"), &"done", "cachée avancée côté serveur")
	_press(&"quest_log_toggle")
	var titles: Array[String] = _journal().call(&"get_shown_titles")
	assert_eq(titles, ["Titre test_hub_q_active", "Titre test_hub_q_done"] as Array[String],
			"en cours puis terminées, sans la cachée")
	var text := _all_text(_journal())
	assert_true(text.contains("En cours (1)") and text.contains("Terminées (1)"), "rubriques")
	assert_true(text.contains("Description test_hub_q_active"), "description")
	assert_true(text.contains("objectif test_hub_q_active  1/3"), "progression de l'objectif")
	assert_false(text.contains("test_hub_q_hidden"), "rien de la quête cachée")
	Events.emit_game(&"test_hub_ping", PEER, {})
	assert_true(_all_text(_journal()).contains("objectif test_hub_q_active  2/3"), "mis à jour ouvert")


func test_journal_empty_message() -> void:
	Quests._cl_log([])
	_press(&"quest_log_toggle")
	assert_true(_all_text(_journal()).contains("Aucune quête en cours"), "message d'attente")


func _quest(id: StringName, count: int, hidden: bool) -> void:
	var o := QuestObjective.new()
	o.text = "objectif %s" % id
	o.event = &"test_hub_ping"
	o.count = count
	var q := QuestDef.new()
	q.id = id
	q.title = "Titre %s" % id
	q.description = "Description %s" % id
	q.hidden = hidden
	q.objectives = [o] as Array[QuestObjective]
	Db.register_test_def(q)


func _all_text(root: Node) -> String:
	var parts: PackedStringArray = []
	for n: Node in root.find_children("*", "Label", true, false):
		parts.append((n as Label).text)
	return "\n".join(parts)
