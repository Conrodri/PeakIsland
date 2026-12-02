# Rôle : tests des réglages lus par CameraRig — champ de vision, sensibilité de la souris, inversion de l'axe vertical
# (à l'activation et à chaud) — ARCHI §4.8, §8.
# Exécution : lanceur de tests headless ; fichier de réglages temporaire, valeurs par défaut remises ensuite.
extends "res://tests/book/book_test_base.gd"

const TEST_CFG := "user://test_camera_settings.cfg"

var _old_settings_path: String   # chemin du lanceur (temporaire), rétabli après le test


func before_each() -> void:
	super.before_each()
	_old_settings_path = Settings.settings_path
	Settings.settings_path = TEST_CFG
	Settings.reset_section(&"video")
	Settings.reset_section(&"controls")


func after_each() -> void:
	super.after_each()
	Settings.reset_section(&"video")
	Settings.reset_section(&"controls")
	Settings.settings_path = _old_settings_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


func _motion(rel: Vector2) -> void:
	player.camera_rig.look_by(rel)


func _active_rig() -> CameraRig:
	make_player()
	var rig := player.camera_rig
	rig.activate()
	return rig


func test_fov_read_on_activation_and_live() -> void:
	Settings.set_value(&"fov", 90.0)
	var rig := _active_rig()
	assert_eq(rig.get_camera().fov, 90.0, "lu à l'activation")
	Settings.set_value(&"fov", 60.0)
	assert_eq(rig.get_camera().fov, 60.0, "appliqué à chaud")


func test_default_fov_unchanged() -> void:
	var rig := _active_rig()
	assert_eq(rig.get_camera().fov, 70.0)


func test_mouse_sensitivity_multiplies_base() -> void:
	var rig := _active_rig()
	rig.yaw = 0.0
	_motion(Vector2(-100.0, 0.0))
	var base := rig.yaw
	assert_true(absf(base - 100.0 * rig.mouse_sensitivity) < 0.0001, "défaut : sensibilité de base")
	rig.yaw = 0.0
	Settings.set_value(&"mouse_sensitivity", 2.0)
	_motion(Vector2(-100.0, 0.0))
	assert_true(absf(rig.yaw - 2.0 * base) < 0.0001, "double sensibilité (à chaud)")


func test_invert_y_flips_pitch() -> void:
	var rig := _active_rig()
	rig.pitch = 0.0
	_motion(Vector2(0.0, 10.0))
	var normal := rig.pitch
	assert_true(normal < 0.0, "souris vers le bas : regarde vers le bas")
	rig.pitch = 0.0
	Settings.set_value(&"invert_y", true)
	_motion(Vector2(0.0, 10.0))
	assert_true(absf(rig.pitch + normal) < 0.0001 and rig.pitch > 0.0, "axe inversé")
