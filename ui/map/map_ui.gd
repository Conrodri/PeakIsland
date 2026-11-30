# Rôle : grande carte plein écran (action map_toggle, M par défaut) — zoom à la molette autour du curseur, glisser
# pour déplacer, villes et lieux nommés, repère orienté du joueur local, échelle — ARCHI §8.1, §9.2.
# Curseur libre pendant l'ouverture (Events.set_ui_blocking(&"map", …) : CameraRig libère puis recapture la souris) ;
# ouverte et fermée par hud.gd (même touche), fermée aussi par Events.ui_close_requested (Échap) et à la mort.
# Lit seulement MapData (données du monde) : aucun monstre, aucun réseau.
# Exécution : client. Créée par code dans hud.gd.
extends Control

const MapMarks := preload("res://ui/map/map_marks.gd")
const Style := preload("res://ui/book/card_style.gd")

const ZOOM_STEP := 1.25              # facteur par cran de molette
const MAX_ZOOM_FACTOR := 8.0         # zoom maximal = 8 × zoom d'ensemble
const FRAME_MARGINS := Vector4(48.0, 64.0, 48.0, 52.0)   # gauche, haut, droite, bas (px)
const SCALE_BAR_M: Array[float] = [25.0, 50.0, 100.0, 200.0, 500.0]

var _data: MapData
var _tracked: Node3D
var _heading: Callable = Callable()
var _frame: Control
var _hint: Label
var _zoom: float = 1.0               # px écran par mètre
var _center: Vector2                 # point monde (x, z) au centre du cadre
var _dragging: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	Events.ui_close_requested.connect(close)
	Events.death_screen_requested.connect(func(_options: Dictionary) -> void: close())
	Settings.bindings_changed.connect(_refresh_hint)
	_refresh_hint()


func _exit_tree() -> void:
	if visible:
		Events.set_ui_blocking(&"map", false)


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	visible = true
	Events.set_ui_blocking(&"map", true)
	reset_view()


func close() -> void:
	if not visible:
		return
	visible = false
	_dragging = false
	Events.set_ui_blocking(&"map", false)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func set_map_data(data: MapData) -> void:
	_data = data
	reset_view()


## Suit node (le joueur local ; null = plus personne). heading renvoie le lacet de la vue (0 = nord).
func track(node: Node3D, heading: Callable = Callable()) -> void:
	_tracked = node
	_heading = heading


## Vue d'ensemble : toute la carte dans le cadre, centrée.
func reset_view() -> void:
	if _data == null:
		return
	_zoom = get_fit_zoom()
	_center = _data.world_rect.get_center()
	_frame.queue_redraw()


func get_zoom() -> float:
	return _zoom


func get_center() -> Vector2:
	return _center


## Zoom qui fait tenir toute la carte dans le cadre.
func get_fit_zoom() -> float:
	if _data == null or _data.world_rect.size.x <= 0.0 or _data.world_rect.size.y <= 0.0:
		return 1.0
	var fit := _frame_size() / _data.world_rect.size
	return maxf(minf(fit.x, fit.y), 0.001)


## (x, z) monde → coordonnées du cadre (px).
func world_to_frame(p: Vector2) -> Vector2:
	return (p - _center) * _zoom + _frame_size() * 0.5


func frame_to_world(at: Vector2) -> Vector2:
	return (at - _frame_size() * 0.5) / _zoom + _center


## Multiplie le zoom par factor (borné) en gardant fixe le point monde sous at (coordonnées du cadre).
func zoom_at(at: Vector2, factor: float) -> void:
	if _data == null:
		return
	var anchor := frame_to_world(at)
	var fit := get_fit_zoom()
	_zoom = clampf(_zoom * factor, fit, fit * MAX_ZOOM_FACTOR)
	_center = anchor - (at - _frame_size() * 0.5) / _zoom
	_clamp_center()
	_frame.queue_redraw()


## Déplace la carte de delta px écran (glisser : la carte suit la souris).
func pan(delta: Vector2) -> void:
	if _data == null:
		return
	_center -= delta / _zoom
	_clamp_center()
	_frame.queue_redraw()


## Repères dessinés (coordonnées du cadre) : {kind: &"town" | &"site" | &"player", name: String, pos: Vector2}.
## Seuls les lieux de WorldDef et le joueur suivi en font partie.
func get_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _data == null:
		return out
	for place in _data.places:
		out.append({"kind": &"town" if place["is_town"] else &"site", "name": place["name"],
			"pos": world_to_frame(place["pos"])})
	if _tracked != null and is_instance_valid(_tracked):
		var p := Vector2(_tracked.global_position.x, _tracked.global_position.z)
		out.append({"kind": &"player", "name": "", "pos": world_to_frame(p), "yaw": _yaw()})
	return out


# --- Entrées -------------------------------------------------------------------------------------

