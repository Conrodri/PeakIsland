# Rôle : dessin des repères communs à la mini-carte et à la grande carte (ville, lieu, joueur orienté, nom de lieu,
# PNJ en flèche, zones de quête en cercle, flèche de bord vers un repère hors cadre).
# Exécution : client. Fonctions statiques appelées pendant le dessin d'un CanvasItem.
extends RefCounted

const Style := preload("res://ui/book/card_style.gd")

const COLOR_OUTLINE := Color(0.1, 0.07, 0.05)
const COLOR_TOWN := Color(0.93, 0.76, 0.4)
const COLOR_TOWN_ROOF := Color(0.72, 0.27, 0.2)
const COLOR_SITE := Color(0.9, 0.86, 0.76)
const COLOR_PLAYER := Color(1.0, 0.98, 0.92)
const COLOR_PLAYER_EDGE := Color(0.78, 0.15, 0.1)
const COLOR_NPC := Color(0.93, 0.9, 0.82)              # PNJ ordinaire : flèche claire
const COLOR_NPC_QUEST := Color(1.0, 0.8, 0.3)          # PNJ de quête (à qui parler, quête à prendre) : or vif
const COLOR_ZONE_MONSTER := Color(0.96, 0.33, 0.24)    # zone de chasse d'une quête
const COLOR_ZONE_RESOURCE := Color(0.72, 0.52, 1.0)    # zone de récolte d'une quête (violet : ni eau, ni herbe, ni sable)
const ZONE_FILL_ALPHA := 0.16
const ZONE_MIN_RADIUS_PX := 7.0                        # une petite zone reste visible en vue d'ensemble
const EDGE_INSET := 9.0                                # px entre le bord de la vue et la pointe d'une flèche de bord

## Bordures dorées déjà construites, par rayon de coin (un StyleBoxFlat par image coûtait une allocation).
static var _frames: Dictionary = {}


## Lacet de la vue du joueur suivi (radians, 0 = nord) : heading s'il est valide, sinon la rotation du nœud.
static func player_yaw(tracked: Node3D, heading: Callable) -> float:
	if heading.is_valid():
		return float(heading.call())
	return tracked.global_rotation.y


