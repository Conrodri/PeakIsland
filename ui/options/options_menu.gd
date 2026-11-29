# Rôle : menu Options — liste des touches, remappage par clic, « Par défaut », « Fermer » — ARCHI §8.1, §4.8.
# Exécution : client. Écoute Events.options_open_requested / ui_close_requested ; bloque le curseur par Events.set_ui_blocking(&"options", …).
# Sert aussi depuis le menu principal : instancier la scène, add_child, puis open().
extends Control

signal closed

var _dim: ColorRect
var _rows: Dictionary = {}                     # action -> Button
var _listening: StringName = &""


func _ready() -> void:
	_build()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.options_open_requested.connect(open)
	Events.ui_close_requested.connect(close)
	Settings.bindings_changed.connect(_refresh)


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_stop_listening()
	_refresh()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Events.set_ui_blocking(&"options", true)


func close() -> void:
	if not visible:
		return
	_stop_listening()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.set_ui_blocking(&"options", false)
	closed.emit()


## Une ligne a été cliquée : la prochaine touche ou le prochain bouton de souris devient la nouvelle touche.
func begin_listening(action: StringName) -> void:
	if not _rows.has(action):
		push_error("OptionsMenu.begin_listening : action inconnue « %s »" % action)
		return
	_stop_listening()
	_listening = action
	(_rows[action] as Button).text = "Appuie sur une touche…"


func _input(event: InputEvent) -> void:
	if not visible or _listening == &"":
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		get_viewport().set_input_as_handled()
		if k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE:
			_stop_listening()
			return
		_commit(event)
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if not m.pressed:
			return
		get_viewport().set_input_as_handled()
		_commit(event)


func _commit(event: InputEvent) -> void:
	var action := _listening
	_listening = &""
	Settings.rebind(action, event)
	_refresh()


func _stop_listening() -> void:
	if _listening != &"" and _rows.has(_listening):
		(_rows[_listening] as Button).text = Settings.get_binding_text(_listening)
	_listening = &""


func _refresh() -> void:
	for action: StringName in _rows:
		(_rows[action] as Button).text = Settings.get_binding_text(action)
	_listening = &""


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Options — touches"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460.0, 420.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for action in Settings.get_remappable_actions():
		var row := HBoxContainer.new()
		list.add_child(row)
		var label := Label.new()
		label.text = Settings.get_action_label(action)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var button := Button.new()
		button.custom_minimum_size = Vector2(190.0, 0.0)
		button.text = Settings.get_binding_text(action)
		button.pressed.connect(begin_listening.bind(action))
		row.add_child(button)
		_rows[action] = button
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	var defaults := Button.new()
	defaults.text = "Par défaut"
	defaults.pressed.connect(Settings.reset_defaults)
	buttons.add_child(defaults)
	var close_button := Button.new()
	close_button.text = "Fermer"
	close_button.pressed.connect(close)
	buttons.add_child(close_button)
