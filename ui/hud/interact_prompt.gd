# Rôle : invite « E — <texte> » affichée quand le joueur local a une cible d'interaction — ARCHI §12.
# Texte recalculé quand la cible ou la touche change, et toutes les REFRESH_S secondes seulement : l'indice de l'objet
# proche et le texte de la cible dépendent de l'état du joueur (outil équipé, conditions) sans qu'aucun signal ne le dise.
# Exécution : client.
extends Control

const UiKit := preload("res://ui/ui_kit.gd")
const REFRESH_S := 0.2

var _target: Interactable
var _player: Player
var _label: Label
var _warned_key: bool = false
var _key: String = ""                 # texte de la touche d'interaction, en cache jusqu'à bindings_changed
var _since_refresh: float = 0.0


## Placée juste à droite du réticule, là où le regard est déjà : en bas d'écran, elle recouvrait la barre de vie et
## le nom de la carte de la barre rapide (G2). À droite du réticule, elle ne gêne ni le joueur (à gauche) ni le livre
## (sous le réticule, à gauche).
const OFFSET_FROM_CROSSHAIR := Vector2(26, 10)   # px à 720 p
const FONT_SIZE := 20                            # px à 720 p


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.theme_type_variation = &"HudLabel"     # contour sombre : lisible sur un sol clair
	_label.anchor_left = 0.5
	_label.anchor_right = 0.5
	_label.anchor_top = 0.5
	_label.anchor_bottom = 0.5
	_label.grow_horizontal = Control.GROW_DIRECTION_END
	_label.grow_vertical = Control.GROW_DIRECTION_END
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_label.visible = false
	Events.interact_target_changed.connect(_on_target_changed)
	Settings.bindings_changed.connect(_on_bindings_changed)
	get_viewport().size_changed.connect(_apply_scale)
	_apply_scale()


## 1280 × 720 est la taille de référence (comme la barre rapide) ; au-delà, l'invite grandit avec la hauteur.
func _apply_scale() -> void:
	var s := UiKit.hud_scale(get_viewport_rect().size.y)
	_label.add_theme_font_size_override("font_size", roundi(FONT_SIZE * s))
	_label.offset_left = OFFSET_FROM_CROSSHAIR.x * s
	_label.offset_top = OFFSET_FROM_CROSSHAIR.y * s
	_label.offset_right = _label.offset_left
	_label.offset_bottom = _label.offset_top


func _process(delta: float) -> void:
	_since_refresh += delta
	if _since_refresh >= REFRESH_S:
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


func _on_bindings_changed() -> void:
	_key = ""
	_refresh()


func _refresh() -> void:
	_since_refresh = 0.0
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
	if _key.is_empty():
		_key = Settings.get_binding_text(&"interact")
		if _key.is_empty():
			if not _warned_key:
				_warned_key = true
				push_warning("InteractPrompt : Settings ne donne pas de texte pour l'action 'interact', « E » par défaut")
			return "E"   # pas mis en cache : Settings peut répondre plus tard
	return _key
