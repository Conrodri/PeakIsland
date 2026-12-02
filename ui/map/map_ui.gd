# Rôle : grande carte plein écran (action map_toggle, M par défaut) — zoom à la molette autour du curseur, glisser
# pour déplacer, villes et lieux nommés, repère orienté du joueur local, échelle, PNJ en flèches (nom au survol ou de
# près ; or et « ? » / « ! » pour ceux des quêtes), zones des quêtes actives en cercles nommés, légende — ARCHI §8.1, §9.2.
# Curseur libre pendant l'ouverture (Events.set_ui_blocking(&"map", …) : CameraRig libère puis recapture la souris) ;
# ouverte et fermée par hud.gd (même touche), fermée aussi par Events.ui_close_requested (Échap) et à la mort.
# Lit seulement MapData (données du monde, points des scènes) et le journal local des quêtes visibles (QuestZones) :
# aucun monstre vivant, aucun réseau.
# Exécution : client. Créée par code dans hud.gd.
extends Control

const MapMarks := preload("res://ui/map/map_marks.gd")
const QuestZones := preload("res://ui/map/quest_zones.gd")
const Style := preload("res://ui/book/card_style.gd")
const UiKit := preload("res://ui/ui_kit.gd")

const ZOOM_STEP := 1.25              # facteur par cran de molette
const MAX_ZOOM_FACTOR := 8.0         # zoom maximal = 8 × zoom d'ensemble
const FRAME_MARGINS := Vector4(48.0, 64.0, 48.0, 52.0)   # gauche, haut, droite, bas (px)
const SCALE_BAR_M: Array[float] = [25.0, 50.0, 100.0, 200.0, 500.0]
const NPC_NAMES_DETAIL := 3.0        # à partir de ce zoom (× vue d'ensemble), tous les PNJ sont nommés
const NPC_HOVER_PX := 14.0           # rayon de survol d'un PNJ (nom affiché)

var _data: MapData
var _tracked: Node3D
var _heading: Callable = Callable()
var _frame: Control
var _hint: Label
var _zoom: float = 1.0               # px écran par mètre
var _center: Vector2                 # point monde (x, z) au centre du cadre
var _dragging: bool = false
var _hover: Vector2 = Vector2.INF    # souris dans le cadre (INF : dehors)
var _quest: Dictionary = {}          # QuestZones.compute (recalculé sur quest_log_changed)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	Events.ui_close_requested.connect(close)
	Events.death_screen_requested.connect(func(_options: Dictionary) -> void: close())
	Settings.bindings_changed.connect(_refresh_hint)
	Events.quest_log_changed.connect(_on_quest_log_changed)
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
	_refresh_quest()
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
	if _data == null:
		return []
	var out := MapMarks.place_marks(_data.places, world_to_frame)
	if _tracked != null and is_instance_valid(_tracked):
		var p := Vector2(_tracked.global_position.x, _tracked.global_position.z)
		out.append(MapMarks.player_mark(world_to_frame(p), MapMarks.player_yaw(_tracked, _heading)))
	return out


## PNJ (coordonnées du cadre) : voir MapMarks.npc_marks ; plus hovered (sous la souris) et show_name (à nommer : PNJ
## de quête, survol, ou zoom ≥ NPC_NAMES_DETAIL ; un nom qui en chevaucherait un autre est omis, sauf au survol).
func get_npc_marks() -> Array[Dictionary]:
	if _data == null:
		return []
	var out := MapMarks.npc_marks(_data.points, _quest.get("npcs", {}), world_to_frame)
	var all_named := _zoom / get_fit_zoom() >= NPC_NAMES_DETAIL
	var hovered := -1
	var best := NPC_HOVER_PX
	for i in range(out.size()):
		var d := (out[i]["pos"] as Vector2 + Vector2(0, -7)).distance_to(_hover)
		if d <= best:
			best = d
			hovered = i
	for i in range(out.size()):
		out[i]["hovered"] = i == hovered
		out[i]["show_name"] = all_named or i == hovered or out[i]["quest"] != &""
	return out


## Zones des quêtes actives (coordonnées du cadre, rayon en px) : voir MapMarks.zone_marks.
func get_zone_marks() -> Array[Dictionary]:
	return MapMarks.zone_marks(_quest.get("zones", []), world_to_frame, _zoom)


## Survol (coordonnées du cadre ; Vector2.INF = souris hors du cadre) : nomme le PNJ le plus proche.
func set_hover(at: Vector2) -> void:
	if at != _hover:
		_hover = at
		_frame.queue_redraw()


func _on_quest_log_changed() -> void:
	_refresh_quest()
	_frame.queue_redraw()


func _refresh_quest() -> void:
	_quest = QuestZones.compute(_data.points, Quests.get_local_log()) if _data != null else {}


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
	elif event is InputEventMouseMotion:
		set_hover((event as InputEventMouseMotion).position)
		if _dragging:
			pan((event as InputEventMouseMotion).relative)
			_frame.accept_event()


# --- Construction et dessin ----------------------------------------------------------------------

