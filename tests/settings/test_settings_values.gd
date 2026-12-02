# Rôle : tests des réglages de Settings (graphismes, son, contrôles) : schéma, validation, persistance, préréglages,
# application globale (fenêtre de rendu, images/s, bus audio), serveur dédié (fichier du joueur ignoré), ligne de
# commande du moteur respectée, réglages propres au lanceur de tests — ARCHI §4.8.
extends TestCase

const TMP := "user://test_settings_values.cfg"

var _old_path: String


func before_each() -> void:
	_old_path = Settings.settings_path
	Settings.settings_path = TMP
	_remove_tmp()
	_restore_all()


func after_each() -> void:
	# Remet tout par défaut (valeurs, touches, application globale : images/s, viewport, bus) puis le vrai chemin.
	_restore_all()
	_remove_tmp()
	Settings.settings_path = _old_path


func _restore_all() -> void:
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	for section: StringName in Settings.SECTIONS:
		Settings.reset_section(section)
	Settings.reset_defaults()


func _remove_tmp() -> void:
	for path: String in [TMP, TMP + ".broken"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _all_keys() -> Array[StringName]:
	var out: Array[StringName] = []
	for section: StringName in Settings.SECTIONS:
		out.append_array(Settings.get_option_keys(section))
	return out


func _key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	return k


func _bus_db(bus_name: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name))


func _bus_muted(bus_name: StringName) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus_name))


# --- Schéma ----------------------------------------------------------------------------------------------------

func test_every_section_has_keys() -> void:
	for section: StringName in Settings.SECTIONS:
		assert_false(Settings.get_option_keys(section).is_empty(), "section sans réglage : " + section)
		assert_true(Settings.SECTION_TITLES.has(section), "titre de section : " + section)
	assert_true(Settings.get_option_keys(&"inconnue").is_empty())


func test_every_spec_is_coherent() -> void:
	for key in _all_keys():
		var spec := Settings.get_option_spec(key)
		assert_true(String(spec["label"]) != "", "libellé : " + key)
		assert_true(Settings.SECTIONS.has(spec["section"]), "section connue : " + key)
		# Le défaut est valide et inchangé par la validation.
		var checked: Variant = Settings._validate(key, spec["default"])
		assert_true(checked != null, "défaut valide : " + key)
		assert_true(Settings._same_value(checked, spec["default"]), "défaut stable après validation : " + key)
		assert_eq(Settings.get_value(key), spec["default"], "valeur initiale = défaut : " + key)
		if spec.has("choices"):
			var choices: Array = spec["choices"]
			assert_false(choices.is_empty(), "choix non vides : " + key)
			var found := false
			for choice: Array in choices:
				assert_eq(choice.size(), 2, "choix [valeur, libellé] : " + key)
				assert_true(String(choice[1]) != "", "libellé de choix : " + key)
				found = found or choice[0] == spec["default"]
			assert_true(found, "défaut parmi les choix : " + key)
		elif spec.has("min"):
			assert_true(float(spec["min"]) < float(spec["max"]), "min < max : " + key)
			assert_true(float(spec["step"]) > 0.0, "pas positif : " + key)
			assert_true(float(spec["default"]) >= float(spec["min"]) and float(spec["default"]) <= float(spec["max"]),
					"défaut borné : " + key)
		else:
			assert_eq(typeof(spec["default"]), TYPE_BOOL, "case à cocher : " + key)


func test_volume_buses_exist() -> void:
	for key: StringName in Settings.VOLUME_BUSES:
		assert_true(Settings.get_option_keys(&"audio").has(key), "réglage de volume dans la section son : " + key)
		assert_true(AudioServer.get_bus_index(Settings.VOLUME_BUSES[key]) >= 0, "bus : " + Settings.VOLUME_BUSES[key])


func test_presets_are_valid_and_high_is_default() -> void:
	assert_eq(Settings.QUALITY_PRESETS.size(), Settings.QUALITY_PRESET_LABELS.size())
	for preset: Dictionary in Settings.QUALITY_PRESETS:
		for key: StringName in preset:
			assert_true(Settings._validate(key, preset[key]) != null, "valeur de préréglage valide : " + key)
	for key: StringName in Settings.QUALITY_PRESETS[2]:
		assert_true(Settings._same_value(Settings.QUALITY_PRESETS[2][key], Settings.get_option_spec(key)["default"]),
				"« Haut » = défaut : " + key)


