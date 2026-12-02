# Rôle : réticule au centre de l'écran ; en mode combat (livre ouvert) il prend un anneau doré — ARCHI §9.4.
# Un point central net (contour sombre) marque le pixel exact visé : les cartes en visée libre partent vers le point
# sous ce point (§11.1), c'est lui qu'on pose sur l'œil du cyclope.
# Masqué quand le curseur est libre (le HUD règle visible).
# Exécution : client. Créé par code dans hud.gd.
extends Control

const Style := preload("res://ui/book/card_style.gd")

var _combat: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_combat(on: bool) -> void:
	_combat = on
	queue_redraw()


func is_combat() -> bool:
	return _combat


func _draw() -> void:
	var c := (size * 0.5).round()
	var shadow := Color(0, 0, 0, 0.7)
	if _combat:
		draw_arc(c, 11.0, 0.0, TAU, 40, shadow, 4.0, true)
		draw_arc(c, 11.0, 0.0, TAU, 40, Style.GOLD, 2.0, true)
		_draw_dot(c, Style.GOLD)
	else:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * 4.0, c + d * 10.0, shadow, 4.0)
			draw_line(c + d * 4.0, c + d * 10.0, Color(1, 1, 1, 0.9), 2.0)
		_draw_dot(c, Color(1, 1, 1, 0.95))


## Point de visée : 3 px de diamètre sur un contour sombre de 1 px, lisible sur le ciel comme sur l'herbe.
func _draw_dot(c: Vector2, color: Color) -> void:
	draw_circle(c, 2.6, Color(0, 0, 0, 0.75))
	draw_circle(c, 1.5, color)
