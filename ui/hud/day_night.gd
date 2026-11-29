# Rôle : petit indicateur jour/nuit en haut à droite (soleil ou lune, « Jour » / « Nuit », avancée du cycle) — ARCHI §6.1.
# Lit Game.time_of_day() et Game.is_night() une fois par seconde (aucun signal d'horloge n'existe).
# Exécution : client. Créé par code dans hud.gd.
extends Control

const Style := preload("res://ui/book/card_style.gd")
const PANEL_SIZE := Vector2(132, 34)
const REFRESH_S := 1.0

var _night: bool = false
var _time: float = 0.0
var _timer: Timer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -PANEL_SIZE.x - 16.0
	offset_right = -16.0
	offset_top = 14.0
	offset_bottom = 14.0 + PANEL_SIZE.y
	_timer = Timer.new()
	_timer.wait_time = REFRESH_S
	_timer.autostart = true
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_refresh()


func is_night_shown() -> bool:
	return _night


func _refresh() -> void:
	_night = Game.is_night()
	_time = clampf(Game.time_of_day(), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.03, 0.62)
	sb.set_corner_radius_all(4)
	draw_style_box(sb, r)
	var c := Vector2(18, size.y * 0.5)
	if _night:
		draw_circle(c, 9.0, Color(0.85, 0.88, 1.0))
		draw_circle(c + Vector2(4, -3), 8.0, Color(0.05, 0.04, 0.03))
	else:
		for i in range(8):
			var d := Vector2.RIGHT.rotated(TAU * i / 8.0)
			draw_line(c + d * 9.0, c + d * 12.0, Style.GOLD, 2.0)
		draw_circle(c, 6.5, Style.GOLD)
	var font := get_theme_default_font()
	var text := "Nuit" if _night else "Jour"
	draw_string_outline(font, Vector2(38, size.y * 0.5 + 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(38, size.y * 0.5 + 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.INK)
	# Avancée du cycle jour + nuit.
	var bar := Rect2(38, size.y - 9, size.x - 46, 3)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _time, bar.size.y)), Color(0.75, 0.8, 1.0) if _night else Style.GOLD)
