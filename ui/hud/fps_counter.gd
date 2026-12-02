# Rôle : petit compteur d'images par seconde dans le coin haut gauche du HUD — réglage « show_fps » (ARCHI §4.8, §9.2).
# Lit Settings (à la création et à chaud) ; mis à jour deux fois par seconde ; masqué, il ne traite plus rien.
# Exécution : client. Créé par code dans hud.gd.
extends Label

const REFRESH_S := 0.5
const MARGIN := Vector2(10.0, 8.0)

var _elapsed: float = 0.0


func _ready() -> void:
	name = "FpsCounter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = MARGIN
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.75))
	add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	add_theme_constant_override("outline_size", 3)
	Settings.value_changed.connect(_on_setting_changed)
	_apply(Settings.get_value(&"show_fps"))


func _exit_tree() -> void:
	if Settings.value_changed.is_connected(_on_setting_changed):
		Settings.value_changed.disconnect(_on_setting_changed)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= REFRESH_S:
		_elapsed = 0.0
		_refresh()


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == &"show_fps":
		_apply(value)


func _apply(shown: bool) -> void:
	visible = shown
	set_process(shown)
	if shown:
		_elapsed = 0.0
		_refresh()


func _refresh() -> void:
	text = "%d i/s" % Engine.get_frames_per_second()
