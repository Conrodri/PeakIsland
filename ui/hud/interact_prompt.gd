# Rôle : invite « E — <texte> » affichée quand le joueur local a une cible d'interaction — ARCHI §12.
# Exécution : client.
extends Control

var _target: Interactable
var _player: Player
var _label: Label
var _warned_key: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.offset_bottom = -160.0
	_label.add_theme_font_size_override("font_size", 22)
	add_child(_label)
	_label.visible = false
	Events.interact_target_changed.connect(_on_target_changed)


func _process(_delta: float) -> void:
	_refresh()


## Texte actuellement affiché (vide si l'invite est cachée).
func get_text() -> String:
	return _label.text if _label.visible else ""


## player : joueur local (par défaut Game.get_local_player()).
func show_for(target: Interactable, player: Player = null) -> void:
	_target = target
	_player = player
	_refresh()


func _on_target_changed(target: Interactable) -> void:
	show_for(target)


func _refresh() -> void:
	var player := _player if _player != null else Game.get_local_player()
	if player == null:
		_label.visible = false
		return
	if _target != null and is_instance_valid(_target):
		_label.text = "%s — %s" % [_key_text(), _target.get_prompt(player)]
		_label.visible = true
		return
	# Pas de cible utilisable : indice de l'objet le plus proche (sans touche, rien à presser).
	var hint: Interactable = player.interactor.get_hint_target() if player.interactor != null else null
	var hint_text := hint.get_prompt(player) if hint != null and is_instance_valid(hint) else ""
	_label.text = hint_text
	_label.visible = hint_text != ""


func _key_text() -> String:
	var t: String = Settings.get_binding_text(&"interact")
	if t.is_empty():
		if not _warned_key:
			_warned_key = true
			push_warning("InteractPrompt : Settings ne donne pas de texte pour l'action 'interact', « E » par défaut")
		return "E"
	return t
