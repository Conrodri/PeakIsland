# Rôle : tests du menu Options en onglets — onglets générés depuis le schéma de Settings, widget → set_value,
# resynchronisation sur value_changed, curseurs enregistrés en fin de glissement, préréglage, taille de fenêtre grisée
# hors mode fenêtré, « Par défaut » par onglet — ARCHI §4.8, §9.2.
# Exécution : lanceur de tests headless ; fichier de réglages temporaire, valeurs remises par défaut après chaque test.
extends TestCase

const TMP := "user://test_options_menu.cfg"

var _old_path: String
var _menu: Control


func before_each() -> void:
	_old_path = Settings.settings_path
	Settings.settings_path = TMP
	_reset_all()
	_menu = (load("res://ui/options/options_menu.tscn") as PackedScene).instantiate() as Control
	add_child(_menu)


func after_each() -> void:
	_menu.free()
	_reset_all()
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	Settings.settings_path = _old_path


func _reset_all() -> void:
	for section: StringName in Settings.SECTIONS:
		Settings.reset_section(section)
	Settings.reset_defaults()


func _widget(key: StringName) -> Control:
	return (_menu.get("_widgets") as Dictionary)[key]


func _value_label(key: StringName) -> Label:
	return (_menu.get("_value_labels") as Dictionary)[key]


func _tabs() -> TabContainer:
	return _menu.find_child("Tabs", true, false) as TabContainer


func _choice_index(key: StringName, value: Variant) -> int:
	var choices: Array = Settings.get_option_spec(key)["choices"]
	for i in choices.size():
		var v: Variant = (choices[i] as Array)[0]
		if typeof(v) == typeof(value) and v == value:
			return i
	return -1


func _saved(key: StringName) -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(TMP) != OK:
		return null
	return cfg.get_value(String(Settings.get_option_spec(key)["section"]), String(key), null)


func test_tabs_generated_from_schema() -> void:
	var tabs := _tabs()
	assert_eq(tabs.get_tab_count(), Settings.SECTIONS.size() + 1, "une page par section + Touches")
	var total := 0
	for i in Settings.SECTIONS.size():
		var section: StringName = Settings.SECTIONS[i]
		assert_eq(tabs.get_tab_title(i), Settings.SECTION_TITLES[section], "titre de l'onglet %d" % i)
		var page := tabs.get_tab_control(i)
		for key in Settings.get_option_keys(section):
			total += 1
			var w := _widget(key)
			assert_not_null(w, "widget de " + key)
			if w == null:
				continue
			assert_true(page.is_ancestor_of(w), key + " dans l'onglet de sa section")
			var spec := Settings.get_option_spec(key)
			if spec.has("choices"):
				assert_true(w is OptionButton, key + " : liste de choix")
				assert_eq((w as OptionButton).item_count, (spec["choices"] as Array).size(), key + " : un élément par choix")
				assert_eq((w as OptionButton).selected, _choice_index(key, Settings.get_value(key)), key + " : choix courant")
			elif spec.has("min"):
				assert_true(w is HSlider, key + " : curseur")
				assert_eq((w as HSlider).value, Settings.get_value(key), key + " : valeur courante")
			else:
				assert_true(w is Button and (w as Button).toggle_mode, key + " : bouton à bascule")
				assert_eq((w as Button).button_pressed, Settings.get_value(key), key + " : état courant")
			assert_eq(w.tooltip_text, str(spec.get("hint", "")), key + " : infobulle = hint")
	assert_eq((_menu.get("_widgets") as Dictionary).size(), total, "un widget par clé, rien de plus")
	assert_eq(tabs.get_tab_title(Settings.SECTIONS.size()), "Touches")


func test_choice_and_checkbox_call_set_value() -> void:
	var ob := _widget(&"shadows") as OptionButton
	var idx := _choice_index(&"shadows", 1)
	ob.select(idx)
	ob.item_selected.emit(idx)
	assert_eq(Settings.get_value(&"shadows"), 1, "choix appliqué")
	assert_eq(_saved(&"shadows"), 1, "et enregistré")
	var toggle := _widget(&"ssao") as Button
	toggle.button_pressed = true
	assert_eq(Settings.get_value(&"ssao"), true, "bascule appliquée")
	assert_eq(toggle.text, "Activé")
	assert_eq(_saved(&"ssao"), true)


func test_slider_keyboard_change_commits_at_once() -> void:
	var slider := _widget(&"master_volume") as HSlider
	slider.value = 0.5                                # changement hors glissement (clavier)
	assert_eq(Settings.get_value(&"master_volume"), 0.5)
	assert_eq(_saved(&"master_volume"), 0.5)
	assert_eq(_value_label(&"master_volume").text, "50 %")