func _on_frame_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(mb.position, ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(mb.position, 1.0 / ZOOM_STEP)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.pressed
		else:
			return
		_frame.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		pan((event as InputEventMouseMotion).relative)
		_frame.accept_event()


# --- Construction et dessin ----------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var title := Label.new()
	title.name = "Title"
	title.text = "Carte de l'île"
	title.theme_type_variation = &"HeaderLabel"
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 18.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	_frame = Control.new()
	_frame.name = "Frame"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.offset_left = FRAME_MARGINS.x
	_frame.offset_top = FRAME_MARGINS.y
	_frame.offset_right = -FRAME_MARGINS.z
	_frame.offset_bottom = -FRAME_MARGINS.w
	_frame.clip_contents = true
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_frame.gui_input.connect(_on_frame_input)
	_frame.draw.connect(_draw_frame)
	_frame.resized.connect(_on_frame_resized)
	add_child(_frame)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.theme_type_variation = &"HudLabel"
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -40.0
	_hint.offset_bottom = -14.0
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)


func _refresh_hint() -> void:
	_hint.text = "Molette : zoom   ·   Glisser : déplacer   ·   %s ou Échap : fermer" % Settings.get_binding_text(&"map_toggle")


func _on_frame_resized() -> void:
	if _data == null:
		return
	var fit := get_fit_zoom()
	_zoom = clampf(_zoom, fit, fit * MAX_ZOOM_FACTOR)
	_clamp_center()
	_frame.queue_redraw()


func _frame_size() -> Vector2:
	return _frame.size


func _clamp_center() -> void:
	var r := _data.world_rect
	_center = Vector2(clampf(_center.x, r.position.x, r.end.x), clampf(_center.y, r.position.y, r.end.y))


func _yaw() -> float:
	if _heading.is_valid():
		return float(_heading.call())
	return _tracked.global_rotation.y


func _process(_delta: float) -> void:
	if visible and _tracked != null:
		_frame.queue_redraw()   # le joueur bouge et tourne pendant que la carte est ouverte


func _draw_frame() -> void:
	var full := Rect2(Vector2.ZERO, _frame.size)
	_frame.draw_rect(full, MapData.COLOR_SEA_DEEP)
	var font := get_theme_default_font()
	if _data == null:
		MapMarks.draw_label(_frame, font, full.get_center(), "Carte en préparation…", 18, Style.MUTED)
		return
	var tl := world_to_frame(_data.world_rect.position)
	_frame.draw_texture_rect(_data.get_texture(), Rect2(tl, _data.world_rect.size * _zoom), false)
	var detail := _zoom / get_fit_zoom()
	var marks := get_marks()
	# Icônes d'abord, noms ensuite (un nom passe au-dessus d'une icône voisine).
	for m in marks:
		match m["kind"]:
			&"town":
				MapMarks.draw_town(_frame, m["pos"], 8.0 + minf(detail, 3.0))
			&"site":
				MapMarks.draw_site(_frame, m["pos"], 5.5 + minf(detail, 3.0) * 0.5)
	for m in marks:
		match m["kind"]:
			&"town":
				MapMarks.draw_label(_frame, font, m["pos"] + Vector2(0, 30), m["name"], 20, Style.GOLD)
			&"site":
				MapMarks.draw_label(_frame, font, m["pos"] + Vector2(0, 22), m["name"], 14, Style.INK)
	for m in marks:
		if m["kind"] == &"player":
			MapMarks.draw_player(_frame, m["pos"], m["yaw"], 12.0)
	_draw_frame_border(full, font)


func _draw_frame_border(full: Rect2, font: Font) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(Style.GOLD, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	_frame.draw_style_box(sb, full)
	# Rose des vents minimale : flèche du nord en haut à gauche.
	var n := Vector2(34, 46)
	_frame.draw_colored_polygon(PackedVector2Array([n + Vector2(0, -18), n + Vector2(8, 6), n + Vector2(0, 1),
		n + Vector2(-8, 6)]), Style.INK)
	MapMarks.draw_label(_frame, font, n + Vector2(0, 26), "N", 16, Style.INK)
	# Échelle : la plus longue longueur ronde qui tient dans 160 px.
	var metres := SCALE_BAR_M[0]
	for m in SCALE_BAR_M:
		if m * _zoom <= 160.0:
			metres = m
	var len_px := metres * _zoom
	var a := Vector2(20, full.size.y - 22)
	var b := a + Vector2(len_px, 0)
	_frame.draw_line(a, b, Style.INK, 3.0)
	_frame.draw_line(a + Vector2(0, -6), a + Vector2(0, 4), Style.INK, 2.0)
	_frame.draw_line(b + Vector2(0, -6), b + Vector2(0, 4), Style.INK, 2.0)
	MapMarks.draw_label(_frame, font, Vector2((a.x + b.x) * 0.5, a.y - 8.0), "%d m" % int(metres), 14, Style.INK)
