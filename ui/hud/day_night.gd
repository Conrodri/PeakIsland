# Rôle : petit indicateur d'heure et de météo sous la mini-carte — soleil ou lune, heure du jeu « HH:MM », icône et nom
# de la météo, avancée du cycle jour + nuit — ARCHI §6.1, §15.1.
# Lit Game.time_of_day(), Game.is_night() et Weather.current_state() deux fois par seconde (aucun signal d'horloge ni
# de météo n'existe : la météo est une fonction pure du temps serveur).
# Heure du jeu : time_of_day 0 (lever) = SUNRISE_MIN (6:00) ; 1 − night_fraction (coucher, début de la nuit) =
# SUNSET_MIN (20:00) ; linéaire par morceaux entre les deux (jour : 14 h en 14 min réelles ; nuit : 10 h en 6 min).
# Minutes affichées par pas de CLOCK_STEP_MIN.
# Exécution : client. Créé, placé et dimensionné par code dans ui/map/minimap.gd (sous la mini-carte).
extends Control

const Style := preload("res://ui/book/card_style.gd")
const PANEL_SIZE := Vector2(132, 34)
const REFRESH_S := 0.5
const SUNRISE_MIN := 6 * 60          # heure affichée au lever du soleil (time_of_day 0)
const SUNSET_MIN := 20 * 60          # heure affichée au coucher (début de la nuit)
const DAY_MIN := 24 * 60
const CLOCK_STEP_MIN := 5            # pas des minutes affichées
const LABEL_MIN_WIDTH := 170.0       # en dessous, le nom de la météo est omis (l'icône reste)
const WEATHER_LABELS := {
	&"sunny": "Ensoleillé",
	&"cloudy": "Nuageux",
	&"rain": "Pluie",
	&"storm": "Orage",
}
const CLEAR_NIGHT_LABEL := "Dégagé"
const CLOUD_LIGHT := Color(0.86, 0.88, 0.92)
const CLOUD_DARK := Color(0.56, 0.59, 0.66)
const RAIN_COLOR := Color(0.55, 0.75, 1.0)
const BOLT_COLOR := Color(1.0, 0.9, 0.35)
const STAR_COLOR := Color(0.85, 0.88, 1.0)

var _night: bool = false
var _time: float = 0.0
var _clock: String = "06:00"
var _weather: StringName = &"sunny"
var _timer: Timer
var _bg: StyleBoxFlat                # fond du panneau, construit une fois


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = PANEL_SIZE
	_timer = Timer.new()
	_timer.wait_time = REFRESH_S
	_timer.autostart = true
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_refresh()


func is_night_shown() -> bool:
	return _night


## Heure affichée (« HH:MM »).
func clock_shown() -> String:
	return _clock


## État de météo affiché (&"sunny" | &"cloudy" | &"rain" | &"storm").
func weather_shown() -> StringName:
	return _weather


## Minutes depuis minuit (0..1439) pour une heure du cycle (0 = lever ; nuit sur [1 − night_fraction, 1[).
static func minutes_of_day(tod: float, night_fraction: float) -> int:
	var t := fposmod(tod, 1.0)
	var nf := clampf(night_fraction, 0.0, 1.0)
	var day_part := 1.0 - nf
	var m: float
	if t < day_part:
		m = SUNRISE_MIN + t / day_part * (SUNSET_MIN - SUNRISE_MIN)
	else:
		m = SUNSET_MIN + (t - day_part) / maxf(nf, 0.000001) * (DAY_MIN - SUNSET_MIN + SUNRISE_MIN)
	return posmod(floori(m + 0.0001), DAY_MIN)


## « HH:MM », minutes arrondies au pas inférieur.
static func format_clock(minutes: int, step: int = CLOCK_STEP_MIN) -> String:
	var m := posmod(minutes, DAY_MIN)
	if step > 1:
		m -= m % step
	return "%02d:%02d" % [floori(m / 60.0), m % 60]


