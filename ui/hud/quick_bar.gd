# Rôle : barre rapide (= page Favoris) toujours visible en bas de l'écran, avec la barre de vie au-dessus :
# 9 emplacements et leur touche, quantité / temps restant / charges / ∞, recharge, badge « équipée »,
# grisée livre fermé, emplacement sélectionné mis en avant, nom et description de la carte sélectionnée,
# message bref quand un usage échoue — ARCHI §9.2, §9.4, §11 (Health).
# Exécution : client (joueur local). Reconstruite sur signaux ; seul le décompte des recharges et durées
# est rafraîchi par une minuterie, et seulement tant qu'il y en a un.
extends Control

const CardViewScript := preload("res://ui/book/card_view.gd")
const Style := preload("res://ui/book/card_style.gd")

const SLOT_SIZE := Vector2(60, 72)
const SLOT_GAP := 8
const BAR_OPEN := Color(1, 1, 1, 1)
const BAR_CLOSED := Color(0.62, 0.62, 0.62, 0.55)
const TICK_S := 0.1
const FEEDBACK_HOLD_S := 1.4
const FEEDBACK_FADE_S := 0.4
const REASON_TEXT := {
	&"closed": "Le livre est fermé",
	&"missing": "Vous n'avez plus cette carte",
	&"cooldown": "Carte en recharge",
	&"expired": "Carte expirée",
	&"range": "Hors de portée",
	&"bad_dir": "Visée invalide",
	&"dead": "Impossible : vous êtes à terre",
	&"not_usable": "Cette carte ne s'utilise pas",
	&"conditions": "Conditions non remplies (lieu, heure ou quête)",
	&"effect_failed": "Sans effet",
	&"no_target": "Cible introuvable",
	&"no_los": "Cible hors de vue",
}

var _book: Book
var _equipment: Equipment
var _health: Health

var _dock: VBoxContainer
var _bar: HBoxContainer
var _slots: Array[CardViewScript] = []
var _name_label: Label
var _desc_label: Label
var _feedback: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _tick: Timer
var _feedback_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	Settings.bindings_changed.connect(_refresh)
	get_viewport().size_changed.connect(_apply_scale)
	_apply_scale()
	_refresh()
	_refresh_health()


## Relie la barre au livre, à l'équipement et à la santé du joueur local (null = délier).
func bind(book: Book, equipment: Equipment, health: Health) -> void:
	if _book != null:
		_unlink(_book.changed, _refresh)
		_unlink(_book.favorites_changed, _refresh)
		_unlink(_book.selection_changed, _on_selection_changed)
		_unlink(_book.open_changed, _on_open_changed)
		_unlink(_book.use_result, _on_use_result)
	if _equipment != null:
		_unlink(_equipment.changed, _refresh)
	if _health != null:
		_unlink(_health.hp_changed, _on_hp_changed)
	_book = book
	_equipment = equipment
	_health = health
	if _book != null:
		_book.changed.connect(_refresh)
		_book.favorites_changed.connect(_refresh)
		_book.selection_changed.connect(_on_selection_changed)
		_book.open_changed.connect(_on_open_changed)
		_book.use_result.connect(_on_use_result)
	if _equipment != null:
		_equipment.changed.connect(_refresh)
	if _health != null:
		_health.hp_changed.connect(_on_hp_changed)
	if is_node_ready():
		_refresh()
		_refresh_health()


func is_greyed() -> bool:
	return _bar.modulate != BAR_OPEN


func filled_count() -> int:
	var n := 0
	for v in _slots:
		if v.kind == CardViewScript.Kind.CARD:
			n += 1
	return n


func get_slot_view(slot: int) -> CardViewScript:
	return _slots[slot]


# --- Construction --------------------------------------------------------------------------------

