# Rôle : interface de dialogue — parcourt localement le DialogueDef d'un PNJ, affiche texte et choix filtrés,
# envoie chaque choix au serveur (Interactor.request_dialogue_choice) — ARCHI §13.
# Exécution : client. Se ferme sur Events.ui_close_requested (Échap est arbitré par le HUD, ARCHI §8.1).
extends Control

const CLOSE_TEXT := "Fermer"
const MAX_DISTANCE_MARGIN := 1.0    # ferme le dialogue si le joueur s'éloigne au-delà de max_distance + 1 m

var _npc: NPC
var _dialogue: DialogueDef
var _node: DialogueNode
var _player: Player
var _open: bool = false

var _panel: PanelContainer
var _name_label: Label
var _text_label: Label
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
	_npc = npc
	_dialogue = dialogue
	var def := npc.get_def()
	_name_label.text = def.display_name if def != null else ""
	_open = true
	visible = true
	Events.set_ui_blocking(&"dialogue", true)
	_show_node(dialogue.start)


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_node = null
	_npc = null
	_dialogue = null
	_clear_choices()
	Events.dialogue_closed.emit()
	Events.set_ui_blocking(&"dialogue", false)


## Choix à afficher : indices (dans node.choices) des choix dont les conditions locales passent. Les conditions
## de quête ne sont évaluables que par le serveur : le choix s'affiche et le serveur tranche (ARCHI §13).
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


## Choisit le choix d'indice i du nœud courant (index non filtré).
func choose(i: int) -> void:
	if not _open or _node == null or i < 0 or i >= _node.choices.size():
		return
	var choice: DialogueChoice = _node.choices[i]
	if _player != null and _player.interactor != null:
		_player.interactor.request_dialogue_choice(_npc.net_id, _node.id, i)
	else:
		push_error("DialogueUI.choose : pas d'Interactor, choix %d non envoyé au serveur" % i)
	if choice.next == &"":
		close()
	else:
		_show_node(choice.next)


func _passes_locally(conditions: Array[Condition], player: Player) -> bool:
	for c: Condition in conditions:
		if c == null:
			push_error("DialogueUI : condition nulle")
			return false
		if c is QuestStateCondition:
			continue
		if not c.check(player):
			return false
	return true


func _on_open_requested(npc: NPC, dialogue: DialogueDef) -> void:
	open(npc, dialogue)


func _show_node(node_id: StringName) -> void:
	var node := _dialogue.get_node_by_id(node_id)
	if node == null:
		close()
		return
	_node = node
	_text_label.text = node.text
	_clear_choices()
	var indices := visible_choice_indices(node, _player)
	if indices.is_empty():
		_add_button(1, CLOSE_TEXT, close)
	else:
		for n in range(indices.size()):
			var i := indices[n]
			_add_button(n + 1, node.choices[i].text, choose.bind(i))
	_choices_box.get_child(0).grab_focus()


func _add_button(number: int, text: String, on_pressed: Callable) -> void:
	var b := Button.new()
	b.text = "%d. %s" % [number, text]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(on_pressed)
	_choices_box.add_child(b)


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
	vbox.add_child(HSeparator.new())
	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_choices_box)
