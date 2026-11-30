# Rôle : tests de Settings (rebind, échange, persistance, défauts, fichier corrompu) et de l'OptionsMenu — ARCHI §4.8.
extends TestCase

const TMP := "user://test_settings_t9b.cfg"

var _old_path: String


func before_each() -> void:
	_old_path = Settings.settings_path
	Settings.settings_path = TMP
	_remove_tmp()
	Settings.reset_defaults()


func after_each() -> void:
	Settings.reset_defaults()
	_remove_tmp()
	Settings.settings_path = _old_path


func _remove_tmp() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _key(code: Key, shift: bool = false) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.shift_pressed = shift
	return k


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var m := InputEventMouseButton.new()
	m.button_index = button
	return m


func test_default_texts() -> void:
	assert_eq(Settings.get_binding_text(&"book_toggle"), "Clic droit")
	assert_eq(Settings.get_binding_text(&"target_next"), "Tab")
	assert_eq(Settings.get_binding_text(&"target_prev"), "Maj+Tab")
	assert_eq(Settings.get_binding_text(&"card_prev"), "Molette haut")
	assert_eq(Settings.get_binding_text(&"card_next"), "Molette bas")
	assert_eq(Settings.get_binding_text(&"target_pick"), "Clic molette")
	assert_eq(Settings.get_binding_text(&"sprint"), "Maj")
	assert_eq(Settings.get_binding_text(&"jump"), "Espace")


func test_labels_cover_all_actions() -> void:
	for action in Settings.get_remappable_actions():
		assert_true(InputMap.has_action(action), "action InputMap " + action)
		assert_true(Settings.get_action_label(action) != String(action), "libellé français " + action)


func test_rebind_replaces_input_map() -> void:
	Settings.rebind(&"interact", _key(KEY_F))
	assert_eq(Settings.get_binding_text(&"interact"), "F")
	var evs := InputMap.action_get_events(&"interact")
	assert_eq(evs.size(), 1)
	assert_eq((evs[0] as InputEventKey).physical_keycode, KEY_F)


func test_rebind_swaps_with_holder() -> void:
	var got: Array = []
	Settings.bindings_changed.connect(func() -> void: got.append(true))
	Settings.rebind(&"interact", _key(KEY_B))      # B appartient à book_browse
	assert_eq(Settings.get_binding_text(&"interact"), "B")
	assert_eq(Settings.get_binding_text(&"book_browse"), "E", "échange : book_browse prend l'ancienne touche")
	assert_eq(got.size(), 1)


func test_rebind_mouse_swap() -> void:
	Settings.rebind(&"target_pick", _mouse(MOUSE_BUTTON_RIGHT))
	assert_eq(Settings.get_binding_text(&"target_pick"), "Clic droit")
	assert_eq(Settings.get_binding_text(&"book_toggle"), "Clic molette")


func test_shift_tab_distinct_from_tab() -> void:
	Settings.rebind(&"jump", _key(KEY_TAB))        # Tab = target_next ; Maj+Tab inchangé
	assert_eq(Settings.get_binding_text(&"jump"), "Tab")
	assert_eq(Settings.get_binding_text(&"target_next"), "Espace")
	assert_eq(Settings.get_binding_text(&"target_prev"), "Maj+Tab")


func test_attack_and_card_use_may_share_default() -> void:
	assert_eq(Settings.get_binding_text(&"attack"), "Clic gauche")
	assert_eq(Settings.get_binding_text(&"card_use"), "Clic gauche")
	Settings.rebind(&"attack", _key(KEY_R))
	assert_eq(Settings.get_binding_text(&"card_use"), "Clic gauche", "card_use inchangé")


func test_reload_finds_rebind() -> void:
	Settings.rebind(&"interact", _key(KEY_B))
	Settings.rebind(&"attack", _mouse(MOUSE_BUTTON_MIDDLE))
	# Simule un redémarrage : retour aux valeurs du projet en mémoire, puis relecture du fichier.
	Settings._restore_defaults()
	assert_eq(Settings.get_binding_text(&"interact"), "E")
	Settings.load_settings()
	assert_eq(Settings.get_binding_text(&"interact"), "B")
	assert_eq(Settings.get_binding_text(&"book_browse"), "E")
	assert_eq(Settings.get_binding_text(&"attack"), "Clic molette")