func _build() -> void:
	add_child(UiKit.dim_overlay(Color(0.0, 0.0, 0.0, 0.72), "Dim"))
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
	_frame.mouse_exited.connect(func() -> void: set_hover(Vector2.INF))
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
	var zones := get_zone_marks()
	var marks := get_marks()
	var npcs := get_npc_marks()
	var npc_s := 9.0 + minf(detail, 4.0)
	# Icônes d'abord (zones par-dessus les lieux, PNJ des quêtes par-dessus les autres), noms ensuite, sans
	# chevauchement (_draw_labels).
	for m in marks:
		match m["kind"]:
			&"town":
				MapMarks.draw_town(_frame, m["pos"], 8.0 + minf(detail, 3.0))
			&"site":
				MapMarks.draw_site(_frame, m["pos"], 5.5 + minf(detail, 3.0) * 0.5)
	for z in zones:
		MapMarks.draw_zone(_frame, z["pos"], z["radius"], z["kind"], 2.5)
	for n in npcs:
		if n["quest"] == &"":
			MapMarks.draw_npc(_frame, n["pos"], npc_s, &"")
	for n in npcs:
		if n["quest"] != &"":
			MapMarks.draw_npc(_frame, n["pos"], npc_s + 3.0, n["quest"], font)
	_draw_labels(font, marks, npcs, zones, npc_s)
	for m in marks:
		if m["kind"] == &"player":
			MapMarks.draw_player(_frame, m["pos"], m["yaw"], 12.0)
	_draw_frame_border(full, font)
	_draw_legend(full, font)


## Noms, par priorité : PNJ survolé (toujours), villes, PNJ des quêtes, zones, lieux, autres PNJ nommés. Chaque nom
## essaie sa place préférée puis une autre ; s'il chevauche un nom déjà posé, il est omis (le survol le montre).
func _draw_labels(font: Font, marks: Array[Dictionary], npcs: Array[Dictionary], zones: Array[Dictionary],
		npc_s: float) -> void:
	var reqs: Array[Dictionary] = []
	for n in npcs:
		if n["hovered"]:
			reqs.append(_npc_label(n, npc_s, true))
	for m in marks:
		if m["kind"] == &"town":
			reqs.append({"at": [m["pos"] + Vector2(0, 30)], "text": m["name"], "size": 20, "color": Style.GOLD})
	for want: StringName in [QuestZones.NPC_TARGET, QuestZones.NPC_OFFER]:
		for n in npcs:
			if n["quest"] == want and n["show_name"] and not n["hovered"]:
				reqs.append(_npc_label(n, npc_s, false))
	for z in zones:
		var r := maxf(z["radius"], MapMarks.ZONE_MIN_RADIUS_PX)
		reqs.append({"at": [z["pos"] + Vector2(0, -r - 5.0), z["pos"] + Vector2(0, r + 16.0)], "text": z["label"],
			"size": 14, "color": MapMarks.zone_color(z["kind"]).lightened(0.35)})
	for m in marks:
		if m["kind"] == &"site":   # dessous, dessus, à droite, à gauche
			var half := font.get_string_size(m["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x * 0.5 + 12.0
			reqs.append({"at": [m["pos"] + Vector2(0, 22), m["pos"] + Vector2(0, -12), m["pos"] + Vector2(half, 5),
				m["pos"] + Vector2(-half, 5)], "text": m["name"], "size": 14, "color": Style.INK})
	for n in npcs:
		if n["quest"] == &"" and n["show_name"] and not n["hovered"]:
			reqs.append(_npc_label(n, npc_s, false))
	var placed: Array[Rect2] = []
	for req in reqs:
		for at: Vector2 in req["at"]:
			var rect := MapMarks.label_rect(font, at, req["text"], req["size"])
			if not req.get("force", false) and placed.any(func(o: Rect2) -> bool: return o.intersects(rect)):
				continue
			placed.append(rect)
			MapMarks.draw_label(_frame, font, at, req["text"], req["size"], req["color"])
			break


## Nom d'un PNJ : au-dessus de sa flèche (et de son signe « ? » / « ! »), sinon dessous.
func _npc_label(n: Dictionary, npc_s: float, force: bool) -> Dictionary:
	var quest: bool = n["quest"] != &""
	var s := npc_s + (3.0 if quest else 0.0)
	var top := s + (s * 1.15 + 6.0 if quest else 4.0)
	return {"at": [n["pos"] + Vector2(0, -top), n["pos"] + Vector2(0, 15.0)], "text": n["name"], "size": 13,
		"color": MapMarks.COLOR_NPC_QUEST if quest else Style.INK, "force": force}


## Légende discrète en bas à droite du cadre : zones de chasse / de récolte, PNJ, « ? », « ! ».
func _draw_legend(full: Rect2, font: Font) -> void:
	var rows: Array[Array] = [[&"monster", "Zone de chasse (quête)"], [&"resource", "Zone de récolte (quête)"],
		[&"npc", "PNJ"], [&"target", "À qui parler (quête)"], [&"offer", "Quête à prendre"]]
	var fs := 13
	var w := 0.0
	for r in rows:
		w = maxf(w, font.get_string_size(str(r[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var line_h := 19.0
	var box := Rect2(full.size.x - w - 52.0, full.size.y - rows.size() * line_h - 18.0, w + 40.0, rows.size() * line_h + 10.0)
	_frame.draw_rect(box, Color(Style.DARK, 0.78))
	_frame.draw_rect(box, Color(Style.GOLD, 0.6), false, 1.0)
	for i in range(rows.size()):
		var key: StringName = rows[i][0]
		var icon := box.position + Vector2(16.0, 14.0 + i * line_h)
		match key:
			&"monster", &"resource":
				MapMarks.draw_zone(_frame, icon, 6.0, key, 1.5)
			&"npc":
				MapMarks.draw_npc(_frame, icon + Vector2(0, 6), 11.0, &"")
			_:
				MapMarks.draw_npc(_frame, icon + Vector2(-3, 6), 11.0, key)
				MapMarks.draw_label(_frame, font, icon + Vector2(7.0, 5.0), "?" if key == &"target" else "!", 14,
					MapMarks.COLOR_NPC_QUEST)
		_frame.draw_string(font, icon + Vector2(18.0, 5.0), str(rows[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Style.INK)


func _draw_frame_border(full: Rect2, font: Font) -> void:
	_frame.draw_style_box(MapMarks.gold_frame(6), full)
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