func test_unknown_key_is_an_error() -> void:
	begin_expect_errors()
	assert_null(Settings.get_value(&"inconnue"))
	Settings.set_value(&"inconnue", 1)
	assert_true(Settings.get_option_spec(&"inconnue").is_empty())
	end_expect_errors(3)


# --- Validation ------------------------------------------------------------------------------------------------

func test_unknown_choice_is_refused() -> void:
	begin_expect_errors()
	Settings.set_value(&"vsync", 7)
	Settings.set_value(&"resolution", Vector2i(123, 45))
	end_expect_errors(2)
	assert_eq(Settings.get_value(&"vsync"), 1)
	assert_eq(Settings.get_value(&"resolution"), Vector2i(1280, 720))


func test_wrong_type_is_refused() -> void:
	begin_expect_errors()
	Settings.set_value(&"vsync", "1")
	Settings.set_value(&"fov", "beaucoup")
	Settings.set_value(&"ssao", 1)
	Settings.set_value(&"show_fps", null)
	Settings.set_value(&"resolution", Vector2(1280, 720))
	Settings.set_value(&"fov", NAN)
	end_expect_errors(6)
	assert_eq(Settings.get_value(&"vsync"), 1)
	assert_eq(Settings.get_value(&"fov"), 70.0)
	assert_eq(Settings.get_value(&"ssao"), false)
	assert_eq(Settings.get_value(&"show_fps"), false)


func test_slider_is_clamped_and_snapped() -> void:
	Settings.set_value(&"fov", 500)
	assert_eq(Settings.get_value(&"fov"), 100.0)
	Settings.set_value(&"fov", -3.0)
	assert_eq(Settings.get_value(&"fov"), 55.0)
	Settings.set_value(&"fov", 70.4)
	assert_eq(Settings.get_value(&"fov"), 70.0)
	Settings.set_value(&"fov", 70.6)
	assert_eq(Settings.get_value(&"fov"), 71.0)
	Settings.set_value(&"render_scale", 0.78)
	assert_eq(Settings.get_value(&"render_scale"), 0.8)
	Settings.set_value(&"render_scale", 0.01)
	assert_eq(Settings.get_value(&"render_scale"), 0.5)
	Settings.set_value(&"ui_scale", 1.26)
	assert_eq(Settings.get_value(&"ui_scale"), 1.25)
	Settings.set_value(&"master_volume", 2.0)
	assert_eq(Settings.get_value(&"master_volume"), 1.0)


func test_slider_value_is_exactly_the_default_when_snapped_to_it() -> void:
	# 0.0 + snappedf(0.7, 0.05) vaut 0.7000000000000001 : la valeur validée doit être le défaut exact, sans changement.
	assert_eq(Settings._validate(&"music_volume", 0.7), 0.7)
	assert_true(Settings._validate(&"music_volume", 0.7) == 0.7, "égalité exacte")
	var got: Array = []
	Settings.value_changed.connect(func(key: StringName, _v: Variant) -> void: got.append(key))
	Settings.set_value(&"music_volume", 0.7)
	assert_true(got.is_empty(), "défaut reposé : aucun changement")
	Settings.set_value(&"music_volume", 0.5)
	Settings.set_value(&"music_volume", 0.7)
	assert_eq(Settings.get_value(&"music_volume"), 0.7)
	assert_true(Settings.get_value(&"music_volume") == 0.7, "valeur exacte après aller-retour")


func test_int_accepted_for_slider() -> void:
	Settings.set_value(&"master_volume", 0)
	assert_eq(Settings.get_value(&"master_volume"), 0.0)
	assert_eq(typeof(Settings.get_value(&"master_volume")), TYPE_FLOAT)


# --- set_value, signal, persistance ----------------------------------------------------------------------------

func test_value_changed_emitted_once_and_not_when_unchanged() -> void:
	var got: Array = []
	Settings.value_changed.connect(func(key: StringName, v: Variant) -> void: got.append([key, v]))
	Settings.set_value(&"fov", 80.0)
	assert_eq(got.size(), 1)
	assert_eq(got[0][0], &"fov")
	assert_eq(got[0][1], 80.0)
	Settings.set_value(&"fov", 80.0)
	Settings.set_value(&"fov", 80.2)     # arrondi à 80 : inchangé
	assert_eq(got.size(), 1, "valeur identique : pas de signal")
	begin_expect_errors()
	Settings.set_value(&"fov", "x")
	end_expect_errors(1)
	assert_eq(got.size(), 1, "valeur refusée : pas de signal")