func test_reset_defaults() -> void:
	Settings.rebind(&"interact", _key(KEY_B))
	Settings.rebind(&"jump", _key(KEY_X))
	Settings.reset_defaults()
	assert_eq(Settings.get_binding_text(&"interact"), "E")
	assert_eq(Settings.get_binding_text(&"book_browse"), "B")
	assert_eq(Settings.get_binding_text(&"jump"), "Espace")
	# Et le fichier est réécrit aux valeurs par défaut.
	Settings._restore_defaults()
	Settings.rebind(&"interact", _key(KEY_B))
	Settings.reset_defaults()
	Settings.load_settings()
	assert_eq(Settings.get_binding_text(&"interact"), "E")


func test_corrupt_file_falls_back_and_rewrites() -> void:
	Settings.rebind(&"interact", _key(KEY_B))
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string("[bindings\n=== pas du cfg {{{\n")
	f.close()
	begin_expect_errors()
	Settings.load_settings()
	end_expect_errors(1)
	assert_eq(Settings.get_binding_text(&"interact"), "E")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TMP), OK, "fichier réécrit et lisible")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP + ".broken"))


func test_corrupt_file_kept_as_broken() -> void:
	var broken := TMP + ".broken"
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string("[bindings\n=== pas du cfg {{{\n")
	f.close()
	begin_expect_errors()
	Settings.load_settings()
	end_expect_errors(1)
	assert_true(FileAccess.file_exists(broken), "copie .broken conservée")
	assert_true(FileAccess.get_file_as_string(broken).contains("pas du cfg"), "contenu d'origine intact")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(broken))


func test_missing_section_keeps_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("autre", "x", 1)
	cfg.save(TMP)
	Settings.load_settings()   # avertissement seulement
	assert_eq(Settings.get_binding_text(&"interact"), "E")


func test_invalid_event_rejected() -> void:
	begin_expect_errors()
	Settings.rebind(&"interact", InputEventJoypadButton.new())
	Settings.rebind(&"inconnue", _key(KEY_F))
	end_expect_errors(2)
	assert_eq(Settings.get_binding_text(&"interact"), "E")


func test_options_menu_listens_and_rebinds() -> void:
	var menu: Control = load("res://ui/options/options_menu.tscn").instantiate()
	add_child(menu)
	var blocking: Array = []
	Events.ui_blocking_changed.connect(func(b: bool) -> void: blocking.append(b))
	Events.options_open_requested.emit()
	assert_true(menu.visible)
	menu.begin_listening(&"interact")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menu._input(esc)
	assert_eq(Settings.get_binding_text(&"interact"), "E", "Échap annule")
	menu.begin_listening(&"interact")
	var f := _key(KEY_F)
	f.pressed = true
	menu._input(f)
	assert_eq(Settings.get_binding_text(&"interact"), "F")
	Events.ui_close_requested.emit()
	assert_false(menu.visible)
	assert_eq(blocking, [true, false])


func test_binding_text_headless_is_physical_qwerty() -> void:
	# Sans clavier (headless) le libellé est celui de la touche physique ; sous Windows AZERTY il suit la disposition.
	assert_eq(Settings.get_binding_text(&"move_forward"), "W")
	var evs := InputMap.action_get_events(&"move_forward")
	assert_eq((evs[0] as InputEventKey).physical_keycode, KEY_W, "le raccourci reste physique")

# --- Jetons de touche {key:<action>} des textes affichés (dialogues du tuteur) ---------------------------------

func test_format_keys_replaces_tokens_with_current_bindings() -> void:
	assert_eq(Settings.format_keys("Ouvre le livre : {key:book_toggle}."), "Ouvre le livre : Clic droit.")
	assert_eq(Settings.format_keys("{key:target_next} puis {key:target_prev}"), "Tab puis Maj+Tab", "plusieurs jetons")
	assert_eq(Settings.format_keys("Sans jeton."), "Sans jeton.", "texte sans jeton inchangé")
	assert_eq(Settings.format_keys("{key:} et {key:a b}"), "{key:} et {key:a b}", "jeton mal formé laissé tel quel")


func test_format_keys_follows_rebind() -> void:
	Settings.rebind(&"book_toggle", _key(KEY_V))
	assert_eq(Settings.format_keys("Livre : {key:book_toggle}"), "Livre : V", "la touche réassignée est affichée")


func test_format_keys_unknown_action_is_bracketed() -> void:
	# Action inconnue : avertissement (pas une erreur) et jeton remplacé par « [action] », jamais affiché brut.
	assert_eq(Settings.format_keys("Appuie sur {key:action_fantome}."), "Appuie sur [action_fantome].")


func test_key_token_actions_lists_actions_in_order() -> void:
	assert_eq(Settings.key_token_actions("{key:interact}, {key:book_toggle} et {key:interact}"),
			[&"interact", &"book_toggle", &"interact"] as Array[StringName])
	assert_eq(Settings.key_token_actions("rien"), [] as Array[StringName])
