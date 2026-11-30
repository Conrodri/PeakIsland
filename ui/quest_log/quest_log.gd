# Rôle : journal des quêtes visibles en cours, compact, en haut à droite (sous la mini-carte et l'indicateur jour/nuit)
# — ARCHI §4.6.
# Reconstruit sur Events.quest_log_changed ; masqué s'il n'y a aucune quête en cours.
# Exécution : client (joueur local ; les quêtes cachées ne quittent jamais le serveur).
extends Control

const Style := preload("res://ui/book/card_style.gd")
const MinimapScript := preload("res://ui/map/minimap.gd")
const WIDTH := 290.0
const MAX_QUESTS := 5

var _panel: PanelContainer
var _box: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.theme_type_variation = &"HudPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -WIDTH - 16.0
	_panel.offset_right = -16.0
	_panel.offset_top = MinimapScript.BOTTOM_Y + 8.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	_panel.add_child(_box)
	Events.quest_log_changed.connect(_rebuild)
	_rebuild()


func shown_quest_count() -> int:
	return maxi(0, _box.get_child_count() - 1) if _panel.visible else 0


func _rebuild() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var active: Array[Dictionary] = []
	for q: Dictionary in Quests.get_local_log():
		if StringName(str(q.get("state", ""))) == &"active":
			active.append(q)
	_panel.visible = not active.is_empty()
	if active.is_empty():
		return
	_box.add_child(_label("Quêtes", &"HeaderLabel", 16, Style.GOLD))
	var shown := 0
	for q in active:
		if shown >= MAX_QUESTS:
			break
		shown += 1
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 0)
		block.add_child(_label(str(q.get("title", "")), &"HudLabel", 15, Style.INK))
		for o: Dictionary in q.get("objectives", []):
			var value := int(o.get("value", 0))
			var count := int(o.get("count", 1))
			var color := Style.MUTED if value < count else Color(0.55, 0.85, 0.5)
			block.add_child(_label("  • %s  %d/%d" % [str(o.get("text", "")), value, count], &"HudLabel", 13, color))
		_box.add_child(block)


func _label(text: String, variation: StringName, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 24.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
