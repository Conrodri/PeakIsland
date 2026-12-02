# Rôle : tests du compteur d'images par seconde du HUD (ui/hud/fps_counter.gd) — visible selon « show_fps », à chaud,
# texte mis à jour par pas, traitement coupé quand masqué ; présence dans le HUD sans toucher à hud.tscn.
# Exécution : lanceur de tests headless ; fichier de réglages temporaire, valeurs par défaut remises ensuite.
extends TestCase

const FpsCounterScript := preload("res://ui/hud/fps_counter.gd")
const TEST_CFG := "user://test_fps_counter.cfg"

var _old_settings_path: String   # chemin du lanceur (temporaire), rétabli après le test


func before_each() -> void:
	_old_settings_path = Settings.settings_path
	Settings.settings_path = TEST_CFG
	Settings.reset_section(&"video")


func after_each() -> void:
	Settings.reset_section(&"video")
	Settings.settings_path = _old_settings_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


func _make() -> Label:
	var c := FpsCounterScript.new() as Label
	add_child(c)
	return c


func test_hidden_by_default_and_not_processing() -> void:
	var c := _make()
	assert_false(c.visible)
	assert_false(c.is_processing(), "masqué : plus de traitement")


func test_follows_setting_live() -> void:
	var c := _make()
	Settings.set_value(&"show_fps", true)
	assert_true(c.visible)
	assert_true(c.is_processing())
	assert_true(c.text.ends_with("i/s") and c.text.length() > 3, "texte rempli : « %s »" % c.text)
	Settings.set_value(&"show_fps", false)
	assert_false(c.visible)
	assert_false(c.is_processing())


func test_visible_when_created_with_setting_on() -> void:
	Settings.set_value(&"show_fps", true)
	var c := _make()
	assert_true(c.visible)


func test_refreshes_twice_a_second() -> void:
	Settings.set_value(&"show_fps", true)
	var c := _make()
	c.text = ""
	c._process(0.2)
	assert_eq(c.text, "", "pas de mise à jour avant 0,5 s")
	c._process(0.4)
	assert_true(c.text.ends_with("i/s"))


func test_hud_creates_counter() -> void:
	var hud := (load("res://ui/hud/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	var c := hud.get_node_or_null("FpsCounter")
	assert_not_null(c, "compteur ajouté par hud.gd")
	assert_false((c as Control).visible, "masqué par défaut")