func test_set_value_persists_and_reload_finds_it() -> void:
	Settings.set_value(&"fov", 85.0)
	Settings.set_value(&"resolution", Vector2i(1600, 900))
	Settings.set_value(&"max_fps", 144)
	Settings.set_value(&"ssao", true)
	Settings.set_value(&"mouse_sensitivity", 1.5)
	Settings.set_value(&"invert_y", true)
	# Simule un redémarrage : valeurs remises à zéro en mémoire, puis relecture du fichier.
	Settings._reset_values_to_defaults()
	var got: Array = []
	Settings.value_changed.connect(func(key: StringName, _v: Variant) -> void: got.append(key))
	Settings.load_settings()
	assert_eq(Settings.get_value(&"fov"), 85.0)
	assert_eq(Settings.get_value(&"resolution"), Vector2i(1600, 900))
	assert_eq(Settings.get_value(&"max_fps"), 144)
	assert_eq(Settings.get_value(&"ssao"), true)
	assert_eq(Settings.get_value(&"mouse_sensitivity"), 1.5)
	assert_eq(Settings.get_value(&"invert_y"), true)
	assert_eq(got.size(), 6, "seuls les réglages qui changent émettent")
	assert_eq(Engine.max_fps, 144, "relecture appliquée")


func test_reload_of_defaults_emits_nothing() -> void:
	Settings.set_value(&"fov", 85.0)
	Settings.set_value(&"fov", 70.0)       # le fichier contient tous les défauts, dont music_volume 0.7
	var got: Array = []
	Settings.value_changed.connect(func(key: StringName, _v: Variant) -> void: got.append(key))
	Settings.load_settings()
	assert_true(got.is_empty(), "rechargement des défauts : aucun signal (%s)" % [got])


func test_file_missing_gives_defaults() -> void:
	Settings.set_value(&"fov", 85.0)
	_remove_tmp()
	Settings.load_settings()
	assert_eq(Settings.get_value(&"fov"), 70.0)


func test_file_keeps_bindings_after_set_value_and_settings_after_rebind() -> void:
	Settings.rebind(&"interact", _key(KEY_B))
	Settings.set_value(&"fov", 90.0)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TMP), OK)
	assert_true(cfg.has_section_key("bindings", "interact"), "touches gardées après set_value")
	assert_true(cfg.has_section_key("video", "fov"))
	assert_true(cfg.has_section_key("audio", "master_volume"))
	assert_true(cfg.has_section_key("controls", "invert_y"))
	Settings.rebind(&"jump", _key(KEY_X))
	assert_eq(cfg.load(TMP), OK)
	assert_eq(cfg.get_value("video", "fov"), 90.0, "réglages gardés après rebind")
	# Relecture complète : touches et réglages reviennent ensemble.
	Settings._restore_defaults()
	Settings._reset_values_to_defaults()
	Settings.load_settings()
	assert_eq(Settings.get_binding_text(&"interact"), "B")
	assert_eq(Settings.get_binding_text(&"jump"), "X")
	assert_eq(Settings.get_value(&"fov"), 90.0)


func test_invalid_value_in_file_warns_and_uses_default() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("bindings", "interact", [{"t": "key", "code": KEY_B, "shift": false, "ctrl": false, "alt": false, "meta": false}])
	cfg.set_value("video", "antialiasing", 99)
	cfg.set_value("video", "render_scale", "x")
	cfg.set_value("video", "resolution", Vector2i(3, 3))
	cfg.set_value("video", "fov", 80.0)
	cfg.set_value("audio", "master_volume", 0.5)
	cfg.save(TMP)
	Settings.load_settings()          # avertissements seulement
	assert_eq(Settings.get_value(&"antialiasing"), 1)
	assert_eq(Settings.get_value(&"render_scale"), 1.0)
	assert_eq(Settings.get_value(&"resolution"), Vector2i(1280, 720))
	assert_eq(Settings.get_value(&"fov"), 80.0, "les réglages valides sont gardés")
	assert_eq(Settings.get_value(&"master_volume"), 0.5)
	assert_eq(Settings.get_value(&"vsync"), 1, "clé absente : défaut")
	assert_eq(Settings.get_binding_text(&"interact"), "B", "les touches ne sont pas cassées")


