# Rôle : menu Options en onglets — Graphismes, Son, Contrôles (générés depuis le schéma de Settings) et Touches
# (remappage par clic) ; « Par défaut » par onglet, « Fermer » — ARCHI §4.8, §8.1, §9.2.
# Exécution : client. Écoute Events.options_open_requested / ui_close_requested ; bloque le curseur par
# Events.set_ui_blocking(&"options", …). Sert aussi depuis le menu principal (instancier la scène, add_child) et depuis
# le menu pause (open() direct, retour à la pause sur le signal closed). Aucun réglage n'est recopié ici : chaque ligne
# vient de Settings.get_option_keys / get_option_spec ; les widgets suivent Settings.value_changed sans reboucler.
# Curseurs : le libellé suit en direct, Settings.set_value (qui écrit le disque) n'est appelé qu'à la fin du
# glissement ou sur un changement au clavier ; « Taille de l'interface » ne redimensionne donc pas l'UI sous la souris.
extends Control

signal closed

const PANEL_SIZE := Vector2(760.0, 580.0)   # taille visée ; réduite si l'écran (ou l'échelle de l'interface) l'impose
const SCREEN_MARGIN := 24.0
const WIDGET_WIDTH := 280.0
const BINDINGS_TAB := "Touches"

var _dim: ColorRect
var _panel: PanelContainer
var _tabs: TabContainer
var _rows: Dictionary = {}                     # action -> Button (onglet Touches)
var _widgets: Dictionary = {}                  # clé de réglage -> OptionButton, HSlider ou Button à bascule
var _value_labels: Dictionary = {}             # clé de curseur -> Label de la valeur affichée
var _dragging: Dictionary = {}                 # clé de curseur -> true pendant un glissement
var _listening: StringName = &""


func _ready() -> void:
	_build()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit_panel)
	_fit_panel()
	Events.options_open_requested.connect(open)
	Events.ui_close_requested.connect(close)
	Settings.bindings_changed.connect(_refresh)
	Settings.value_changed.connect(_on_setting_changed)


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_stop_listening()
	_refresh()
	_sync_all()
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


# --- Touches -------------------------------------------------------------------------------------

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


# --- Réglages : widget → Settings ----------------------------------------------------------------

func _on_choice_selected(index: int, key: StringName) -> void:
	var choices: Array = Settings.get_option_spec(key)["choices"]
	Settings.set_value(key, (choices[index] as Array)[0])


func _on_toggled(on: bool, key: StringName) -> void:
	_show_toggle(_widgets[key] as Button, on)
	Settings.set_value(key, on)


## Le libellé suit toujours ; l'enregistrement attend la fin d'un glissement (souris enfoncée = glissement en cours,
## y compris le saut au point cliqué qui précède drag_started). Clavier ou flèches : enregistré tout de suite.
func _on_slider_moved(value: float, key: StringName) -> void:
	(_value_labels[key] as Label).text = _format_value(key, value)
	if _dragging.get(key, false) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	Settings.set_value(key, value)


func _on_slider_drag_started(key: StringName) -> void:
	_dragging[key] = true


func _on_slider_drag_ended(_value_changed: bool, key: StringName) -> void:
	_dragging.erase(key)
	Settings.set_value(key, (_widgets[key] as HSlider).value)   # sans effet si la valeur n'a pas changé


# --- Réglages : Settings → widget (sans signal, donc sans boucle) --------------------------------

func _on_setting_changed(key: StringName, value: Variant) -> void:
	_sync_widget(key, value)
	if key == &"window_mode":
		_update_resolution_row()


func _sync_all() -> void:
	for key: StringName in _widgets:
		_sync_widget(key, Settings.get_value(key))
	_update_resolution_row()


func _sync_widget(key: StringName, value: Variant) -> void:
	if not _widgets.has(key):
		return
	var w: Control = _widgets[key]
	if w is OptionButton:
		var choices: Array = Settings.get_option_spec(key)["choices"]
		for i in choices.size():
			var v: Variant = (choices[i] as Array)[0]
			if typeof(v) == typeof(value) and v == value:
				(w as OptionButton).select(i)
				return
		push_warning("OptionsMenu : valeur « %s » absente des choix de « %s »" % [value, key])
	elif w is HSlider:
		if _dragging.get(key, false):
			return                                   # ne pas arracher le curseur des mains du joueur
		(w as HSlider).set_value_no_signal(float(value))
		(_value_labels[key] as Label).text = _format_value(key, float(value))
	elif w is Button:
		_show_toggle(w as Button, bool(value))


func _show_toggle(button: Button, on: bool) -> void:
	button.set_pressed_no_signal(on)
	button.text = "Activé" if on else "Désactivé"


## La taille de la fenêtre ne s'applique qu'en mode fenêtré.
func _update_resolution_row() -> void:
	if _widgets.has(&"resolution") and _widgets.has(&"window_mode"):
		(_widgets[&"resolution"] as OptionButton).disabled = int(Settings.get_value(&"window_mode")) != 0


## « 75 % » si percent ; sinon nombre entier (ou deux décimales si le pas n'est pas entier), suivi de « unit » s'il
## est donné dans le schéma.
func _format_value(key: StringName, value: float) -> String:
	var spec := Settings.get_option_spec(key)
	if spec.get("percent", false):
		return "%d %%" % roundi(value * 100.0)
	var step: float = spec.get("step", 1.0)
	var text := str(roundi(value)) if is_equal_approx(step, roundf(step)) else "%.2f" % value
	return text + str(spec.get("unit", ""))


# --- Construction --------------------------------------------------------------------------------

