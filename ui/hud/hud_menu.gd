# Rôle : bouton « Menu (Échap) » discret, toujours visible en haut à gauche du HUD (sous le compteur d'images/s), et
# petite aide des touches principales (livre, carte, journal, interagir) — pour le joueur qui ne connaît pas ses
# touches — ARCHI §8.1, §9.2. Touches lues dans Settings, à jour après un remappage (Settings.bindings_changed).
# L'aide se masque tant qu'un panneau à curseur libre est ouvert (elle passerait sur le panneau) ; le bouton reste,
# sauf sous un panneau qui occupe tout l'écran (livre complet : hidden_when, interrogé à chaque image).
# Exécution : client. Ajouté par code par hud.gd, au-dessus des panneaux à curseur libre (cliquable quand le curseur
# est libre) et sous le menu pause, l'écran de mort et les Options. Aucune logique : hud.gd écoute menu_pressed.
extends Control

const UiKit := preload("res://ui/ui_kit.gd")

signal menu_pressed

const MARGIN := Vector2(10.0, 30.0)          # sous le compteur d'images/s (fps_counter.gd, en 10, 8)
const KEY_COLOR := Color(0.90, 0.73, 0.38, 0.9)
const TEXT_COLOR := Color(0.95, 0.91, 0.82, 0.8)
const FONT_SIZE := 13

## Aide des touches, dans l'ordre d'affichage : [action, libellé].
const HELP: Array = [
	[&"interact", "Interagir"],
	[&"book_toggle", "Sortir le livre"],
	[&"book_browse", "Livre complet"],
	[&"quest_log_toggle", "Journal des quêtes"],
	[&"map_toggle", "Carte"],
]

## () -> bool : vrai si un panneau plein écran couvre le coin (le bouton se masque). Posé par hud.gd.
var hidden_when: Callable = Callable()

var _button: Button
var _help: GridContainer


func _ready() -> void:
	name = "HudMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	Settings.bindings_changed.connect(_refresh)
	Events.ui_blocking_changed.connect(_on_ui_blocking_changed)
	_on_ui_blocking_changed(Events.is_ui_blocking())
	_refresh()


func _exit_tree() -> void:
	UiKit.unlink(Settings.bindings_changed, _refresh)
	UiKit.unlink(Events.ui_blocking_changed, _on_ui_blocking_changed)


func get_button() -> Button:
	return _button


## Vrai si l'aide des touches est affichée (aucun panneau à curseur libre ouvert).
func is_help_shown() -> bool:
	return _help.visible


## Lignes de l'aide, « touche libellé » (sert aux tests).
func get_help_lines() -> Array[String]:
	var out: Array[String] = []
	var cells := _help.get_children()
	for i in range(0, cells.size() - 1, 2):
		out.append("%s %s" % [(cells[i] as Label).text, (cells[i + 1] as Label).text])
	return out


func _process(_delta: float) -> void:
	var shown := not (hidden_when.is_valid() and bool(hidden_when.call()))
	if _button.visible != shown:
		_button.visible = shown


func _on_ui_blocking_changed(blocking: bool) -> void:
	_help.visible = not blocking


func _refresh() -> void:
	_button.text = "Menu (%s)" % Settings.get_binding_text(&"ui_cancel")
	var cells := _help.get_children()
	for i in range(HELP.size()):
		(cells[i * 2] as Label).text = Settings.get_binding_text(HELP[i][0])


func _build() -> void:
	var box := VBoxContainer.new()
	box.name = "Box"
	box.position = MARGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_button = Button.new()
	_button.name = "OpenMenuButton"
	_button.focus_mode = Control.FOCUS_NONE        # jamais de focus : Espace (saut) ou Entrée ne le déclenchent pas
	_button.add_theme_font_size_override("font_size", 14)
	_button.tooltip_text = "Menu : livre, journal des quêtes, carte, options, quitter"
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_button.pressed.connect(func() -> void: menu_pressed.emit())
	box.add_child(_button)
	_help = GridContainer.new()
	_help.name = "Help"
	_help.columns = 2
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_theme_constant_override("h_separation", 8)
	_help.add_theme_constant_override("v_separation", 0)
	box.add_child(_help)
	for entry: Array in HELP:
		var key := _label(KEY_COLOR)
		key.name = "Key_" + String(entry[0])
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_help.add_child(key)
		var text := _label(TEXT_COLOR)
		text.text = entry[1]
		_help.add_child(text)


func _label(color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", FONT_SIZE)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	return l