func test_slider_value_out_of_range_in_file_is_clamped() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fov", 500)
	cfg.save(TMP)
	Settings.load_settings()
	assert_eq(Settings.get_value(&"fov"), 100.0)


# --- Préréglages et remise à zéro ------------------------------------------------------------------------------

func test_each_quality_preset_sets_its_values() -> void:
	for level in Settings.QUALITY_PRESETS.size():
		Settings.apply_quality_preset(level)
		var preset: Dictionary = Settings.QUALITY_PRESETS[level]
		for key: StringName in preset:
			assert_eq(Settings.get_value(key), preset[key], "niveau %d : %s" % [level, key])
	assert_eq(Settings.get_value(&"fov"), 70.0, "le préréglage ne touche pas aux autres réglages")


func test_preset_high_restores_defaults_and_persists() -> void:
	Settings.apply_quality_preset(0)
	Settings.apply_quality_preset(2)
	for key: StringName in Settings.QUALITY_PRESETS[2]:
		assert_eq(Settings.get_value(key), Settings.get_option_spec(key)["default"], "« Haut » : " + key)
	Settings.apply_quality_preset(3)
	Settings._reset_values_to_defaults()
	Settings.load_settings()
	assert_eq(Settings.get_value(&"antialiasing"), 3, "préréglage enregistré")
	assert_eq(Settings.get_value(&"ssao"), true)


func test_preset_emits_one_signal_per_changed_key() -> void:
	var got: Array = []
	Settings.value_changed.connect(func(key: StringName, _v: Variant) -> void: got.append(key))
	Settings.apply_quality_preset(0)       # depuis les défauts : render_scale, antialiasing, shadows, view_distance
	assert_eq(got.size(), 4)
	got.clear()
	Settings.apply_quality_preset(0)
	assert_true(got.is_empty())


func test_invalid_preset_level() -> void:
	begin_expect_errors()
	Settings.apply_quality_preset(-1)
	Settings.apply_quality_preset(Settings.QUALITY_PRESETS.size())
	end_expect_errors(2)


func test_reset_section() -> void:
	Settings.set_value(&"fov", 90.0)
	Settings.set_value(&"vsync", 0)
	Settings.set_value(&"master_volume", 0.3)
	Settings.set_value(&"invert_y", true)
	Settings.reset_section(&"video")
	assert_eq(Settings.get_value(&"fov"), 70.0)
	assert_eq(Settings.get_value(&"vsync"), 1)
	assert_eq(Settings.get_value(&"master_volume"), 0.3, "autre section intacte")
	assert_eq(Settings.get_value(&"invert_y"), true)
	Settings.reset_section(&"audio")
	assert_eq(Settings.get_value(&"master_volume"), 1.0)
	Settings.reset_section(&"controls")
	assert_eq(Settings.get_value(&"invert_y"), false)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TMP), OK)
	assert_eq(cfg.get_value("video", "fov"), 70.0, "remise à zéro enregistrée")


func test_reset_unknown_section() -> void:
	begin_expect_errors()
	Settings.reset_section(&"bindings")
	end_expect_errors(1)


# --- Application globale ---------------------------------------------------------------------------------------

func test_viewport_scaling() -> void:
	var root := get_tree().root
	Settings.set_value(&"render_scale", 0.75)
	assert_eq(root.scaling_3d_scale, 0.75)
	assert_eq(root.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR)
	Settings.set_value(&"render_scale", 1.0)
	assert_eq(root.scaling_3d_scale, 1.0)
	assert_eq(root.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)


func test_antialiasing_modes() -> void:
	var root := get_tree().root
	Settings.set_value(&"antialiasing", 0)
	assert_eq(root.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED)
	assert_eq(root.msaa_3d, Viewport.MSAA_DISABLED)
	assert_false(root.use_taa)
	Settings.set_value(&"antialiasing", 1)
	assert_eq(root.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA)
	assert_eq(root.msaa_3d, Viewport.MSAA_DISABLED)
	Settings.set_value(&"antialiasing", 2)
	assert_eq(root.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED)
	assert_eq(root.msaa_3d, Viewport.MSAA_2X)
	Settings.set_value(&"antialiasing", 3)
	assert_eq(root.msaa_3d, Viewport.MSAA_4X)
	assert_false(root.use_taa)
	Settings.set_value(&"antialiasing", 4)
	assert_eq(root.msaa_3d, Viewport.MSAA_DISABLED)
	assert_true(root.use_taa)
	Settings.set_value(&"antialiasing", 1)
	assert_false(root.use_taa, "TAA coupé en quittant ce mode")


