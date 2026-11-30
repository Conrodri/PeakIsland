# Rôle : interface de dialogue — parcourt localement le DialogueDef d'un PNJ, affiche texte et choix filtrés,
# envoie chaque choix au serveur (Interactor.request_dialogue_choice) et n'avance qu'à sa réponse
# (Interactor.dialogue_synced : nœud courant du serveur) — ARCHI §13. Les jetons {key:<action>} des textes sont
# remplacés par les touches réelles du joueur (Settings.format_keys, ARCHI §4.8).
# Exécution : client. Se ferme sur Events.ui_close_requested (Échap est arbitré par le HUD, ARCHI §8.1).
extends Control

const CLOSE_TEXT := "Fermer"
const REFUSED_TEXT := "Choix indisponible."
const MAX_DISTANCE_MARGIN := 1.0    # ferme le dialogue si le joueur s'éloigne au-delà de max_distance + 1 m

var _npc: NPC
var _dialogue: DialogueDef
var _node: DialogueNode
var _player: Player
var _open: bool = false
var _pending: bool = false          # un choix est parti au serveur, réponse attendue (boutons désactivés)

var _panel: PanelContainer
var _name_label: Label
var _text_label: Label
var _status_label: Label
var _choices_box: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	Events.dialogue_open_requested.connect(_on_open_requested)
	Events.ui_close_requested.connect(close)


func is_open() -> bool:
	return _open


## Ouvre le dialogue. player : joueur local (par défaut Game.get_local_player()).
func open(npc: NPC, dialogue: DialogueDef, player: Player = null) -> void:
	if npc == null or dialogue == null:
		push_error("DialogueUI.open : PNJ ou dialogue nul")
		return
	if _open:
		close()
	_player = player if player != null else Game.get_local_player()
	if _player == null:
		push_warning("DialogueUI.open : aucun joueur local, conditions de choix non filtrées")
	elif _player.interactor != null and not _player.interactor.dialogue_synced.is_connected(_on_dialogue_synced):
		_player.interactor.dialogue_synced.connect(_on_dialogue_synced)
	_npc = npc
	_dialogue = dialogue
	var def := npc.get_def()
	_name_label.text = def.display_name if def != null else ""
	_open = true
	_pending = false
	visible = true
	Events.set_ui_blocking(&"dialogue", true)
	_show_node(dialogue.start)


## Fermeture par le joueur (Échap, « Fermer », éloignement, autre dialogue) : ferme aussi la session serveur
## (Interactor.request_end_dialogue).
func close() -> void:
	_close(true)


## end_session faux quand le serveur a lui-même terminé le dialogue (réponse node_id = &"") : sa session est déjà
## close, ou gardée pour le magasin qu'un choix vient d'ouvrir (OpenTradeAction) — la redemander la couperait.
func _close(end_session: bool) -> void:
	if not _open:
		return
	if end_session and is_instance_valid(_player) and _player.interactor != null:
		_player.interactor.request_end_dialogue()
	_open = false
	_pending = false
	visible = false
	_node = null
	_npc = null
	_dialogue = null
	_clear_choices()
	if is_instance_valid(_player) and _player.interactor != null \
			and _player.interactor.dialogue_synced.is_connected(_on_dialogue_synced):
		_player.interactor.dialogue_synced.disconnect(_on_dialogue_synced)
	Events.dialogue_closed.emit()
	Events.set_ui_blocking(&"dialogue", false)


## Choix à afficher : indices (dans node.choices) des choix dont les conditions passent côté client. Une
## condition sur une quête CACHÉE n'est évaluable que par le serveur : le choix s'affiche et le serveur tranche
## (ARCHI §13) ; une quête visible se lit dans le journal local (QuestStateCondition côté client).
func visible_choice_indices(node: DialogueNode, player: Player) -> Array[int]:
	var result: Array[int] = []
	for i in range(node.choices.size()):
		var c: DialogueChoice = node.choices[i]
		if c == null:
			push_error("DialogueUI : choix nul au nœud '%s'" % node.id)
			continue
		if player == null or _passes_locally(c.conditions, player):
			result.append(i)
	return result


