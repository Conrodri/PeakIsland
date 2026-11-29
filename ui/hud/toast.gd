# Rôle : messages brefs en haut de l'écran : Events.toast et cartes obtenues (Events.card_obtained_local) — ARCHI §4.1.
# Exécution : client.
extends Control

const Style := preload("res://ui/book/card_style.gd")
const MAX_MESSAGES := 5
const HOLD_S := 3.2
const FADE_S := 0.5

var _list: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -1                                     # sous les panneaux (livre complet, dialogues…) du même HUD
	_list = VBoxContainer.new()
	_list.name = "Messages"
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override("separation", 4)
	_list.anchor_left = 0.5
	_list.anchor_right = 0.5
	_list.offset_top = 92.0
	_list.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_list)
	Events.toast.connect(_on_toast)
	Events.card_obtained_local.connect(_on_card_obtained)


func message_count() -> int:
	return _list.get_child_count()


func push(text: String, accent: Color = Style.GOLD) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HudPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if sb != null:
		sb.border_color = accent
		panel.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"HudLabel"
	panel.add_child(l)
	_list.add_child(panel)
	while _list.get_child_count() > MAX_MESSAGES:
		var old := _list.get_child(0)
		_list.remove_child(old)
		old.queue_free()
	if not is_inside_tree():
		return
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.15)
	tw.tween_interval(HOLD_S)
	tw.tween_property(panel, "modulate:a", 0.0, FADE_S)
	tw.tween_callback(panel.queue_free)


func _on_toast(text: String) -> void:
	push(text, Style.GOLD)


func _on_card_obtained(card_id: StringName, count: int) -> void:
	var def := Db.card(card_id)
	if def == null:
		return                                       # Db a déjà journalisé l'identifiant inconnu
	var text := "Carte obtenue : %s" % def.display_name
	if count > 1:
		text += " ×%d" % count
	push(text, Style.category_color(def.category))
