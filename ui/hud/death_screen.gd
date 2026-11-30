# Rôle : écran de mort (Events.death_screen_requested) : deux choix, « Taverne de <ville> » (grisé avec explication
# si indisponible) et « Cimetière de <ville> », avec leurs PV au retour, et un compte à rebours. Le choix appelle
# Player.request_respawn ; sans réponse, le serveur choisit le cimetière à l'échéance — ARCHI §8.2.
# L'écran ne se ferme QUE sur Events.death_screen_closed (réapparition reçue du serveur) : après un choix ou à
# l'échéance il attend ; un refus (Events.respawn_refused) est affiché et rend les choix.
# Exécution : client (joueur local). Ne se ferme pas sur Échap.
extends Control

const Style := preload("res://ui/book/card_style.gd")

var _respawn: Callable = Callable()
var _open: bool = false
var _pending: bool = false      # choix envoyé, réponse du serveur attendue
var _tavern_available: bool = false
var _remaining: int = 0

var _overlay: ColorRect
var _tavern_button: Button
var _tavern_note: Label
var _cemetery_button: Button
var _cemetery_note: Label
var _countdown: Label
var _refusal: Label
var _timer: Timer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	Events.death_screen_requested.connect(_on_requested)
	Events.death_screen_closed.connect(_on_closed)
	Events.respawn_refused.connect(_on_refused)


## Fonction appelée avec &"tavern" ou &"cemetery" (Player.request_respawn du joueur local).
func bind(respawn: Callable) -> void:
	_respawn = respawn


func is_open() -> bool:
	return _open


func _build() -> void:
	_overlay = ColorRect.new()
	_overlay.name = "Overlay"
	_overlay.color = Color(0.08, 0.0, 0.0, 0.62)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(box)
	var title := _label("Vous êtes à terre", &"TitleLabel")
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Style.DANGER.lightened(0.15))
	box.add_child(title)
	box.add_child(_label("Aucune carte n'est perdue. Où voulez-vous revenir ?", &"HudLabel"))
	var choices := HBoxContainer.new()
	choices.alignment = BoxContainer.ALIGNMENT_CENTER
	choices.add_theme_constant_override("separation", 28)
	box.add_child(choices)
	var tavern := _choice(choices)
	_tavern_button = tavern[0]
	_tavern_note = tavern[1]
	_tavern_button.pressed.connect(_choose.bind(&"tavern"))
	var cemetery := _choice(choices)
	_cemetery_button = cemetery[0]
	_cemetery_note = cemetery[1]
	_cemetery_button.pressed.connect(_choose.bind(&"cemetery"))
	_countdown = _label("", &"HudLabel")
	box.add_child(_countdown)
	_refusal = _label("", &"HudLabel")
	_refusal.add_theme_color_override("font_color", Style.DANGER)
	_refusal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_refusal)
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(_on_tick)
	add_child(_timer)


func _choice(parent: Control) -> Array:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 300
	col.add_theme_constant_override("separation", 6)
	parent.add_child(col)
	var b := Button.new()
	b.custom_minimum_size = Vector2(300, 56)
	b.add_theme_font_size_override("font_size", 20)
	col.add_child(b)
	var note := _label("", &"MutedLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 300
	col.add_child(note)
	return [b, note]


func _label(text: String, variation: StringName) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _on_requested(options: Dictionary) -> void:
	for key: String in ["tavern", "cemetery", "timeout_s"]:
		if not options.has(key):
			push_warning("DeathScreen : option « %s » absente de death_screen_requested (%s)" % [key, options])
	var tavern := str(options.get("tavern", ""))
	var cemetery := str(options.get("cemetery", ""))
	_remaining = maxi(0, ceili(float(options.get("timeout_s", 0.0))))
	_tavern_available = tavern != ""
	_pending = false
	_refusal.text = ""
	_tavern_button.disabled = not _tavern_available
	_cemetery_button.disabled = false
	if tavern == "":
		_tavern_button.text = "Taverne"
		_tavern_note.text = "Indisponible : reposez-vous d'abord dans une taverne (contre des Jenny) pour pouvoir y revenir."
	else:
		_tavern_button.text = "Taverne de %s" % tavern
		_tavern_note.text = "Vous revenez avec %d %% de vos PV." % _hp_percent(true)
	_cemetery_button.text = "Cimetière de %s" % cemetery if cemetery != "" else "Cimetière"
	_cemetery_note.text = "Gratuit : vous revenez avec %d %% de vos PV." % _hp_percent(false)
	_open = true
	_overlay.visible = true
	_update_countdown()
	if is_inside_tree():
		_timer.start()
		(_cemetery_button if _tavern_button.disabled else _tavern_button).grab_focus()
	Events.set_ui_blocking(&"death_screen", true)


## Part des PV rendue au retour (WorldDef, §8.2), en pourcentage.
func _hp_percent(tavern: bool) -> int:
	var def := Db.world()
	if def == null:
		push_error("DeathScreen : aucune définition de monde, PV de retour inconnus")
		return 0
	return roundi(100.0 * (def.tavern_hp_ratio if tavern else def.cemetery_hp_ratio))


## Envoie le choix puis attend la réponse du serveur, choix grisés (pas de double demande).
func _choose(choice: StringName) -> void:
	if not _open or _pending:
		return
	if not _respawn.is_valid():
		push_error("DeathScreen : aucun joueur lié, choix « %s » non transmis" % choice)
		return
	_pending = true
	_refusal.text = ""
	_tavern_button.disabled = true
	_cemetery_button.disabled = true
	_respawn.call(choice)


func _on_tick() -> void:
	_remaining -= 1
	_update_countdown()
	if _remaining <= 0:
		_timer.stop()                                # le serveur applique le cimetière à l'échéance (§8.2)


func _update_countdown() -> void:
	_countdown.text = "Retour au cimetière dans %d s" % _remaining if _remaining > 0 else "Retour au cimetière…"


## Refus ou réapparition différée (Player._cl_respawn_refused) : message affiché, choix rendus.
func _on_refused(text: String) -> void:
	if not _open:
		return
	_pending = false
	_refusal.text = text
	_tavern_button.disabled = not _tavern_available
	_cemetery_button.disabled = false


## Réapparition reçue (Player._cl_respawn) : seule fermeture de l'écran.
func _on_closed() -> void:
	if not _open:
		return
	_open = false
	_pending = false
	_overlay.visible = false
	_timer.stop()
	Events.set_ui_blocking(&"death_screen", false)
