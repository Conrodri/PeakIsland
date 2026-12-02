# Rôle : mini-carte en haut à droite du HUD — région autour du joueur local (nord en haut), repère orienté du joueur,
# villes et lieux, PNJ (flèches, or pour ceux des quêtes), zones des quêtes actives (cercles), flèches de bord vers un
# PNJ ou une zone de quête hors cadre, nom du lieu courant, touche de la grande carte ; dessous, l'indicateur jour/nuit
# (day_night.gd), intégré au même bloc — ARCHI §9.2. Lit seulement MapData (données du monde, points des scènes) et
# le journal local des quêtes visibles (QuestZones) : aucun monstre vivant, aucun réseau.
# Exécution : client. Créée par code dans hud.gd ; MapData arrive par set_map_data (calculée hors du fil principal).
extends Control

const DayNightScript := preload("res://ui/hud/day_night.gd")
const MapMarks := preload("res://ui/map/map_marks.gd")
const QuestZones := preload("res://ui/map/quest_zones.gd")
const Style := preload("res://ui/book/card_style.gd")

const MAP_SIZE := 196.0              # côté (px) de la zone carte
const SPAN_M := 260.0                # mètres couverts par la largeur de la zone carte
const RIGHT_MARGIN := 16.0
const TOP := 14.0
const GAP := 4.0
## Bas du bloc (carte + jour/nuit) : le journal des quêtes se place dessous.
const BOTTOM_Y := TOP + MAP_SIZE + GAP + DayNightScript.PANEL_SIZE.y
const MOVE_REDRAW_PX := 0.5          # déplacement (px de la mini-carte) à partir duquel on redessine
const TURN_REDRAW_RAD := 0.0175      # rotation (≈ 1°) à partir de laquelle on redessine
const EDGE_ARROW_GAP := 12.0         # px minimum entre deux flèches de bord

var _data: MapData
var _tracked: Node3D
var _heading: Callable = Callable()
var _view: Control
var _day_night: DayNightScript
var _drawn_center: Vector2 = Vector2.INF   # centre et lacet du dernier dessin demandé
var _drawn_yaw: float = 0.0
var _redraw_requests: int = 0
var _quest: Dictionary = {}                # QuestZones.compute : zones, PNJ de quête (recalculé sur quest_log_changed)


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
	Settings.bindings_changed.connect(_request_redraw)
	visibility_changed.connect(_request_redraw)
	Events.quest_log_changed.connect(_on_quest_log_changed)


## Ne redessine que si le joueur a bougé (> MOVE_REDRAW_PX) ou tourné (> TURN_REDRAW_RAD) depuis le dernier dessin ;
## les données, la touche et la visibilité demandent leur propre dessin.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var center := get_center_world()
	var yaw := _current_yaw()
	if (center - _drawn_center).length() * (MAP_SIZE / SPAN_M) > MOVE_REDRAW_PX 			or absf(angle_difference(yaw, _drawn_yaw)) > TURN_REDRAW_RAD:
		_request_redraw()


func set_map_data(data: MapData) -> void:
	_data = data
	_refresh_quest()
	_request_redraw()


## Nombre de dessins demandés depuis la création (tests : la mini-carte ne redessine pas sans mouvement).
func get_redraw_requests() -> int:
	return _redraw_requests


func _request_redraw() -> void:
	if _view == null:
		return
	_redraw_requests += 1
	_drawn_center = get_center_world()
	_drawn_yaw = _current_yaw()
	_view.queue_redraw()


func has_map_data() -> bool:
	return _data != null


## Suit node (le joueur local ; null = plus personne). heading renvoie le lacet de la vue (radians, 0 = nord) ;
## invalide : rotation du nœud.
func track(node: Node3D, heading: Callable = Callable()) -> void:
	_tracked = node
	_heading = heading
	_request_redraw()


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
		out = MapMarks.place_marks(_data.places, world_to_view, Rect2(Vector2.ZERO, Vector2(MAP_SIZE, MAP_SIZE)).grow(8.0))
	if _tracked != null and is_instance_valid(_tracked):
		out.append(MapMarks.player_mark(world_to_view(get_center_world()), MapMarks.player_yaw(_tracked, _heading)))
	return out


## PNJ dans la zone carte (coordonnées de la zone carte) : voir MapMarks.npc_marks.
func get_npc_marks() -> Array[Dictionary]:
	if _data == null:
		return []
	return MapMarks.npc_marks(_data.points, _quest.get("npcs", {}), world_to_view, _view_rect().grow(4.0))


## Zones des quêtes actives qui touchent la zone carte : voir MapMarks.zone_marks (rayon en px).
func get_zone_marks() -> Array[Dictionary]:
	return MapMarks.zone_marks(_quest.get("zones", []), world_to_view, MAP_SIZE / SPAN_M, _view_rect())


## Flèches de bord : {kind: &"npc" | &"monster" | &"resource", pos (sur le bord), dir} — une par PNJ cible d'une quête
## active hors cadre, et une par objectif dont aucune zone ne touche la zone carte (vers sa zone la plus proche).
func get_edge_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _data == null:
		return out
	var rect := _view_rect()
	var npc_kinds: Dictionary = _quest.get("npcs", {})
	if _data.points != null:
		for n: Dictionary in _data.points.npcs:
			if npc_kinds.get(n["npc_id"], &"") != QuestZones.NPC_TARGET:
				continue
			var at := world_to_view(n["pos"])
			if not rect.has_point(at):
				out.append(_edge_mark(&"npc", rect, at))
	var nearest: Dictionary = {}   # groupe → zone la plus proche (centre en px), ou true si une zone est visible
	var centre := rect.get_center()
	for z: Dictionary in _quest.get("zones", []):
		var group: String = z["group"]
		if nearest.get(group) is bool:
			continue
		var at := world_to_view(z["pos"])
		if rect.grow(float(z["radius"]) * MAP_SIZE / SPAN_M).has_point(at):
			nearest[group] = true
		elif not nearest.has(group) or at.distance_to(centre) < (nearest[group]["at"] as Vector2).distance_to(centre):
			nearest[group] = {"at": at, "kind": z["kind"]}
	for group: String in nearest:
		if nearest[group] is Dictionary:
			out.append(_edge_mark(nearest[group]["kind"], rect, nearest[group]["at"]))
	_spread_edge_marks(out)
	return out