## Panneau à PANEL_SIZE, jamais plus grand que la zone visible (échelle de l'interface comprise) : les onglets défilent.
func _fit_panel() -> void:
	if _panel == null:
		return
	var avail := size - Vector2(SCREEN_MARGIN, SCREEN_MARGIN) * 2.0
	_panel.custom_minimum_size = Vector2(minf(PANEL_SIZE.x, avail.x), minf(PANEL_SIZE.y, avail.y)).max(Vector2.ZERO)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.75)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	center.add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Options"
	title.theme_type_variation = &"TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_tabs = TabContainer.new()
	_tabs.name = "Tabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_tabs)
	for section: StringName in Settings.SECTIONS:
		_add_section_tab(section)
	_add_bindings_tab()
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(buttons)
	var close_button := Button.new()
	close_button.name = "CloseButton"
	close_button.text = "Fermer"
	close_button.custom_minimum_size.x = 140.0
	close_button.pressed.connect(close)
	buttons.add_child(close_button)


## Onglet d'une section de Settings : (préréglage de qualité pour les graphismes), une ligne par réglage, « Par défaut ».
func _add_section_tab(section: StringName) -> void:
	var page := _tab_page(String(section), str(Settings.SECTION_TITLES.get(section, section)))
	var list: VBoxContainer = page["list"]
	if section == &"video":
		list.add_child(_preset_row())
		list.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for key: StringName in Settings.get_option_keys(section):
		_add_option_row(grid, key)
	(page["defaults"] as Button).pressed.connect(Settings.reset_section.bind(section))


func _add_bindings_tab() -> void:
	var page := _tab_page("Bindings", BINDINGS_TAB)
	var list: VBoxContainer = page["list"]
	for action in Settings.get_remappable_actions():
		var row := HBoxContainer.new()
		list.add_child(row)
		var label := Label.new()
		label.text = Settings.get_action_label(action)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var button := Button.new()
		button.custom_minimum_size = Vector2(WIDGET_WIDTH, 0.0)
		button.text = Settings.get_binding_text(action)
		button.pressed.connect(begin_listening.bind(action))
		row.add_child(button)
		_rows[action] = button
	(page["defaults"] as Button).pressed.connect(Settings.reset_defaults)


## Page d'onglet : liste défilante + bouton « Par défaut ». Renvoie {"list": VBoxContainer, "defaults": Button}.
func _tab_page(node_name: String, title: String) -> Dictionary:
	var page := VBoxContainer.new()
	page.name = node_name
	page.add_theme_constant_override("separation", 8)
	_tabs.add_child(page)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	var inner := MarginContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top"]:
		inner.add_theme_constant_override("margin_" + side, 10)
	inner.add_theme_constant_override("margin_right", 18)   # place de la barre de défilement
	scroll.add_child(inner)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	inner.add_child(list)
	var footer := HBoxContainer.new()
	page.add_child(footer)
	var defaults := Button.new()
	defaults.name = "DefaultsButton"
	defaults.text = "Par défaut"
	defaults.tooltip_text = "Remet les réglages de cet onglet à leur valeur par défaut."
	footer.add_child(defaults)
	return {"list": list, "defaults": defaults}


func _preset_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PresetRow"
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = "Préréglage"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var touched: Array[String] = []
	for key: StringName in Settings.QUALITY_PRESETS[0]:
		touched.append(str(Settings.get_option_spec(key)["label"]).to_lower())
	label.tooltip_text = "Règle d'un coup : %s." % ", ".join(touched)
	row.add_child(label)
	for level in Settings.QUALITY_PRESET_LABELS.size():
		var b := Button.new()
		b.name = "Preset%d" % level
		b.text = Settings.QUALITY_PRESET_LABELS[level]
		b.custom_minimum_size.x = 80.0
		b.tooltip_text = label.tooltip_text
		b.pressed.connect(Settings.apply_quality_preset.bind(level))
		row.add_child(b)
	return row


## Une ligne : libellé (infobulle = « hint ») + widget selon la forme du réglage (choix, curseur, bouton à bascule).
func _add_option_row(grid: GridContainer, key: StringName) -> void:
	var spec := Settings.get_option_spec(key)
	var hint := str(spec.get("hint", ""))
	var label := Label.new()
	label.text = str(spec["label"])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.tooltip_text = hint
	label.mouse_filter = Control.MOUSE_FILTER_PASS   # pour l'infobulle
	grid.add_child(label)
	var widget: Control
	var cell: Control
	if spec.has("choices"):
		var ob := OptionButton.new()
		for choice: Array in spec["choices"]:
			ob.add_item(str(choice[1]))
		ob.item_selected.connect(_on_choice_selected.bind(key))
		widget = ob
		cell = ob
	elif spec.has("min"):
		var slider := HSlider.new()
		slider.min_value = spec["min"]
		slider.max_value = spec["max"]
		slider.step = spec["step"]
		slider.scrollable = false                    # la molette fait défiler la liste, pas le curseur
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_slider_moved.bind(key))
		slider.drag_started.connect(_on_slider_drag_started.bind(key))
		slider.drag_ended.connect(_on_slider_drag_ended.bind(key))
		var value_label := Label.new()
		value_label.custom_minimum_size.x = 64.0
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_value_labels[key] = value_label
		var hbox := HBoxContainer.new()
		hbox.add_child(slider)
		hbox.add_child(value_label)
		widget = slider
		cell = hbox
	else:
		var toggle := Button.new()                   # bouton à bascule « Activé / Désactivé » : lisible avec le thème
		toggle.toggle_mode = true
		toggle.toggled.connect(_on_toggled.bind(key))
		widget = toggle
		cell = toggle
	widget.name = String(key)
	widget.tooltip_text = hint
	cell.custom_minimum_size.x = WIDGET_WIDTH
	grid.add_child(cell)
	_widgets[key] = widget
	_sync_widget(key, Settings.get_value(key))