func _build() -> void:
	_dock = VBoxContainer.new()
	_dock.name = "Dock"
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.alignment = BoxContainer.ALIGNMENT_END
	_dock.add_theme_constant_override("separation", 4)
	_dock.anchor_left = 0.5
	_dock.anchor_right = 0.5
	_dock.anchor_top = 1.0
	_dock.anchor_bottom = 1.0
	_dock.offset_bottom = -14.0
	_dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_dock)

	_feedback = _label("", &"HudLabel", 17)
	_feedback.add_theme_color_override("font_color", Style.DANGER)
	_feedback.modulate.a = 0.0
	_dock.add_child(_feedback)

	var hp_row := HBoxContainer.new()
	hp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_child(hp_row)
	_hp_bar = ProgressBar.new()
	_hp_bar.theme_type_variation = &"HealthBar"
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(320, 16)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_row.add_child(_hp_bar)
	_hp_label = _label("", &"HudLabel", 14)
	_hp_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_bar.add_child(_hp_label)

	_name_label = _label("", &"HudLabel", 19)
	_name_label.add_theme_color_override("font_color", Style.GOLD)
	_dock.add_child(_name_label)
	_desc_label = _label("", &"HudLabel", 14)
	_desc_label.add_theme_color_override("font_color", Style.INK.darkened(0.1))
	_desc_label.custom_minimum_size.x = 560
	_desc_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_dock.add_child(_desc_label)

	_bar = HBoxContainer.new()
	_bar.name = "Slots"
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_constant_override("separation", SLOT_GAP)
	_dock.add_child(_bar)
	for i in range(Book.QUICK_SLOTS):
		var v: CardViewScript = CardViewScript.new()
		v.custom_minimum_size = SLOT_SIZE
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.show_rank = false   # la rareté se lit dans le livre complet (« Rang H · commune »), pas en combat
		_bar.add_child(v)
		_slots.append(v)

	_tick = Timer.new()
	_tick.wait_time = TICK_S
	_tick.timeout.connect(_refresh)
	add_child(_tick)

	_dock.resized.connect(_update_pivot)