func _refresh() -> void:
	_night = Game.is_night()
	_time = clampf(Game.time_of_day(), 0.0, 1.0)
	var w := Db.world()
	_clock = format_clock(minutes_of_day(_time, w.night_fraction if w != null else 0.0))
	_weather = Weather.current_state()
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _bg == null:
		_bg = StyleBoxFlat.new()
		_bg.bg_color = Color(Style.DARK, 0.62)
		_bg.set_corner_radius_all(4)
	draw_style_box(_bg, r)
	var c := Vector2(18, size.y * 0.5)
	if _night:
		draw_circle(c, 9.0, Color(0.85, 0.88, 1.0))
		draw_circle(c + Vector2(4, -3), 8.0, Style.DARK)
	else:
		_draw_sun(c, 1.0)
	var font := get_theme_default_font()
	var base := Vector2(38, size.y * 0.5 + 2)
	draw_string_outline(font, base, _clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color(0, 0, 0, 0.8))
	draw_string(font, base, _clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.INK)
	if size.x >= LABEL_MIN_WIDTH:
		var label := _weather_label()
		var lp := Vector2(base.x + font.get_string_size(_clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 8.0, base.y)
		draw_string_outline(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
		draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.MUTED)
	_draw_weather(Vector2(size.x - 20, size.y * 0.5 - 1))
	# Avancée du cycle jour + nuit.
	var bar := Rect2(38, size.y - 9, size.x - 76, 3)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _time, bar.size.y)), Color(0.75, 0.8, 1.0) if _night else Style.GOLD)


func _weather_label() -> String:
	if _weather == &"sunny" and _night:
		return CLEAR_NIGHT_LABEL
	return WEATHER_LABELS.get(_weather, "")


func _draw_sun(c: Vector2, k: float) -> void:
	for i in range(8):
		var d := Vector2.RIGHT.rotated(TAU * i / 8.0)
		draw_line(c + d * 9.0 * k, c + d * 12.0 * k, Style.GOLD, 2.0)
	draw_circle(c, 6.5 * k, Style.GOLD)


# Icône de météo centrée en c : soleil (étoiles la nuit), nuage, nuage + pluie, nuage sombre + éclair.
func _draw_weather(c: Vector2) -> void:
	match _weather:
		&"cloudy":
			_draw_cloud(c, CLOUD_LIGHT)
		&"rain":
			_draw_cloud(c + Vector2(0, -3), CLOUD_DARK)
			for i in range(3):
				var p := c + Vector2(-6 + i * 6, 6)
				draw_line(p, p + Vector2(-2, 5), RAIN_COLOR, 1.5)
		&"storm":
			_draw_cloud(c + Vector2(0, -3), CLOUD_DARK)
			var bolt := PackedVector2Array([c + Vector2(1, 2), c + Vector2(-4, 10), c + Vector2(0, 10),
					c + Vector2(-2, 16), c + Vector2(5, 7), c + Vector2(1, 7), c + Vector2(4, 2)])
			draw_colored_polygon(bolt, BOLT_COLOR)
		_:
			if _night:
				for p: Vector2 in [Vector2(-5, -4), Vector2(5, -6), Vector2(2, 5)]:
					var s := c + p
					draw_line(s + Vector2(-3, 0), s + Vector2(3, 0), STAR_COLOR, 1.5)
					draw_line(s + Vector2(0, -3), s + Vector2(0, 3), STAR_COLOR, 1.5)
			else:
				_draw_sun(c, 0.8)


func _draw_cloud(c: Vector2, col: Color) -> void:
	draw_circle(c + Vector2(-6, 2), 5.0, col)
	draw_circle(c + Vector2(0, -2), 7.0, col)
	draw_circle(c + Vector2(7, 2), 5.0, col)
	draw_rect(Rect2(c + Vector2(-6, 2), Vector2(13, 5)), col)