## Écarte le long du bord (puis ramène dans la vue) les flèches de bord qui se chevaucheraient.
static func _spread_edge_marks(marks: Array[Dictionary]) -> void:
	for i in range(marks.size()):
		for _try in range(marks.size()):
			var clash := false
			for j in range(i):
				if (marks[i]["pos"] as Vector2).distance_to(marks[j]["pos"]) < EDGE_ARROW_GAP:
					clash = true
					break
			if not clash:
				break
			var d := (marks[i]["dir"] as Vector2).normalized()
			var moved := (marks[i]["pos"] as Vector2) + Vector2(-d.y, d.x) * EDGE_ARROW_GAP
			var inset := Vector2(MapMarks.EDGE_INSET, MapMarks.EDGE_INSET)
			marks[i]["pos"] = moved.clamp(inset, Vector2(MAP_SIZE, MAP_SIZE) - inset)


## Nom du lieu sous le joueur suivi (zone aplanie d'un site), "" hors de tout lieu.
func get_place_name() -> String:
	if _data == null or _tracked == null or not is_instance_valid(_tracked):
		return ""
	return str(_data.place_at(get_center_world()).get("name", ""))


func _on_quest_log_changed() -> void:
	_refresh_quest()
	_request_redraw()


func _refresh_quest() -> void:
	_quest = QuestZones.compute(_data.points, Quests.get_local_log()) if _data != null else {}


func _view_rect() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(MAP_SIZE, MAP_SIZE))


func _edge_mark(kind: StringName, rect: Rect2, target: Vector2) -> Dictionary:
	return {"kind": kind, "pos": MapMarks.edge_point(rect, target), "dir": target - rect.get_center()}


# --- Dessin --------------------------------------------------------------------------------------

# Lacet de la vue du joueur suivi (0 sans joueur).
func _current_yaw() -> float:
	if _tracked == null or not is_instance_valid(_tracked):
		return 0.0
	return MapMarks.player_yaw(_tracked, _heading)


func _draw_view() -> void:
	var full := Rect2(Vector2.ZERO, _view.size)
	_view.draw_rect(full, MapData.COLOR_SEA_DEEP)
	var font := get_theme_default_font()
	var here := get_place_name()   # une seule fois par dessin (nom en bas de la mini-carte, lieu courant non répété)
	if _data == null:
		MapMarks.draw_label(_view, font, Vector2(full.size.x * 0.5, full.size.y * 0.5), "Carte…", 14, Style.MUTED)
	else:
		_draw_terrain(full)
		var marks := get_marks()
		for m in marks:
			if m["kind"] in [&"town", &"site"]:
				_draw_place(m, font, here)
		for z in get_zone_marks():
			MapMarks.draw_zone(_view, z["pos"], z["radius"], z["kind"], 2.0)
		var npcs := get_npc_marks()
		for n in npcs:   # PNJ ordinaires d'abord, ceux des quêtes par-dessus
			if n["quest"] == &"":
				MapMarks.draw_npc(_view, n["pos"], 7.0, &"")
		for n in npcs:
			if n["quest"] != &"":
				MapMarks.draw_npc(_view, n["pos"], 9.0, n["quest"], font)
		for e in get_edge_marks():
			var color := MapMarks.COLOR_NPC_QUEST if e["kind"] == &"npc" else MapMarks.zone_color(e["kind"])
			MapMarks.draw_edge_arrow(_view, e["pos"], e["dir"], 10.0, color)
		for m in marks:
			if m["kind"] == &"player":
				MapMarks.draw_player(_view, m["pos"], m["yaw"], 11.0)
	_draw_frame(full, font, here)


func _draw_place(m: Dictionary, font: Font, here: String) -> void:
	match m["kind"]:
		&"town":
			MapMarks.draw_town(_view, m["pos"], 6.0)
			if m["name"] != here:   # le lieu courant est déjà nommé en bas de la mini-carte
				MapMarks.draw_label(_view, font, m["pos"] + Vector2(0, 21), m["name"], 12, Style.GOLD)
		&"site":
			MapMarks.draw_site(_view, m["pos"], 4.5)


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


func _draw_frame(full: Rect2, font: Font, here: String) -> void:
	_view.draw_style_box(MapMarks.gold_frame(4), full)
	MapMarks.draw_label(_view, font, Vector2(full.size.x * 0.5, 16.0), "N", 13, Style.INK)
	if here != "":
		MapMarks.draw_label(_view, font, Vector2(full.size.x * 0.5, full.size.y - 8.0), here, 14, Style.INK)
	var key := Settings.get_binding_text(&"map_toggle")
	var kw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var badge := Rect2(full.size.x - kw - 14.0, 6.0, kw + 8.0, 18.0)
	_view.draw_rect(badge, Color(Style.DARK, 0.75))
	_view.draw_rect(badge, Color(Style.GOLD, 0.7), false, 1.0)
	_view.draw_string(font, Vector2(badge.position.x + 4.0, badge.position.y + 14.0), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Style.INK)