func test_ui_scale_applies_content_scale_factor() -> void:
	Settings.set_value(&"ui_scale", 1.25)
	assert_eq(get_tree().root.content_scale_factor, 1.25)
	Settings.reset_section(&"video")
	assert_eq(get_tree().root.content_scale_factor, 1.0)


func test_max_fps_applied() -> void:
	Settings.set_value(&"max_fps", 60)
	assert_eq(Engine.max_fps, 60)
	Settings.set_value(&"max_fps", 0)
	assert_eq(Engine.max_fps, 0)


func test_window_settings_ignored_without_display() -> void:
	# Headless : changer le mode ou la taille ne doit rien casser.
	Settings.set_value(&"window_mode", 1)
	Settings.set_value(&"resolution", Vector2i(1920, 1080))
	Settings.set_value(&"vsync", 0)
	assert_eq(Settings.get_value(&"window_mode"), 1)


func test_shadow_tables_match_choices() -> void:
	var levels: int = Settings.get_option_spec(&"shadows")["choices"].size()
	assert_eq(Settings.SHADOW_ATLAS.size(), levels)
	assert_eq(Settings.SHADOW_FILTER.size(), levels)
	for level in levels:
		Settings.set_value(&"shadows", level)    # ne doit pas planter
	assert_eq(Settings.get_value(&"shadows"), levels - 1)


func test_volume_applied_to_buses() -> void:
	Settings.set_value(&"master_volume", 0.5)
	assert_true(absf(_bus_db(&"Master") - linear_to_db(0.5)) < 0.01, "dB du bus général")
	assert_false(_bus_muted(&"Master"))
	Settings.set_value(&"music_volume", 0.25)
	assert_true(absf(_bus_db(&"Music") - linear_to_db(0.25)) < 0.01)
	Settings.set_value(&"effects_volume", 0.1)
	assert_true(absf(_bus_db(&"Effects") - linear_to_db(0.1)) < 0.01)
	Settings.set_value(&"ambience_volume", 0.8)
	assert_true(absf(_bus_db(&"Ambience") - linear_to_db(0.8)) < 0.01)
	assert_true(absf(_bus_db(&"Master") - linear_to_db(0.5)) < 0.01, "les autres bus n'influent pas sur le général")


func test_zero_volume_mutes_bus() -> void:
	Settings.set_value(&"music_volume", 0.0)
	assert_true(_bus_muted(&"Music"))
	assert_true(_bus_db(&"Music") <= -79.0)
	Settings.set_value(&"music_volume", 0.5)
	assert_false(_bus_muted(&"Music"), "le son revient")
	Settings.set_value(&"master_volume", 0.0)
	assert_true(_bus_muted(&"Master"))
	Settings.set_value(&"master_volume", 1.0)
	assert_false(_bus_muted(&"Master"))
	assert_true(absf(_bus_db(&"Master")) < 0.01)


func test_mute_when_unfocused() -> void:
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(_bus_muted(&"Master"), "option désactivée : pas de coupure hors focus")
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	Settings.set_value(&"mute_unfocused", true)
	assert_false(_bus_muted(&"Master"), "fenêtre active : son actif")
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(_bus_muted(&"Master"), "fenêtre inactive : coupé")
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_false(_bus_muted(&"Master"), "fenêtre de retour : son rétabli")
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	Settings.set_value(&"mute_unfocused", false)
	assert_false(_bus_muted(&"Master"), "option retirée hors focus : son rétabli")
	Settings.set_value(&"master_volume", 0.0)
	Settings._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(_bus_muted(&"Master"), "volume nul : reste coupé")


# --- Serveur dédié, ligne de commande, lanceur de tests ----------------------------------------------------

const SETTINGS_SCRIPT := "res://core/autoload/settings.gd"
const PLAYER_CFG := "user://test_settings_joueur.cfg"