## Choisit le choix d'indice i du nœud courant (index non filtré). L'interface n'avance pas : elle attend la
## réponse du serveur (_on_dialogue_synced).
func choose(i: int) -> void:
	if not _open or _pending or _node == null or i < 0 or i >= _node.choices.size():
		return
	if _player == null or _player.interactor == null:
		push_error("DialogueUI.choose : pas d'Interactor, choix %d non envoyé au serveur" % i)
		return
	_pending = true
	_set_choices_disabled(true)
	# En solo et en hôte la réponse arrive pendant cet appel (call_local) : _pending est levé avant l'envoi.
	_player.interactor.request_dialogue_choice(_npc.net_id, _node.id, i)


## Réponse du serveur : node_id = son nœud courant (&"" = fin). Refus : on reste (ou revient) sur ce nœud.
func _on_dialogue_synced(npc_net_id: StringName, node_id: StringName, accepted: bool) -> void:
	if not _open or not _pending or _npc == null or npc_net_id != _npc.net_id:
		return
	_pending = false
	if node_id == &"":
		if not accepted:
			Events.toast.emit(REFUSED_TEXT)
		_close(false)
		return
	_show_node(node_id)
	if not accepted and _open:
		_status_label.text = REFUSED_TEXT
		_status_label.visible = true


func _passes_locally(conditions: Array[Condition], player: Player) -> bool:
	for c: Condition in conditions:
		if c == null:
			push_error("DialogueUI : condition nulle")
			return false
		if c is QuestStateCondition:
			var quest_id := (c as QuestStateCondition).quest_id
			var q := Db.quest(quest_id)
			if q == null:
				push_error("DialogueUI : QuestStateCondition sur une quête inconnue '%s', choix masqué" % quest_id)
				return false
			if q.hidden:
				continue    # quête cachée : état inconnu du client, le serveur tranche
		if not c.check(player):
			return false
	return true


func _on_open_requested(npc: NPC, dialogue: DialogueDef) -> void:
	open(npc, dialogue)


func _show_node(node_id: StringName) -> void:
	var node := _dialogue.get_node_by_id(node_id)
	if node == null:
		push_error("DialogueUI : nœud '%s' absent du dialogue '%s', fermeture" % [node_id, _dialogue.id])
		close()
		return
	_node = node
	_text_label.text = Settings.format_keys(node.text)
	_status_label.text = ""
	_status_label.visible = false
	_clear_choices()
	var indices := visible_choice_indices(node, _player)
	if indices.is_empty():
		_add_button(1, CLOSE_TEXT, close)
	else:
		for n in range(indices.size()):
			var i := indices[n]
			_add_button(n + 1, Settings.format_keys(node.choices[i].text), choose.bind(i))
	_choices_box.get_child(0).grab_focus()


func _add_button(number: int, text: String, on_pressed: Callable) -> void:
	var b := Button.new()
	b.text = "%d. %s" % [number, text]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(on_pressed)
	_choices_box.add_child(b)


func _set_choices_disabled(disabled: bool) -> void:
	for c: Node in _choices_box.get_children():
		(c as Button).disabled = disabled


func _clear_choices() -> void:
	for c in _choices_box.get_children():
		_choices_box.remove_child(c)
		c.queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _open:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var n: int = k.keycode - KEY_1
	if n >= 0 and n < _choices_box.get_child_count():
		(_choices_box.get_child(n) as Button).pressed.emit()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not _open or _player == null or not is_instance_valid(_npc):
		return
	if _player.global_position.distance_to(_npc.global_position) > _npc.max_distance + MAX_DISTANCE_MARGIN:
		close()


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.custom_minimum_size = Vector2(720, 0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -32.0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_name_label)
	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(680, 0)
	vbox.add_child(_text_label)
	_status_label = Label.new()
	_status_label.modulate = Color(1.0, 0.6, 0.5)
	_status_label.visible = false
	vbox.add_child(_status_label)
	vbox.add_child(HSeparator.new())
	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_choices_box)
