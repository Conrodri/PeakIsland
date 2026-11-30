# Rôle : cadre de cible en haut de l'écran (nom, barre de vie, marque « vous vise ») — ARCHI §11.1.
# Exécution : client. Masqué sans cible ; suit Events.target_changed et Health.hp_changed.
extends Control

const WIDTH := 320.0

var _target: Monster
var _panel: PanelContainer
var _name_label: Label
var _bar: ProgressBar
var _aggro_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	Events.target_changed.connect(_on_target_changed)


func _process(_delta: float) -> void:
	if _target == null:
		return
	if not is_instance_valid(_target):
		_set_target(null)
		return
	_aggro_label.visible = _is_aimed_at_me(_target)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	_panel.position = Vector2(-WIDTH * 0.5, 16.0)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_name_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 14.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_bar)
	_aggro_label = Label.new()
	_aggro_label.text = "vous vise"
	_aggro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aggro_label.add_theme_font_size_override("font_size", 11)
	_aggro_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	_aggro_label.visible = false
	box.add_child(_aggro_label)


func _on_target_changed(target: Node3D) -> void:
	if target != null and not target is Monster:
		push_warning("TargetFrame : la cible n'est pas un Monster (%s)" % target)
		_set_target(null)
		return
	_set_target(target as Monster)


func _set_target(monster: Monster) -> void:
	if _target != null and is_instance_valid(_target) and _target.health != null \
			and _target.health.hp_changed.is_connected(_on_hp_changed):
		_target.health.hp_changed.disconnect(_on_hp_changed)
	_target = monster
	if monster == null:
		visible = false
		return
	if monster.def != null:
		_name_label.text = monster.def.display_name
	else:
		push_warning("TargetFrame : monstre sans def (%s)" % monster.name)
		_name_label.text = String(monster.name)
	if monster.health != null:
		monster.health.hp_changed.connect(_on_hp_changed)
		_on_hp_changed(monster.health.hp, monster.health.max_hp)
	_aggro_label.visible = _is_aimed_at_me(monster)
	visible = true


## « vous vise » seulement pour un monstre qui peut attaquer d'après ses données (Monster.can_attack).
func _is_aimed_at_me(monster: Monster) -> bool:
	return monster.can_attack() and monster.target_peer == Net.local_id()


func _on_hp_changed(hp: float, max_hp: float) -> void:
	_bar.max_value = maxf(max_hp, 1.0)
	_bar.value = clampf(hp, 0.0, _bar.max_value)
