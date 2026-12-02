# Rôle : menu pause en jeu — Reprendre, Options, Quitter vers le menu principal, Quitter le jeu ; l'hôte qui quitte
# avec d'autres joueurs connectés confirme d'abord, dans le panneau même — ARCHI §8.1, §9.2.
# Exécution : client (ajouté par code par hud.gd, qui l'ouvre à l'étape 4 de l'arbitre d'Échap). Se ferme sur
# Events.ui_close_requested et à la mort ; bloque le curseur par Events.set_ui_blocking(&"pause", …). L'arbre n'est
# jamais mis en pause : la partie est en réseau, le monde continue. « Options » masque la pause sans rendre la source
# &"pause" (pas d'à-coup du curseur) puis la réaffiche à la fermeture des Options.
extends Control

signal closed

## Accroches (les tests les remplacent pour ne pas quitter la session ni le processus).
var leave_session: Callable
var quit_game: Callable
var count_other_players: Callable              # () -> int : autres joueurs connectés à cet hôte

var _open: bool = false
var _suspended: bool = false                   # Options ouvertes par-dessus : masqué, mais bloque toujours
var _quit_after_leave: bool = false            # action en attente de confirmation : quitter le jeu (sinon : menu)
var _options: Control
var _dim: ColorRect
var _main_box: VBoxContainer
var _confirm_box: VBoxContainer
var _confirm_text: Label
var _confirm_button: Button
var _resume_button: Button


func _init() -> void:
	leave_session = func() -> void: Net.leave()          # sauvegarde côté serveur, retour au menu (main.gd)
	quit_game = func() -> void: get_tree().quit()
	count_other_players = _count_other_players


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_set_shown(false)
	Events.ui_close_requested.connect(_on_close_requested)
	Events.death_screen_requested.connect(func(_options_d: Dictionary) -> void: close())


## Menu Options ouvert par le bouton « Options » (celui du HUD) ; la pause revient à sa fermeture.
func bind_options(menu: Control) -> void:
	if _options != null and _options.is_connected(&"closed", _on_options_closed):
		_options.disconnect(&"closed", _on_options_closed)
	_options = menu
	if _options != null:
		_options.connect(&"closed", _on_options_closed)


func is_open() -> bool:
	return _open


## Vrai si les Options sont ouvertes par-dessus (pause masquée).
func is_suspended() -> bool:
	return _suspended


func open() -> void:
	if _open:
		return
	_open = true
	_suspended = false
	_show_main()
	_set_shown(true)
	Events.set_ui_blocking(&"pause", true)
	if is_inside_tree():
		_resume_button.grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	_suspended = false
	_set_shown(false)
	Events.set_ui_blocking(&"pause", false)
	closed.emit()


# --- Actions -------------------------------------------------------------------------------------

func _on_options() -> void:
	if _options == null:
		push_error("PauseMenu : aucun menu Options lié (bind_options)")
		return
	_suspended = true
	_set_shown(false)
	_options.call(&"open")


## Les Options se ferment : la pause réapparaît, en différé — Échap a fermé les Options par ui_close_requested, la
## même émission ne doit pas fermer aussi la pause (voir _on_close_requested).
func _on_options_closed() -> void:
	if _open and _suspended:
		_resume_after_options.call_deferred()


func _resume_after_options() -> void:
	if not (_open and _suspended):
		return
	_suspended = false
	_show_main()
	_set_shown(true)
	_resume_button.grab_focus()


func _on_close_requested() -> void:
	if _suspended:
		return                                       # Échap visait les Options ouvertes par-dessus
	close()


func _request_leave(then_quit: bool) -> void:
	var others := int(count_other_players.call())
	if others > 0:
		_ask_confirm(then_quit, others)
		return
	_leave(then_quit)


## Quitte la session (sauvegarde si serveur ; main.gd ramène au menu principal), puis le processus si demandé.
func _leave(then_quit: bool) -> void:
	_show_main()
	leave_session.call()
	if then_quit:
		quit_game.call()


func _confirm() -> void:
	_leave(_quit_after_leave)


func _count_other_players() -> int:
	if not Net.is_active() or not Net.is_server():
		return 0
	return multiplayer.get_peers().size()


# --- Affichage -----------------------------------------------------------------------------------

func _set_shown(shown: bool) -> void:
	visible = shown
	mouse_filter = Control.MOUSE_FILTER_STOP if shown else Control.MOUSE_FILTER_IGNORE


func _show_main() -> void:
	_main_box.visible = true
	_confirm_box.visible = false


func _ask_confirm(then_quit: bool, others: int) -> void:
	_quit_after_leave = then_quit
	if others == 1:
		_confirm_text.text = "Vous hébergez la partie : l'autre joueur connecté sera déconnecté. Sa progression est sauvegardée."
	else:
		_confirm_text.text = "Vous hébergez la partie : les %d autres joueurs connectés seront déconnectés. Leur progression est sauvegardée." % others
	_confirm_button.text = "Quitter le jeu quand même" if then_quit else "Quitter quand même"
	_main_box.visible = false
	_confirm_box.visible = true
	if is_inside_tree():
		_confirm_box.get_node("Buttons/CancelButton").call(&"grab_focus")


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.5)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size.x = 380.0
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Pause"
	title.theme_type_variation = &"TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var note := Label.new()
	note.text = "Le monde continue de tourner pendant ce menu."
	note.theme_type_variation = &"MutedLabel"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	_main_box = VBoxContainer.new()
	_main_box.name = "Main"
	_main_box.add_theme_constant_override("separation", 8)
	box.add_child(_main_box)
	_resume_button = _button(_main_box, "ResumeButton", "Reprendre", close)
	_button(_main_box, "OptionsButton", "Options", _on_options)
	_main_box.add_child(HSeparator.new())
	_button(_main_box, "MenuButton", "Quitter vers le menu principal", _request_leave.bind(false))
	_button(_main_box, "QuitButton", "Quitter le jeu", _request_leave.bind(true))
	_confirm_box = VBoxContainer.new()
	_confirm_box.name = "Confirm"
	_confirm_box.add_theme_constant_override("separation", 10)
	box.add_child(_confirm_box)
	_confirm_text = Label.new()
	_confirm_text.name = "Text"
	_confirm_text.theme_type_variation = &"WarnLabel"
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.custom_minimum_size.x = 352.0
	_confirm_box.add_child(_confirm_text)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_confirm_box.add_child(row)
	_confirm_button = _button(row, "ConfirmButton", "Quitter quand même", _confirm)
	_button(row, "CancelButton", "Annuler", _show_main)


func _button(parent: Control, node_name: String, text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.pressed.connect(handler)
	parent.add_child(b)
	return b
