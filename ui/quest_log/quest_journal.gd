# Rôle : journal des quêtes complet (action quest_log_toggle, ou bouton du menu pause) — quêtes visibles en cours avec
# leur description, leurs objectifs et leur progression, puis quêtes terminées ; curseur libre — ARCHI §4.6, §8.1, §9.2.
# Le résumé compact toujours visible reste QuestLog (quest_log.gd) ; ce panneau-ci se lit à la demande.
# Exécution : client (joueur local ; Quests.get_local_log ne contient que les quêtes visibles, les cachées ne quittent
# jamais le serveur). Ajouté par code par hud.gd, qui l'ouvre et le ferme ; se ferme aussi sur
# Events.ui_close_requested (Échap) et à la mort. Source de blocage &"quest_journal".
extends Control

const UiKit := preload("res://ui/ui_kit.gd")
const Style := preload("res://ui/book/card_style.gd")

const PANEL_SIZE := Vector2(620.0, 560.0)    # taille visée ; réduite si l'écran (ou l'échelle de l'interface) l'impose
const SCREEN_MARGIN := 24.0
const SIDE_MARGIN := 150.0                   # côtés : le coin du bouton « Menu » du HUD (hud_menu.gd) reste libre
const DONE_COLOR := Color(0.55, 0.85, 0.5)

var _panel: PanelContainer
var _list: VBoxContainer
var _hint: Label
var _close_button: Button
var _dirty: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_fit_panel)
	_fit_panel()
	Events.ui_close_requested.connect(close)
	Events.death_screen_requested.connect(func(_options: Dictionary) -> void: close())
	Events.quest_log_changed.connect(_on_log_changed)
	Settings.bindings_changed.connect(_refresh_hint)
	_refresh_hint()


func _exit_tree() -> void:
	if visible:
		Events.set_ui_blocking(&"quest_journal", false)


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	if _dirty:
		_rebuild()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Events.set_ui_blocking(&"quest_journal", true)
	if is_inside_tree():
		_close_button.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.set_ui_blocking(&"quest_journal", false)


## Titres des quêtes affichées, dans l'ordre (en cours puis terminées) — sert aux tests.
func get_shown_titles() -> Array[String]:
	if _dirty:
		_rebuild()
	var out: Array[String] = []
	for n: Node in _list.find_children("Title*", "Label", true, false):
		out.append((n as Label).text)
	return out


# --- Contenu -------------------------------------------------------------------------------------

func _on_log_changed() -> void:
	_dirty = true
	if visible:
		_rebuild()


func _rebuild() -> void:
	_dirty = false
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var active: Array[Dictionary] = []
	var done: Array[Dictionary] = []
	for q: Dictionary in Quests.get_local_log():
		match StringName(str(q.get("state", ""))):
			&"active":
				active.append(q)
			&"done":
				done.append(q)
	_list.add_child(_header("En cours (%d)" % active.size()))
	if active.is_empty():
		_list.add_child(_text("Aucune quête en cours. Parle aux habitants de l'île pour en recevoir.", &"MutedLabel"))
	for q in active:
		_list.add_child(_active_block(q))
	if done.is_empty():
		return
	_list.add_child(HSeparator.new())
	_list.add_child(_header("Terminées (%d)" % done.size()))
	for q in done:
		var title := _text(str(q.get("title", "")), &"MutedLabel")
		title.name = "Title%d" % _list.get_child_count()
		_list.add_child(title)


func _active_block(q: Dictionary) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 2)
	var title := _text(str(q.get("title", "")), &"")
	title.name = "Title%d" % _list.get_child_count()
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Style.INK)
	block.add_child(title)
	var desc := str(q.get("description", ""))
	if desc != "":
		block.add_child(_text(desc, &"MutedLabel"))
	for o: Dictionary in q.get("objectives", []):
		var value := int(o.get("value", 0))
		var count := int(o.get("count", 1))
		var line := _text("  • %s  %d/%d" % [str(o.get("text", "")), value, count], &"")
		line.add_theme_font_size_override("font_size", 15)
		line.add_theme_color_override("font_color", DONE_COLOR if value >= count else Style.INK)
		block.add_child(line)
	var pad := Control.new()
	pad.custom_minimum_size.y = 6.0
	block.add_child(pad)
	return block


func _refresh_hint() -> void:
	var key := Settings.get_binding_text(&"quest_log_toggle")
	_hint.text = "%s ou Échap : fermer" % key


# --- Construction --------------------------------------------------------------------------------

func _fit_panel() -> void:
	if _panel == null:
		return
	var avail := size - Vector2(SIDE_MARGIN, SCREEN_MARGIN) * 2.0
	_panel.custom_minimum_size = Vector2(minf(PANEL_SIZE.x, avail.x), minf(PANEL_SIZE.y, avail.y)).max(Vector2.ZERO)


func _build() -> void:
	add_child(UiKit.dim_overlay(Color(0.0, 0.0, 0.0, 0.55)))
	var center := UiKit.full_center()
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	center.add_child(_panel)
	var margin := UiKit.margin_all(14)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Journal des quêtes"
	title.theme_type_variation = &"TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	box.add_child(footer)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.theme_type_variation = &"MutedLabel"
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_hint)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "Fermer"
	_close_button.custom_minimum_size.x = 120.0
	_close_button.pressed.connect(close)
	footer.add_child(_close_button)


func _header(text: String) -> Label:
	return _text(text, &"HeaderLabel")


func _text(text: String, variation: StringName) -> Label:
	var l := Label.new()
	l.text = text
	if variation != &"":
		l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
