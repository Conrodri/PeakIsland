# Rôle : menu pause en jeu, point d'entrée de tous les panneaux — Reprendre, Livre, Journal des quêtes, Carte (chaque
# bouton affiche la touche actuelle de son action), Options, Quitter vers le menu principal, Quitter le jeu ; l'hôte
# qui quitte avec d'autres joueurs connectés confirme d'abord, dans le panneau même — ARCHI §8.1, §9.2.
# Exécution : client (ajouté par code par hud.gd, qui l'ouvre à l'étape 4 de l'arbitre d'Échap). Se ferme sur
# Events.ui_close_requested et à la mort ; bloque le curseur par Events.set_ui_blocking(&"pause", …). L'arbre n'est
# jamais mis en pause : la partie est en réseau, le monde continue. « Options » masque la pause sans rendre la source
# &"pause" (pas d'à-coup du curseur) puis la réaffiche à la fermeture des Options. Livre, Journal et Carte émettent
# panel_requested(action) : hud.gd ouvre le panneau par le même chemin que la touche, puis ferme la pause.
extends Control

const UiKit := preload("res://ui/ui_kit.gd")

signal closed
## Bouton Livre, Journal des quêtes ou Carte : action d'InputMap du panneau demandé (book_browse, quest_log_toggle,
## map_toggle). hud.gd ouvre le panneau puis ferme la pause.
signal panel_requested(action: StringName)

## Boutons du menu qui portent une touche : [nom du nœud, libellé, action d'InputMap].
const KEYED_BUTTONS: Array = [
	["ResumeButton", "Reprendre", &"ui_cancel"],
	["BookButton", "Livre", &"book_browse"],
	["JournalButton", "Journal des quêtes", &"quest_log_toggle"],
	["MapButton", "Carte", &"map_toggle"],
]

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
	Settings.bindings_changed.connect(_refresh_keys)
	_refresh_keys()


func _exit_tree() -> void:
	UiKit.unlink(Settings.bindings_changed, _refresh_keys)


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


func _request_panel(action: StringName) -> void:
	panel_requested.emit(action)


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


## Libellé de chaque bouton à touche : « Carte  [M] » (touche actuelle, réassignations comprises).
func _refresh_keys() -> void:
	for entry: Array in KEYED_BUTTONS:
		var b := _main_box.get_node(String(entry[0])) as Button
		var key := Settings.get_binding_text(entry[2])
		b.text = "%s  [%s]" % [entry[1], key] if key != "" and key != "—" else String(entry[1])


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
	_dim = UiKit.dim_overlay(Color(0.0, 0.0, 0.0, 0.5))
	add_child(_dim)
	var center := UiKit.full_center()
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size.x = 380.0
	center.add_child(panel)
	var margin := UiKit.margin_all(14)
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
	_main_box.add_theme_constant_override("separation", 6)   # tient en 1280 × 720 à 150 % d'échelle d'interface
	box.add_child(_main_box)
	_resume_button = _button(_main_box, "ResumeButton", "Reprendre", close)
	_main_box.add_child(HSeparator.new())
	var book := _button(_main_box, "BookButton", "Livre", _request_panel.bind(&"book_browse"))
	book.tooltip_text = "Livre complet : toutes tes cartes, favoris de la barre rapide"
	var journal := _button(_main_box, "JournalButton", "Journal des quêtes", _request_panel.bind(&"quest_log_toggle"))
	journal.tooltip_text = "Quêtes en cours, objectifs et quêtes terminées"
	var map := _button(_main_box, "MapButton", "Carte", _request_panel.bind(&"map_toggle"))
	map.tooltip_text = "Carte de l'île"
	_main_box.add_child(HSeparator.new())
	var options := _button(_main_box, "OptionsButton", "Options", _on_options)
	options.tooltip_text = "Graphismes, son, contrôles et touches"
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