func _label(text: String, variation: StringName, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", font_size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 1280 × 720 est la taille de référence ; au-delà, la barre grandit avec la hauteur de l'écran.
func _apply_scale() -> void:
	var h := get_viewport_rect().size.y
	var s := clampf(h / 720.0, 1.0, 2.0)
	_dock.scale = Vector2(s, s)
	_update_pivot()


func _update_pivot() -> void:
	_dock.pivot_offset = Vector2(_dock.size.x * 0.5, _dock.size.y)


# --- Rafraîchissement ----------------------------------------------------------------------------

func _refresh() -> void:
	var favs: Array[StringName] = []
	if _book != null:
		favs = _book.get_favorites()
	var open := _book != null and _book.is_open
	var now := Game.server_time()
	var ticking := false
	for i in range(Book.QUICK_SLOTS):
		var v := _slots[i]
		var id: StringName = favs[i] if i < favs.size() else &""
		var def: CardDef = Db.card(id) if id != &"" else null
		if def == null:
			v.show_empty()
		else:
			v.show_card(def)
			ticking = _fill_slot(v, def, now) or ticking
		v.key_text = _key_text(i)
		v.selected = _book != null and i == _book.selected_slot
		v.apply()
	_bar.modulate = BAR_OPEN if open else BAR_CLOSED
	_update_info(favs, open)
	if ticking and _tick.is_inside_tree():
		if _tick.is_stopped():
			_tick.start()
	elif not _tick.is_stopped():
		_tick.stop()


## Remplit les badges d'un favori ; vrai si un décompte (recharge, durée) est en cours.
func _fill_slot(v: CardViewScript, def: CardDef, now: float) -> bool:
	var qty := _book.count_of(def.id)
	var uid := _book.uid_for_card(def.id) if qty > 0 else -1
	var stack: CardStack = _book.get_stack(uid) if uid >= 0 else null
	v.dimmed = qty <= 0
	v.corner_text = Style.quick_corner_text(def, stack, qty, now)
	v.equipped = _is_equipped(def.id)
	v.warn_page = Style.use_empties_page(def, stack, qty)
	var cd := _book.cooldown_left(uid) if uid >= 0 else 0.0
	if cd > 0.0 and def.cooldown_s > 0.0:
		v.cooldown_ratio = clampf(cd / def.cooldown_s, 0.0, 1.0)
		v.cooldown_text = ("%.1f" % cd) if cd < 10.0 else str(ceili(cd))
	return cd > 0.0 or (stack != null and stack.expires_at > 0.0)


func _is_equipped(card_id: StringName) -> bool:
	if _equipment == null:
		return false
	for st in _book.get_stacks():
		if st.card_id == card_id and _equipment.is_equipped(st.uid):
			return true
	return false


func _key_text(slot: int) -> String:
	var text := Settings.get_binding_text(StringName("card_slot_%d" % (slot + 1)))
	# Sans touche connue (Settings vide ou action déliée), on affiche le numéro de l'emplacement.
	return text if text != "" else str(slot + 1)


func _update_info(favs: Array[StringName], open: bool) -> void:
	var slot := _book.selected_slot if _book != null else -1
	var id: StringName = favs[slot] if slot >= 0 and slot < favs.size() else &""
	var def: CardDef = Db.card(id) if id != &"" else null
	if def != null:
		_name_label.text = def.display_name
		_desc_label.text = def.description.get_slice("\n", 0)
	else:
		_name_label.text = ""
		_desc_label.text = "Glissez des cartes dans vos favoris depuis le livre complet (%s)" % _binding_or(&"book_browse", "B") if _book != null else ""
	if _book != null and not open:
		# Livre fermé : le nom grisé de la carte sélectionnée se lisait mal sur un sol clair et chargeait le bas
		# de l'écran sous la barre de vie (G2) ; seule l'aide d'ouverture reste.
		_name_label.text = ""
		_desc_label.text = "%s : ouvrir le livre pour lancer vos cartes" % _binding_or(&"book_toggle", "Clic droit")
	_name_label.visible = _name_label.text != ""


func _binding_or(action: StringName, fallback: String) -> String:
	var t := Settings.get_binding_text(action)
	return t if t != "" else fallback


func _on_selection_changed(_slot: int) -> void:
	_refresh()


func _on_open_changed(_open: bool) -> void:
	_refresh()


func _on_use_result(_uid: int, ok: bool, reason: StringName) -> void:
	if ok:
		_pulse(_book.selected_slot)
		return
	var text: String
	if REASON_TEXT.has(reason):
		text = REASON_TEXT[reason]
	else:
		push_warning("QuickBar : raison d'échec inconnue « %s »" % reason)
		text = "Impossible d'utiliser la carte"
	_show_feedback(text)


func _show_feedback(text: String) -> void:
	_feedback.text = text
	if _feedback_tween != null:
		_feedback_tween.kill()
	_feedback.modulate.a = 1.0
	if not is_inside_tree():
		return
	_feedback_tween = create_tween()
	_feedback_tween.tween_interval(FEEDBACK_HOLD_S)
	_feedback_tween.tween_property(_feedback, "modulate:a", 0.0, FEEDBACK_FADE_S)


func _pulse(slot: int) -> void:
	if slot < 0 or slot >= _slots.size() or not is_inside_tree():
		return
	var v := _slots[slot]
	var tw := create_tween()
	v.scale = Vector2(1.15, 1.15)
	tw.tween_property(v, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_hp_changed(_hp: float, _max_hp: float) -> void:
	_refresh_health()


func _refresh_health() -> void:
	if _health == null:
		_hp_bar.visible = false
		return
	_hp_bar.visible = true
	var max_hp := maxf(1.0, _health.max_hp)
	_hp_bar.max_value = max_hp
	_hp_bar.value = clampf(_health.hp, 0.0, max_hp)
	_hp_label.text = "%d / %d" % [ceili(_health.hp), roundi(max_hp)]
	var low := _health.hp / max_hp < 0.3
	_hp_label.add_theme_color_override("font_color", Style.DANGER.lightened(0.3) if low else Style.INK)


func _unlink(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)
