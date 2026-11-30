# Rôle : mini-carte en haut à droite du HUD — région autour du joueur local (nord en haut), repère orienté du joueur,
# villes et lieux, nom du lieu courant, touche de la grande carte ; dessous, l'indicateur jour/nuit (day_night.gd),
# intégré au même bloc — ARCHI §9.2. Lit seulement MapData (données du monde) : aucun monstre, aucun réseau.
# Exécution : client. Créée par code dans hud.gd ; MapData arrive par set_map_data (calculée hors du fil principal).
extends Control

const DayNightScript := preload("res://ui/hud/day_night.gd")
const MapMarks := preload("res://ui/map/map_marks.gd")
const Style := preload("res://ui/book/card_style.gd")

const MAP_SIZE := 196.0              # côté (px) de la zone carte
const SPAN_M := 260.0                # mètres couverts par la largeur de la zone carte
const RIGHT_MARGIN := 16.0
const TOP := 14.0
const GAP := 4.0
## Bas du bloc (carte + jour/nuit) : le journal des quêtes se place dessous.
const BOTTOM_Y := TOP + MAP_SIZE + GAP + DayNightScript.PANEL_SIZE.y

var _data: MapData
var _tracked: Node3D
var _heading: Callable = Callable()
var _view: Control
var _day_night: DayNightScript


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -MAP_SIZE - RIGHT_MARGIN
	offset_right = -RIGHT_MARGIN
	offset_top = TOP
	offset_bottom = BOTTOM_Y
	_view = Control.new()
	_view.name = "View"
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.clip_contents = true
	_view.position = Vector2.ZERO
	_view.size = Vector2(MAP_SIZE, MAP_SIZE)
	_view.draw.connect(_draw_view)
	add_child(_view)
	_day_night = DayNightScript.new()
	_day_night.name = "DayNight"
	_day_night.position = Vector2(0.0, MAP_SIZE + GAP)
	_day_night.size = Vector2(MAP_SIZE, DayNightScript.PANEL_SIZE.y)
	add_child(_day_night)
	Settings.bindings_changed.connect(_view.queue_redraw)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_view.queue_redraw()


func set_map_data(data: MapData) -> void:
	_data = data
	_view.queue_redraw()


func has_map_data() -> bool:
	return _data != null


## Suit node (le joueur local ; null = plus personne). heading renvoie le lacet de la vue (radians, 0 = nord) ;
## invalide : rotation du nœud.
func track(node: Node3D, heading: Callable = Callable()) -> void:
	_tracked = node
	_heading = heading


func get_day_night() -> DayNightScript:
	return _day_night


## Point monde (x, z) au centre de la mini-carte : le joueur suivi, sinon le centre de la carte.
func get_center_world() -> Vector2:
	if _tracked != null and is_instance_valid(_tracked):
		return Vector2(_tracked.global_position.x, _tracked.global_position.z)
	if _data != null:
		return _data.world_rect.get_center()
	return Vector2.ZERO


## (x, z) monde → coordonnées de la zone carte (px).
func world_to_view(p: Vector2) -> Vector2:
	return (p - get_center_world()) * (MAP_SIZE / SPAN_M) + Vector2(MAP_SIZE, MAP_SIZE) * 0.5


## Repères dessinés (coordonnées de la zone carte) : {kind: &"town" | &"site" | &"player", name: String, pos: Vector2}.
## Seuls les lieux de WorldDef et le joueur suivi en font partie.
func get_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _data != null:
		var area := Rect2(Vector2.ZERO, Vector2(MAP_SIZE, MAP_SIZE)).grow(8.0)
		for place in _data.places:
			var at := world_to_view(place["pos"])
			if area.has_point(at):
				out.append({"kind": &"town" if place["is_town"] else &"site", "name": place["name"], "pos": at})
	if _tracked != null and is_instance_valid(_tracked):
		out.append({"kind": &"player", "name": "", "pos": world_to_view(get_center_world()), "yaw": _yaw()})
	return out


## Nom du lieu sous le joueur suivi (zone aplanie d'un site), "" hors de tout lieu.
func get_place_name() -> String:
	if _data == null or _tracked == null or not is_instance_valid(_tracked):
		return ""
	return str(_data.place_at(get_center_world()).get("name", ""))


# --- Dessin --------------------------------------------------------------------------------------

func _yaw() -> float:
	if _heading.is_valid():
		return float(_heading.call())
	return _tracked.global_rotation.y


func _draw_view() -> void:
	var full := Rect2(Vector2.ZERO, _view.size)
	_view.draw_rect(full, MapData.COLOR_SEA_DEEP)
	var font := get_theme_default_font()
	if _data == null:
		MapMarks.draw_label(_view, font, Vector2(full.size.x * 0.5, full.size.y * 0.5), "Carte…", 14, Style.MUTED)
	else:
		_draw_terrain(full)
		var here := get_place_name()
		for m in get_marks():
			match m["kind"]:
				&"town":
					MapMarks.draw_town(_view, m["pos"], 6.0)
					if m["name"] != here:   # le lieu courant est déjà nommé en bas de la mini-carte
						MapMarks.draw_label(_view, font, m["pos"] + Vector2(0, 21), m["name"], 12, Style.GOLD)
				&"site":
					MapMarks.draw_site(_view, m["pos"], 4.5)
				&"player":
					MapMarks.draw_player(_view, m["pos"], m["yaw"], 11.0)
	_draw_frame(full, font)


# Portion de l'image sous la zone carte, rognée aux bords de l'image (au-delà : le fond couleur du large).
func _draw_terrain(full: Rect2) -> void:
	var px_scale := MAP_SIZE / SPAN_M * _data.meters_per_pixel        # px écran par pixel d'image
	var half_px := SPAN_M * 0.5 / _data.meters_per_pixel
	var centre_px := _data.world_to_pixel(get_center_world())
	var src := Rect2(centre_px - Vector2(half_px, half_px), Vector2(half_px, half_px) * 2.0)
	var clipped := src.intersection(Rect2(Vector2.ZERO, Vector2(_data.get_size())))
	if clipped.size.x <= 0.0 or clipped.size.y <= 0.0:
		return
	var dest := Rect2(full.position + (clipped.position - src.position) * px_scale, clipped.size * px_scale)
	_view.draw_texture_rect_region(_data.get_texture(), dest, clipped)


func _draw_frame(full: Rect2, font: Font) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(Style.GOLD, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	_view.draw_style_box(sb, full)
	MapMarks.draw_label(_view, font, Vector2(full.size.x * 0.5, 16.0), "N", 13, Style.INK)
	var place := get_place_name()
	if place != "":
		MapMarks.draw_label(_view, font, Vector2(full.size.x * 0.5, full.size.y - 8.0), place, 14, Style.INK)
	var key := Settings.get_binding_text(&"map_toggle")
	var kw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var badge := Rect2(full.size.x - kw - 14.0, 6.0, kw + 8.0, 18.0)
	_view.draw_rect(badge, Color(0.05, 0.04, 0.03, 0.75))
	_view.draw_rect(badge, Color(Style.GOLD, 0.7), false, 1.0)
	_view.draw_string(font, Vector2(badge.position.x + 4.0, badge.position.y + 14.0), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Style.INK)