# Fichier de réglages « du joueur » : 60 images/s, distance de vue 6 (sans touches : avertissement attendu).
func _write_player_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "max_fps", 60)
	cfg.set_value("video", "view_distance", 6)
	assert_eq(cfg.save(PLAYER_CFG), OK)


# Instance neuve de Settings, hors de l'arbre (son _ready, qui lit la ligne de commande, ne tourne pas).
func _fresh_settings() -> Node:
	var s := (load(SETTINGS_SCRIPT) as GDScript).new() as Node
	s.call("_reset_values_to_defaults")
	s.set("settings_path", PLAYER_CFG)
	return s


## Serveur dédié : valeurs par défaut sans lire le fichier du joueur, images/s du moteur intactes, rien d'écrit.
func test_dedicated_server_ignores_player_file_and_max_fps() -> void:
	_write_player_cfg()
	var before := FileAccess.get_file_as_string(PLAYER_CFG)
	var old_fps := Engine.max_fps
	Engine.max_fps = 45
	var s := _fresh_settings()
	s.set("_dedicated", true)
	s.call("load_settings")
	assert_eq(s.call("get_value", &"view_distance"), 4, "distance de vue par défaut, pas celle du joueur")
	assert_eq(s.call("get_value", &"max_fps"), 0, "images/s max. par défaut")
	assert_eq(Engine.max_fps, 45, "images/s du moteur intactes")
	s.call("set_value", &"view_distance", 5)
	assert_eq(FileAccess.get_file_as_string(PLAYER_CFG), before, "fichier du joueur jamais écrit")
	s.free()
	Engine.max_fps = old_fps
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER_CFG))


## --max-fps : Engine.max_fps différent de project.godot avant le premier chargement ; le premier chargement ne
## l'écrase pas, un changement fait ensuite dans le menu s'applique.
func test_cmdline_max_fps_kept_at_first_load() -> void:
	_write_player_cfg()
	var old_fps := Engine.max_fps
	var s := _fresh_settings()
	Engine.max_fps = int(ProjectSettings.get_setting("application/run/max_fps", 0))
	s.call("_read_cmdline_overrides")
	assert_false(s.get("_cli_max_fps"), "images/s du projet : pas de --max-fps")
	Engine.max_fps = 45
	s.call("_read_cmdline_overrides")
	assert_true(s.get("_cli_max_fps"), "images/s différentes du projet : --max-fps")
	s.call("load_settings")   # avertissement seulement : pas de section [bindings]
	assert_eq(s.call("get_value", &"max_fps"), 60, "valeur du joueur lue")
	assert_eq(Engine.max_fps, 45, "--max-fps gardé au premier chargement")
	s.call("set_value", &"max_fps", 120)
	assert_eq(Engine.max_fps, 120, "changement dans le menu : appliqué")
	s.free()
	Engine.max_fps = old_fps
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PLAYER_CFG))


## Sans affichage, la fenêtre n'est jamais lue comme imposée par la ligne de commande.
func test_cmdline_window_not_detected_headless() -> void:
	var s := _fresh_settings()
	s.call("_read_cmdline_overrides")
	assert_false(s.get("_cli_window"))
	assert_false(s.get("_cli_position"))
	s.free()


## Le lanceur de tests n'utilise jamais les réglages du joueur : son propre fichier, valeurs par défaut au départ.
func test_runner_uses_its_own_settings_file() -> void:
	assert_true(_old_path.begins_with("user://test_settings_") and _old_path != "user://settings.cfg",
			"chemin du lanceur (%s)" % _old_path)
	assert_eq(Settings.get_value(&"view_distance"), Settings.get_option_spec(&"view_distance")["default"])


## use_defaults : touches et réglages remis par défaut sans lire ni écrire de fichier, chemin remplacé.
func test_use_defaults_resets_without_file() -> void:
	Settings.set_value(&"view_distance", 6)
	Settings.rebind(&"jump", _key(KEY_J))
	var path := Settings.settings_path
	var tmp2 := "user://test_settings_defauts.cfg"
	Settings.use_defaults(tmp2)
	assert_eq(Settings.settings_path, tmp2)
	assert_eq(Settings.get_value(&"view_distance"), 4, "réglage par défaut")
	assert_true(Settings.get_binding_text(&"jump") != "J", "touche par défaut")
	assert_false(FileAccess.file_exists(tmp2), "rien d'écrit")
	Settings.settings_path = path