## Repères des lieux de WorldDef : {kind: &"town" | &"site", name, pos}, pos = to_view.call(place["pos"]) (Callable
## Vector2 → Vector2). Si area a une surface, seuls les lieux dont la position tombe dedans sont gardés.
static func place_marks(places: Array, to_view: Callable, area: Rect2 = Rect2()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for place: Dictionary in places:
		var at: Vector2 = to_view.call(place["pos"])
		if area.has_area() and not area.has_point(at):
			continue
		out.append({"kind": &"town" if place["is_town"] else &"site", "name": place["name"], "pos": at})
	return out


## Repère du joueur suivi à la position at (coordonnées de la vue), orienté selon yaw.
static func player_mark(at: Vector2, yaw: float) -> Dictionary:
	return {"kind": &"player", "name": "", "pos": at, "yaw": yaw}


## Repères des PNJ de points (MapPoints) : {kind: &"npc", npc_id, name, pos, quest: &"" | &"target" | &"offer"} ;
## npc_kinds : npc_id → rôle de quête (QuestZones.compute). Si area a une surface, seuls les PNJ dedans sont gardés.
static func npc_marks(points: MapPoints, npc_kinds: Dictionary, to_view: Callable, area: Rect2 = Rect2()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if points == null:
		return out
	for n: Dictionary in points.npcs:
		var at: Vector2 = to_view.call(n["pos"])
		if area.has_area() and not area.has_point(at):
			continue
		var def := Db.npc(n["npc_id"])
		out.append({"kind": &"npc", "npc_id": n["npc_id"], "name": def.display_name if def != null else String(n["npc_id"]),
			"pos": at, "quest": npc_kinds.get(n["npc_id"], &"")})
	return out


## Repères des zones de quête : {kind: &"monster" | &"resource", pos, radius (px), label, group} ; px_per_m = échelle
## de la vue. Si area a une surface, seules les zones qui la touchent sont gardées.
static func zone_marks(zones: Array, to_view: Callable, px_per_m: float, area: Rect2 = Rect2()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: Dictionary in zones:
		var at: Vector2 = to_view.call(z["pos"])
		var r := float(z["radius"]) * px_per_m
		if area.has_area() and not area.grow(r).has_point(at):
			continue
		out.append({"kind": z["kind"], "pos": at, "radius": r, "label": z["label"], "group": z["group"]})
	return out


## Point du bord de rect (rentré de inset) dans la direction de target vu depuis le centre de rect.
static func edge_point(rect: Rect2, target: Vector2, inset: float = EDGE_INSET) -> Vector2:
	var c := rect.get_center()
	var d := target - c
	if d.is_zero_approx():
		return c
	var half := rect.size * 0.5 - Vector2(inset, inset)
	var t := minf(half.x / maxf(absf(d.x), 0.0001), half.y / maxf(absf(d.y), 0.0001))
	return c + d * minf(t, 1.0)


static func zone_color(kind: StringName) -> Color:
	return COLOR_ZONE_MONSTER if kind == &"monster" else COLOR_ZONE_RESOURCE


## Zone de quête : disque translucide, contour sombre puis contour coloré.
static func draw_zone(ci: CanvasItem, at: Vector2, radius: float, kind: StringName, width: float) -> void:
	var c := zone_color(kind)
	var r := maxf(radius, ZONE_MIN_RADIUS_PX)
	ci.draw_circle(at, r, Color(c, ZONE_FILL_ALPHA))
	ci.draw_arc(at, r, 0.0, TAU, 64, Color(COLOR_OUTLINE, 0.75), width + 2.0, true)
	ci.draw_arc(at, r, 0.0, TAU, 64, c, width, true)


## PNJ : flèche pointe en bas, la pointe posée sur at ; s = hauteur (px). quest : &"" (ordinaire), &"target"
## (« ? ») ou &"offer" (« ! ») — or vif et signe au-dessus si font n'est pas nul.
static func draw_npc(ci: CanvasItem, at: Vector2, s: float, quest: StringName, font: Font = null) -> void:
	var color := COLOR_NPC if quest == &"" else COLOR_NPC_QUEST
	var w := s * 0.62
	var pts := PackedVector2Array([at, at + Vector2(-w, -s), at + Vector2(0, -s * 0.72), at + Vector2(w, -s)])
	ci.draw_colored_polygon(pts, color)
	ci.draw_polyline(_closed(pts), COLOR_OUTLINE, 1.5, true)
	if quest != &"" and font != null:
		var size := int(round(s * 1.15))
		draw_label(ci, font, at + Vector2(0, -s - 3.0), "?" if quest == &"target" else "!", size, COLOR_NPC_QUEST)


## Flèche de bord : triangle dont la pointe (at) regarde dans la direction dir.
static func draw_edge_arrow(ci: CanvasItem, at: Vector2, dir: Vector2, s: float, color: Color) -> void:
	var d := dir.normalized() if not dir.is_zero_approx() else Vector2.UP
	var side := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([at, at - d * s + side * s * 0.6, at - d * s * 0.7, at - d * s - side * s * 0.6])
	ci.draw_colored_polygon(pts, color)
	ci.draw_polyline(_closed(pts), COLOR_OUTLINE, 1.5, true)


## Bordure dorée sans fond (cadre de la carte), mise en cache par rayon de coin : à passer à draw_style_box.
static func gold_frame(corner_radius: int) -> StyleBoxFlat:
	if not _frames.has(corner_radius):
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = Color(Style.GOLD, 0.85)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(corner_radius)
		_frames[corner_radius] = sb
	return _frames[corner_radius]


## Direction (x, z) de la vue pour un lacet (0 = vers -Z, le nord de la carte ; même convention que CameraRig.yaw).
static func heading_dir(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


## Ville : maisonnette (corps doré, toit rouge), taille s = demi-largeur en pixels.
static func draw_town(ci: CanvasItem, at: Vector2, s: float) -> void:
	var body := PackedVector2Array([at + Vector2(-s, -s * 0.1), at + Vector2(s, -s * 0.1), at + Vector2(s, s),
		at + Vector2(-s, s)])
	var roof := PackedVector2Array([at + Vector2(-s * 1.3, -s * 0.1), at + Vector2(0, -s * 1.2),
		at + Vector2(s * 1.3, -s * 0.1)])
	ci.draw_colored_polygon(body, COLOR_TOWN)
	ci.draw_colored_polygon(roof, COLOR_TOWN_ROOF)
	ci.draw_polyline(_closed(body), COLOR_OUTLINE, 1.5, true)
	ci.draw_polyline(_closed(roof), COLOR_OUTLINE, 1.5, true)


## Lieu (camp, carrière, antre…) : losange clair.
static func draw_site(ci: CanvasItem, at: Vector2, s: float) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -s), at + Vector2(s, 0), at + Vector2(0, s), at + Vector2(-s, 0)])
	ci.draw_colored_polygon(pts, COLOR_SITE)
	ci.draw_polyline(_closed(pts), COLOR_OUTLINE, 1.5, true)


## Joueur : flèche pointée dans la direction de la vue.
static func draw_player(ci: CanvasItem, at: Vector2, yaw: float, s: float) -> void:
	var d := heading_dir(yaw)
	var side := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([at + d * s, at - d * s * 0.7 + side * s * 0.6, at - d * s * 0.35,
		at - d * s * 0.7 - side * s * 0.6])
	ci.draw_circle(at, s * 1.1, Color(0, 0, 0, 0.3))
	ci.draw_colored_polygon(pts, COLOR_PLAYER_EDGE)
	ci.draw_polyline(_closed(pts), COLOR_PLAYER, 1.5, true)


## Rectangle occupé par draw_label(font, at, text, font_size) (contour compris).
static func label_rect(font: Font, at: Vector2, text: String, font_size: int) -> Rect2:
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	return Rect2(at.x - sz.x * 0.5 - 2.0, at.y - font.get_ascent(font_size) - 2.0, sz.x + 4.0, sz.y + 4.0)


## Texte centré horizontalement sur at (ligne de base à at.y), avec contour sombre.
static func draw_label(ci: CanvasItem, font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := Vector2(at.x - w * 0.5, at.y)
	ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.85))
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out
