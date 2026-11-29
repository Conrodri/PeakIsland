# Rôle : menu principal — nom du joueur, Solo, Héberger, Rejoindre (adresse, port), Options, Quitter — ARCHI §4.3.
# Exécution : client (jamais instancié sur un serveur dédié). Les messages d'erreur s'affichent sous les boutons.
extends Control

const OPTIONS_SCENE_PATH := "res://ui/options/options_menu.tscn"

var _name_edit: LineEdit
var _host_port_edit: LineEdit
var _address_edit: LineEdit
var _join_port_edit: LineEdit
var _status: Label
var _buttons: Array[Button] = []
var _options: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_name_edit.text = Net._get_profile_name()
	_add_options_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		Events.ui_close_requested.emit()   # ferme le menu Options s'il est ouvert (il écoute ce signal)
		get_viewport().set_input_as_handled()


## Affiche un message d'erreur (refus, connexion perdue…).
func show_error(text: String) -> void:
	_status.add_theme_color_override(&"font_color", Color(1.0, 0.45, 0.4))
	_status.text = text


func _show_info(text: String) -> void:
	_status.remove_theme_color_override(&"font_color")
	_status.text = text


# --- Construction ---------------------------------------------------------------------------------

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.11, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override(&"separation", 10)
	center.add_child(box)

	var title := Label.new()
	title.text = "PeakIsland"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 40)
	box.add_child(title)

	_name_edit = _labeled_edit(box, "Nom du joueur", "Ton nom")
	_name_edit.max_length = Net.MAX_NAME_LENGTH

	box.add_child(HSeparator.new())
	_add_button(box, "Solo", _on_solo)

	var host_row := HBoxContainer.new()
	box.add_child(host_row)
	_host_port_edit = _port_edit(host_row)
	_add_button(host_row, "Héberger", _on_host).size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var join_row := HBoxContainer.new()
	box.add_child(join_row)
	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "Adresse du serveur"
	_address_edit.text = "127.0.0.1"
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_address_edit)
	_join_port_edit = _port_edit(join_row)
	_add_button(join_row, "Rejoindre", _on_join)

	box.add_child(HSeparator.new())
	_add_button(box, "Options", _on_options)
	_add_button(box, "Quitter", _on_quit)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(380, 48)
	box.add_child(_status)


func _labeled_edit(parent: Control, label_text: String, placeholder: String) -> LineEdit:
	var label := Label.new()
	label.text = label_text
	parent.add_child(label)
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	parent.add_child(edit)
	return edit


func _port_edit(parent: Control) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = str(Net.DEFAULT_PORT)
	edit.placeholder_text = "Port"
	edit.tooltip_text = "Port"
	edit.custom_minimum_size = Vector2(80, 0)
	edit.max_length = 5
	parent.add_child(edit)
	return edit


func _add_button(parent: Control, text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(handler)
	parent.add_child(b)
	_buttons.append(b)
	return b


func _add_options_menu() -> void:
	var packed := load(OPTIONS_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Menu principal : menu Options illisible (%s)" % OPTIONS_SCENE_PATH)
		return
	_options = packed.instantiate() as Control
	add_child(_options)


# --- Actions --------------------------------------------------------------------------------------

func _on_solo() -> void:
	if not _apply_name():
		return
	_report(Net.start_solo(), "Impossible de lancer la partie solo")


func _on_host() -> void:
	if not _apply_name():
		return
	var port := _read_port(_host_port_edit)
	if port == 0:
		return
	var err := Net.host(port)
	if err == ERR_CANT_CREATE:
		show_error("Impossible d'héberger sur le port %d : il est peut-être déjà utilisé." % port)
		return
	_report(err, "Impossible d'héberger la partie")


func _on_join() -> void:
	if not _apply_name():
		return
	var address := _address_edit.text.strip_edges()
	if address == "":
		show_error("Indique l'adresse du serveur.")
		return
	var port := _read_port(_join_port_edit)
	if port == 0:
		return
	var err := Net.join(address, port)
	if err != OK:
		_report(err, "Impossible de rejoindre %s:%d" % [address, port])
		return
	_set_buttons_enabled(false)
	_show_info("Connexion à %s:%d…" % [address, port])


func _on_options() -> void:
	if _options == null:
		show_error("Le menu Options est indisponible.")
		return
	Events.options_open_requested.emit()


func _on_quit() -> void:
	get_tree().quit()


func _apply_name() -> bool:
	var n := _name_edit.text.strip_edges()
	if n == "":
		show_error("Entre un nom de joueur.")
		return false
	if not Net._set_profile_name(n):
		show_error("Impossible d'enregistrer le profil (user://profile.cfg).")
		return false
	return true


## 0 si invalide (message affiché).
func _read_port(edit: LineEdit) -> int:
	var t := edit.text.strip_edges()
	if not t.is_valid_int() or t.to_int() < 1 or t.to_int() > 65535:
		show_error("Port invalide : entre un nombre entre 1 et 65535.")
		return 0
	return t.to_int()


func _report(err: Error, what: String) -> void:
	if err == OK:
		return
	show_error("%s (%s)." % [what, error_string(err)])


func _set_buttons_enabled(enabled: bool) -> void:
	for b in _buttons:
		b.disabled = not enabled
