# Rôle : dessin des repères communs à la mini-carte et à la grande carte (ville, lieu, joueur orienté, nom de lieu).
# Exécution : client. Fonctions statiques appelées pendant le dessin d'un CanvasItem.
extends RefCounted

const COLOR_OUTLINE := Color(0.1, 0.07, 0.05)
const COLOR_TOWN := Color(0.93, 0.76, 0.4)
const COLOR_TOWN_ROOF := Color(0.72, 0.27, 0.2)
const COLOR_SITE := Color(0.9, 0.86, 0.76)
const COLOR_PLAYER := Color(1.0, 0.98, 0.92)
const COLOR_PLAYER_EDGE := Color(0.78, 0.15, 0.1)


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