func test_slider_drag_commits_on_release_only() -> void:
	var slider := _widget(&"ui_scale") as HSlider
	slider.drag_started.emit()
	slider.value = 1.25
	assert_eq(_value_label(&"ui_scale").text, "125 %", "le libellé suit en direct")
	assert_eq(Settings.get_value(&"ui_scale"), 1.0, "rien n'est appliqué pendant le glissement")
	assert_eq(get_tree().root.content_scale_factor, 1.0, "l'interface ne bouge pas sous la souris")
	Settings.set_value(&"ui_scale", 0.8)              # changé ailleurs pendant le glissement (préréglage, fichier…)
	assert_eq(slider.value, 1.25, "le curseur tenu n'est pas arraché")
	slider.drag_ended.emit(true)
	assert_eq(Settings.get_value(&"ui_scale"), 1.25, "appliqué au relâchement")
	assert_eq(_saved(&"ui_scale"), 1.25)


func test_widgets_follow_value_changed_without_loop() -> void:
	var emitted: Array[StringName] = []
	var cb := func(key: StringName, _v: Variant) -> void: emitted.append(key)
	Settings.value_changed.connect(cb)
	Settings.set_value(&"shadows", 0)
	Settings.set_value(&"fov", 90.0)
	Settings.set_value(&"invert_y", true)
	Settings.value_changed.disconnect(cb)
	assert_eq(emitted, [&"shadows", &"fov", &"invert_y"] as Array[StringName], "une émission par changement, pas d'écho")
	assert_eq((_widget(&"shadows") as OptionButton).selected, _choice_index(&"shadows", 0))
	assert_eq((_widget(&"fov") as HSlider).value, 90.0)
	assert_eq(_value_label(&"fov").text, "90°")
	assert_true((_widget(&"invert_y") as Button).button_pressed)
	assert_eq((_widget(&"invert_y") as Button).text, "Activé")


func test_quality_preset_buttons() -> void:
	(_menu.find_child("Preset0", true, false) as Button).pressed.emit()
	var preset: Dictionary = Settings.QUALITY_PRESETS[0]
	for key: StringName in preset:
		assert_eq(Settings.get_value(key), preset[key], "préréglage Bas : " + key)
	assert_eq((_widget(&"shadows") as OptionButton).selected, _choice_index(&"shadows", preset[&"shadows"]))
	assert_eq((_widget(&"render_scale") as HSlider).value, preset[&"render_scale"])
	assert_eq((_widget(&"ssao") as Button).button_pressed, preset[&"ssao"])
	assert_eq(_saved(&"render_scale"), preset[&"render_scale"], "enregistré")


func test_resolution_disabled_outside_windowed() -> void:
	var res := _widget(&"resolution") as OptionButton
	assert_false(res.disabled, "fenêtré : taille modifiable")
	Settings.set_value(&"window_mode", 1)
	assert_true(res.disabled, "plein écran : taille grisée")
	Settings.set_value(&"window_mode", 0)
	assert_false(res.disabled)


func test_defaults_button_per_tab() -> void:
	Settings.set_value(&"shadows", 0)
	Settings.set_value(&"master_volume", 0.3)
	var tabs := _tabs()
	var video := tabs.get_tab_control(Settings.SECTIONS.find(&"video"))
	(video.find_child("DefaultsButton", true, false) as Button).pressed.emit()
	assert_eq(Settings.get_value(&"shadows"), Settings.get_option_spec(&"shadows")["default"], "Graphismes remis")
	assert_eq(Settings.get_value(&"master_volume"), 0.3, "le Son n'est pas touché")
	assert_eq((_widget(&"shadows") as OptionButton).selected, _choice_index(&"shadows", Settings.get_value(&"shadows")))
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F
	Settings.rebind(&"interact", k)
	var keys := tabs.get_tab_control(tabs.get_tab_count() - 1)
	(keys.find_child("DefaultsButton", true, false) as Button).pressed.emit()
	assert_eq(Settings.get_binding_text(&"interact"), "E", "Touches : reset_defaults")
	assert_eq(Settings.get_value(&"master_volume"), 0.3, "les touches seules")


func test_close_button_and_blocking() -> void:
	var blocking: Array[bool] = []
	var cb := func(b: bool) -> void: blocking.append(b)
	Events.ui_blocking_changed.connect(cb)
	var closed: Array[int] = [0]
	_menu.connect(&"closed", func() -> void: closed[0] += 1)
	_menu.call(&"open")
	(_menu.find_child("CloseButton", true, false) as Button).pressed.emit()
	Events.ui_blocking_changed.disconnect(cb)
	assert_false(_menu.call(&"is_open"))
	assert_eq(closed[0], 1, "signal closed")
	assert_eq(blocking, [true, false] as Array[bool])
