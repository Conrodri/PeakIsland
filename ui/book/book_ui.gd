# Rôle : livre complet (book_browse, curseur libre) : page Favoris en premier (glisser une carte dessus = favori,
# glisser un favori dehors = vider), grille des pages numérotées (page vide = numéro seul), bande Équipement (sept
# emplacements, dépôt d'une carte équipable = l'équiper), emplacements libres dans l'ordre de get_free_stacks, compteur
# « x / N » et emplacements libres restants ; panneau de détail de la carte survolée ou choisie (nom, rang, catégorie,
# description, ligne « Usage » tirée des données, avertissements) avec ses actions : Utiliser / Équiper / Déséquiper
# (même chemin que la barre rapide : Book.use_stack → request_use), Ajouter aux / Retirer des favoris, Jeter (avec
# confirmation) ; double-clic = action principale ; un glisser refusé (carte non utilisable) ou un usage refusé est
# expliqué (bulle près du curseur, ligne du panneau) ; la barre rapide du HUD reste découverte sous le livre et accepte
# les dépôts ; avertissement de page vidée ; écran de victoire — ARCHI §9.2, §9.3, §9.4, §10.
# Exécution : client (joueur local). Aucune règle de jeu : tout passe par les demandes de Book.
extends Control

const CardViewScript := preload("res://ui/book/card_view.gd")
const Style := preload("res://ui/book/card_style.gd")
const CardUsage := preload("res://ui/book/card_usage.gd")
const QuickBarScript := preload("res://ui/hud/quick_bar.gd")
const UiKit := preload("res://ui/ui_kit.gd")

const SHEET_SIZE := Vector2(1460, 660)
const FAV_SIZE := Vector2(54, 66)
const PAGE_SIZE := Vector2(72, 86)
const FREE_SIZE := Vector2(50, 57)
const EQUIP_SIZE := Vector2(50, 57)
const DETAIL_WIDTH := 300
const PAGE_COLUMNS := 6
const FREE_COLUMNS := 9
const DRAG_KEY := "peak_card"
const EQUIP_META := &"equip_slot"
const BAR_MARGIN := 8.0              # px au-dessus de la barre rapide découverte sous le livre
const TIP_HOLD_S := 2.2
const TIP_FADE_S := 0.4
const EQUIP_SLOTS: Array[CardDef.Slot] = [
	CardDef.Slot.WEAPON, CardDef.Slot.HEAD, CardDef.Slot.TORSO, CardDef.Slot.AMULET,
	CardDef.Slot.BOOTS, CardDef.Slot.BELT, CardDef.Slot.GLOVES,
]

var _book: Book
var _equipment: Equipment
var _quick_bar: QuickBarScript
var _browsing: bool = false
var _victory_open: bool = false
var _blocking: bool = false
var _dirty: bool = true
var _drag_from_fav: int = -1
var _hovered: CardViewScript
var _picked_uid: int = -1            # pile choisie d'un clic ; -1 = aucune (ou favori épuisé)
var _picked_id: StringName = &""     # carte choisie d'un clic ; &"" = aucune
var _confirm_uid: int = -1
var _awaiting_use: StringName = &""  # carte dont l'usage a été demandé depuis le livre (réponse use_result attendue)

var _browse: Control
var _sheet: PanelContainer
var _progress_label: Label
var _progress_bar: ProgressBar
var _free_label: Label
var _fav_views: Array[CardViewScript] = []
var _page_grid: GridContainer
var _page_views: Array[CardViewScript] = []
var _equip_views: Array[CardViewScript] = []
var _free_grid: GridContainer
var _free_views: Array[CardViewScript] = []
var _detail_name: Label
var _detail_meta: Label
var _detail_desc: Label
var _detail_usage_title: Label
var _detail_usage: Label
var _detail_warn: Label
var _feedback: Label
var _actions: VBoxContainer
var _action_hint: Label
var _primary_button: Button
var _fav_button: Button
var _discard_button: Button
var _tip: PanelContainer
var _tip_label: Label
var _tip_tween: Tween
var _confirm: Control
var _confirm_label: Label
var _confirm_warn: Label
var _confirm_spin: SpinBox
var _victory: Control
var _victory_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	Events.ui_close_requested.connect(_on_close_requested)
	Events.book_completed_local.connect(_on_book_completed)
	Settings.bindings_changed.connect(_mark_dirty)
	get_viewport().size_changed.connect(_apply_scale)
	_apply_scale()


## Relie le livre complet au livre et à l'équipement du joueur local (null = délier).
func bind(book: Book, equipment: Equipment) -> void:
	if _book != null:
		UiKit.unlink(_book.changed, _mark_dirty)
		UiKit.unlink(_book.favorites_changed, _mark_dirty)
		UiKit.unlink(_book.progress_changed, _on_progress_changed)
		UiKit.unlink(_book.open_changed, _on_open_changed)
		UiKit.unlink(_book.use_result, _on_use_result)
	if _equipment != null:
		UiKit.unlink(_equipment.changed, _mark_dirty)
	_book = book
	_equipment = equipment
	if _book != null:
		_book.changed.connect(_mark_dirty)
		_book.favorites_changed.connect(_mark_dirty)
		_book.progress_changed.connect(_on_progress_changed)
		_book.open_changed.connect(_on_open_changed)
		_book.use_result.connect(_on_use_result)
	if _equipment != null:
		_equipment.changed.connect(_mark_dirty)
	if _book == null and _browsing:
		close_browse()
	_mark_dirty()


## Barre rapide du HUD : pendant le livre complet, le livre la laisse découverte en bas de l'écran et ses
## emplacements acceptent les dépôts de cartes (= favoris) et se glissent dehors (= retirer), comme la page Favoris.
func attach_quick_bar(bar: QuickBarScript) -> void:
	_quick_bar = bar
	if bar != null:
		for i in range(Book.QUICK_SLOTS):
			var v := bar.get_slot_view(i)
			v.fav_slot = i
			v.set_drag_forwarding(_get_drag.bind(v), _can_drop.bind(v), _drop.bind(v))
			v.mouse_entered.connect(_on_view_hovered.bind(v, true))
			v.mouse_exited.connect(_on_view_hovered.bind(v, false))
			v.gui_input.connect(_on_view_input.bind(v))
	_update_quick_bar_input()
	_apply_scale()


func is_browsing() -> bool:
	return _browsing


## Vrai tant qu'un panneau à curseur libre de cette scène est ouvert (livre complet ou victoire).
func is_blocking() -> bool:
	return _blocking


func toggle_browse() -> void:
	if _browsing:
		close_browse()
	else:
		open_browse()


## Ouvre le livre complet ; ouvre aussi le livre s'il est fermé.
func open_browse() -> void:
	if _book == null:
		push_warning("BookUI : aucun livre lié, livre complet non ouvert")
		return
	if not _book.is_open:
		_book.request_set_open(true)
	_browsing = true
	_browse.visible = true
	_feedback.text = ""
	_apply_scale()
	_update_quick_bar_input()
	_rebuild()
	_update_blocking()


## Ferme le livre complet ; le livre reste ouvert (mode combat).
func close_browse() -> void:
	_browsing = false
	_browse.visible = false
	_hovered = null
	_picked_uid = -1
	_picked_id = &""
	_awaiting_use = &""
	_tip.visible = false
	_close_confirm()
	_update_quick_bar_input()
	_update_blocking()


func get_progress_text() -> String:
	return _progress_label.text


# --- Construction --------------------------------------------------------------------------------

func _build() -> void:
	_browse = _overlay("Browse", Color(0, 0, 0, 0.55))
	_sheet = PanelContainer.new()
	_sheet.theme_type_variation = &"BookSheet"
	_sheet.custom_minimum_size = SHEET_SIZE
	_center(_browse, _sheet, SHEET_SIZE)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_sheet.add_child(root)
	root.add_child(_build_header())
	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 14)
	root.add_child(spread)
	spread.add_child(_build_left_page())
	spread.add_child(_build_middle_page())
	spread.add_child(_build_detail())
	var footer := _label("Clic : choisir une carte · double-clic : l'utiliser ou l'équiper · glisser sur un favori ou sur la barre rapide en bas : l'y placer · glisser un favori dehors : le retirer · Échap ou B : fermer", &"MutedLabel")
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # jamais plus large que le livre
	_sheet.resized.connect(_center_pivot)
	root.add_child(footer)
	_build_confirm()
	_build_victory()
	_build_tip()


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	var title := _label("Livre", &"TitleLabel")
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var prog := VBoxContainer.new()
	prog.add_theme_constant_override("separation", 2)
	header.add_child(prog)
	_progress_label = _label("Pages remplies 0 / 0", &"HeaderLabel")
	_progress_label.add_theme_font_size_override("font_size", 20)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog.add_child(_progress_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(260, 8)
	prog.add_child(_progress_bar)
	_free_label = _label("", &"MutedLabel")
	_free_label.custom_minimum_size.x = 250
	_free_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_free_label)
	return header


func _build_left_page() -> Control:
	var page := _page_panel()
	var box := page.get_child(0) as VBoxContainer
	box.add_child(_label("Favoris — barre rapide", &"HeaderLabel"))
	var favs := HBoxContainer.new()
	favs.add_theme_constant_override("separation", 6)
	box.add_child(favs)
	for i in range(Book.QUICK_SLOTS):
		var v := _make_view(FAV_SIZE)
		v.fav_slot = i
		favs.add_child(v)
		_fav_views.append(v)
	var sep := HSeparator.new()
	box.add_child(sep)
	box.add_child(_label("Pages numérotées", &"HeaderLabel"))
	var scroll := _scroll()
	box.add_child(scroll)
	_page_grid = _grid(PAGE_COLUMNS, 8)
	scroll.add_child(_page_grid)
	return page


func _build_middle_page() -> Control:
	var page := _page_panel()
	var box := page.get_child(0) as VBoxContainer
	box.add_child(_label("Équipement", &"HeaderLabel"))
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	box.add_child(strip)
	for slot: CardDef.Slot in EQUIP_SLOTS:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 1)
		strip.add_child(cell)
		var v := _make_view(EQUIP_SIZE)
		v.set_meta(EQUIP_META, slot)
		cell.add_child(v)
		_equip_views.append(v)
		var name_label := _label(CardUsage.slot_name(slot), &"MutedLabel")
		name_label.add_theme_font_size_override("font_size", 12)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.custom_minimum_size.x = EQUIP_SIZE.x
		cell.add_child(name_label)
	var sep := HSeparator.new()
	box.add_child(sep)
	box.add_child(_label("Emplacements libres", &"HeaderLabel"))
	var scroll := _scroll()
	box.add_child(scroll)
	_free_grid = _grid(FREE_COLUMNS, 5)
	scroll.add_child(_free_grid)
	return page


## Colonne de détail : la carte survolée (lecture) ou choisie d'un clic (lecture + actions).
func _build_detail() -> Control:
	var page := _page_panel()
	page.size_flags_horizontal = Control.SIZE_FILL
	page.custom_minimum_size.x = DETAIL_WIDTH
	var dbox := page.get_child(0) as VBoxContainer
	dbox.add_theme_constant_override("separation", 5)
	_detail_name = _wrapped("", &"HeaderLabel")
	_detail_name.add_theme_font_size_override("font_size", 22)
	dbox.add_child(_detail_name)
	_detail_meta = _wrapped("", &"MutedLabel")
	dbox.add_child(_detail_meta)
	_detail_desc = _wrapped("", &"")
	_detail_desc.add_theme_font_size_override("font_size", 16)
	dbox.add_child(_detail_desc)
	_detail_usage_title = _label("Usage", &"HeaderLabel")
	_detail_usage_title.add_theme_color_override("font_color", Style.GOLD)
	dbox.add_child(_detail_usage_title)
	_detail_usage = _wrapped("", &"")
	_detail_usage.add_theme_font_size_override("font_size", 15)
	dbox.add_child(_detail_usage)
	_detail_warn = _wrapped("", &"WarnLabel")
	dbox.add_child(_detail_warn)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dbox.add_child(spacer)
	_feedback = _wrapped("", &"")
	_feedback.add_theme_font_size_override("font_size", 15)
	dbox.add_child(_feedback)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	dbox.add_child(_actions)
	_action_hint = _wrapped("", &"MutedLabel")
	_actions.add_child(_action_hint)
	_primary_button = _button("Utiliser", _on_primary_pressed)
	_fav_button = _button("Ajouter aux favoris", _on_fav_pressed)
	_discard_button = _button("Jeter…", _on_discard_pressed)
	_discard_button.add_theme_color_override("font_color", Style.DANGER.lightened(0.2))
	_discard_button.disabled = true
	return page


func _build_confirm() -> void:
	_confirm = _overlay("Confirm", Color(0, 0, 0, 0.45))
	var panel := PanelContainer.new()
	_center(_confirm, panel, Vector2(440, 200))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_label = _label("", &"HeaderLabel")
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_confirm_label)
	_confirm_spin = SpinBox.new()
	_confirm_spin.min_value = 1
	_confirm_spin.step = 1
	_confirm_spin.prefix = "Nombre :"
	box.add_child(_confirm_spin)
	_confirm_warn = _label("", &"WarnLabel")
	_confirm_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_confirm_warn)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "Annuler"
	cancel.pressed.connect(_close_confirm)
	buttons.add_child(cancel)
	var ok := Button.new()
	ok.text = "Jeter"
	ok.add_theme_color_override("font_color", Style.DANGER.lightened(0.2))
	ok.pressed.connect(_on_confirm_discard)
	buttons.add_child(ok)


func _build_victory() -> void:
	_victory = _overlay("Victory", Color(0, 0, 0, 0.6))
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"BookSheet"
	_center(_victory, panel, Vector2(520, 230))
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := _label("Livre complet", &"TitleLabel")
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_victory_label = _label("", &"")
	_victory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_victory_label)
	var cont := Button.new()
	cont.text = "Continuer"
	cont.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cont.pressed.connect(_close_victory)
	box.add_child(cont)


## Bulle brève près du curseur (glisser refusé) : au-dessus de tout, ne capte pas la souris.
func _build_tip() -> void:
	_tip = PanelContainer.new()
	_tip.name = "Tip"
	_tip.theme_type_variation = &"HudPanel"
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	add_child(_tip)
	_tip_label = _label("", &"HudLabel")
	_tip_label.add_theme_font_size_override("font_size", 16)
	_tip_label.add_theme_color_override("font_color", Style.WARN)
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(_tip_label)


func _overlay(node_name: String, dim: Color) -> Control:
	var o := UiKit.dim_overlay(dim, node_name)
	o.visible = false
	add_child(o)
	return o


func _center(parent: Control, child: Control, child_size: Vector2) -> void:
	child.custom_minimum_size = child_size
	child.anchor_left = 0.5
	child.anchor_right = 0.5
	child.anchor_top = 0.5
	child.anchor_bottom = 0.5
	child.offset_left = -child_size.x * 0.5
	child.offset_right = child_size.x * 0.5
	child.offset_top = -child_size.y * 0.5
	child.offset_bottom = child_size.y * 0.5
	child.grow_horizontal = Control.GROW_DIRECTION_BOTH
	child.grow_vertical = Control.GROW_DIRECTION_BOTH
	parent.add_child(child)


func _page_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = &"BookPage"
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	return p


func _scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	return s


func _grid(columns: int, gap: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	return g


func _label(text: String, variation: StringName) -> Label:
	var l := Label.new()
	l.text = text
	if variation != &"":
		l.theme_type_variation = variation
	return l


func _wrapped(text: String, variation: StringName) -> Label:
	var l := _label(text, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = DETAIL_WIDTH - 30
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	_actions.add_child(b)
	return b


func _make_view(view_size: Vector2) -> CardViewScript:
	var v: CardViewScript = CardViewScript.new()
	v.custom_minimum_size = view_size
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	v.set_drag_forwarding(_get_drag.bind(v), _can_drop.bind(v), _drop.bind(v))
	v.mouse_entered.connect(_on_view_hovered.bind(v, true))
	v.mouse_exited.connect(_on_view_hovered.bind(v, false))
	v.gui_input.connect(_on_view_input.bind(v))
	return v


## Taille de référence 1280 × 720 ; le livre grandit avec l'écran sans dépasser. Pendant le livre complet, la bande
## de la barre rapide (en bas) reste découverte : le livre se range au-dessus et le voile ne la couvre pas.
func _apply_scale() -> void:
	var vs := get_viewport_rect().size
	var reserve := _quick_bar_reserve(vs.y)
	var s := clampf(minf(vs.x / (SHEET_SIZE.x + 40.0), (vs.y - reserve) / (SHEET_SIZE.y + 40.0)), 0.4, 1.6)
	_sheet.scale = Vector2(s, s)
	_center_pivot()
	_browse.offset_bottom = -reserve       # le livre, centré dans le voile, remonte d'autant


func _center_pivot() -> void:
	_sheet.pivot_offset = _sheet.size * 0.5


## Hauteur (px) de la bande de la barre rapide à laisser découverte ; 0 sans barre rapide visible. Calculée comme la
## barre se place (bas d'écran − 14 px, emplacements de QuickBar.SLOT_SIZE à l'échelle du HUD) : pas de mise en page lue.
func _quick_bar_reserve(screen_h: float) -> float:
	if _quick_bar == null or not _quick_bar.is_visible_in_tree():
		return 0.0
	return 14.0 + (QuickBarScript.SLOT_SIZE.y + 4.0) * UiKit.hud_scale(screen_h) + BAR_MARGIN


func _update_quick_bar_input() -> void:
	if _quick_bar == null:
		return
	for i in range(Book.QUICK_SLOTS):
		_quick_bar.get_slot_view(i).mouse_filter = Control.MOUSE_FILTER_STOP if _browsing else Control.MOUSE_FILTER_IGNORE


# --- Reconstruction ------------------------------------------------------------------------------

func _mark_dirty() -> void:
	_dirty = true
	if _browsing:
		_queue_rebuild()


func _queue_rebuild() -> void:
	if _dirty:
		_rebuild.call_deferred()


func _rebuild() -> void:
	_dirty = false
	if _book == null:
		return
	var prog := _book.get_progress()
	_set_progress(prog.x, prog.y)
	var now := Game.server_time()
	_rebuild_favorites()
	_rebuild_pages(prog.y, now)
	_rebuild_equipment(now)
	_rebuild_free(now)
	var left := _book.free_slots_left()
	_free_label.text = "%d emplacement%s libre%s restant%s" % [left, _plural(left), _plural(left), _plural(left)]
	_refresh_pick()
	_apply_selection()
	_update_detail()


func _rebuild_favorites() -> void:
	var favs := _book.get_favorites()
	for i in range(_fav_views.size()):
		var v := _fav_views[i]
		var id: StringName = favs[i] if i < favs.size() else &""
		var def: CardDef = Db.card(id) if id != &"" else null
		if def == null:
			v.show_empty()
		else:
			v.show_card(def)
			var qty := _book.count_of(id)
			v.dimmed = qty <= 0
			v.corner_text = "×%d" % qty
			v.uid = _book.uid_for_card(id) if qty > 0 else -1
		v.fav_slot = i
		v.key_text = Style.slot_key_text(i)
		v.apply()


## Pages numérotées : page remplie = carte visible ; page vide = numéro seul, sans nom.
func _rebuild_pages(total: int, now: float) -> void:
	_ensure_views(_page_grid, _page_views, total, PAGE_SIZE)
	for n in range(total):
		var v := _page_views[n]
		var st := _book.get_page(n)
		var def: CardDef = st.def() if st != null else null
		if def == null:
			v.show_empty_page(n)
		else:
			_show_stack(v, def, st, now)
		v.apply()


## Bande Équipement : la carte de chaque emplacement (badge « équipée ») ou l'emplacement vide.
func _rebuild_equipment(now: float) -> void:
	for v in _equip_views:
		var slot: CardDef.Slot = v.get_meta(EQUIP_META)
		var uid := _equipment.get_uid(slot) if _equipment != null else -1
		var st: CardStack = _book.get_stack(uid) if uid >= 0 else null
		var def: CardDef = st.def() if st != null else null
		if def == null:
			v.show_empty()
		else:
			_show_stack(v, def, st, now)
			v.equipped = true
		v.apply()


func _rebuild_free(now: float) -> void:
	var stacks := _book.get_free_stacks()
	_ensure_views(_free_grid, _free_views, maxi(Book.FREE_CAPACITY, stacks.size()), FREE_SIZE)
	for i in range(_free_views.size()):
		var v := _free_views[i]
		var def: CardDef = stacks[i].def() if i < stacks.size() else null
		if def == null:
			v.show_empty()
		else:
			_show_stack(v, def, stacks[i], now)
		v.apply()


func _show_stack(v: CardViewScript, def: CardDef, st: CardStack, now: float) -> void:
	v.show_card(def)
	v.uid = st.uid
	v.corner_text = Style.stack_corner_text(def, st, now)
	v.corner_paused = Style.time_paused(def, st)
	v.equipped = _is_equipped(st.uid)
	v.warn_page = st.in_page and Style.use_empties_page(def, st, _book.count_of(def.id))


func _ensure_views(grid: GridContainer, views: Array[CardViewScript], count: int, view_size: Vector2) -> void:
	while views.size() < count:
		var v := _make_view(view_size)
		grid.add_child(v)
		views.append(v)
	while views.size() > count:
		var old: CardViewScript = views.pop_back()
		if old == _hovered:
			_hovered = null
		old.queue_free()


func _set_progress(owned: int, total: int) -> void:
	_progress_label.text = "Pages remplies %d / %d" % [owned, total]
	_progress_bar.max_value = maxi(1, total)
	_progress_bar.value = owned


func _plural(n: int) -> String:
	return "s" if n > 1 else ""


func _is_equipped(uid: int) -> bool:
	return _equipment != null and uid >= 0 and _equipment.is_equipped(uid)


# --- Choix, détail, actions ----------------------------------------------------------------------

func _on_view_hovered(v: CardViewScript, on: bool) -> void:
	if on:
		_hovered = v
	elif _hovered == v:
		_hovered = null
	_update_detail()


func _on_view_input(event: InputEvent, v: CardViewScript) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_pick(v)
	if mb.double_click and v.kind == CardViewScript.Kind.CARD and v.def != null:
		_primary_action()


## Choisit la carte d'une vue (clic) ; une vue vide annule le choix.
func _pick(v: CardViewScript) -> void:
	if v.kind == CardViewScript.Kind.CARD and v.def != null:
		_picked_id = v.def.id
		_picked_uid = v.uid if v.uid >= 0 else (_book.uid_for_card(v.def.id) if _book != null else -1)
	else:
		_picked_id = &""
		_picked_uid = -1
	_feedback.text = ""
	_tip.visible = false                 # un nouveau choix efface la bulle du refus précédent
	_apply_selection()
	_update_detail()


## Après une mise à jour du livre : la pile choisie a pu disparaître (consommée, jetée) ; on garde la carte si un
## autre exemplaire existe, sinon le choix tombe (sauf favori épuisé, qui reste lisible).
func _refresh_pick() -> void:
	if _picked_id == &"" or _book == null:
		return
	if _picked_uid >= 0 and _book.get_stack(_picked_uid) != null:
		return
	_picked_uid = _book.uid_for_card(_picked_id) if _book.count_of(_picked_id) > 0 else -1
	if _picked_uid < 0 and not _book.get_favorites().has(_picked_id):
		_picked_id = &""


func _apply_selection() -> void:
	for views: Array[CardViewScript] in [_fav_views, _page_views, _equip_views, _free_views]:
		for v in views:
			var sel := _is_picked_view(v)
			if v.selected != sel:
				v.selected = sel
				v.apply()


func _is_picked_view(v: CardViewScript) -> bool:
	if _picked_id == &"" or v.kind != CardViewScript.Kind.CARD or v.def == null or v.def.id != _picked_id:
		return false
	return _picked_uid < 0 or v.uid < 0 or v.uid == _picked_uid


func _update_detail() -> void:
	var def: CardDef = null
	var st: CardStack = null
	var is_picked := false
	if _hovered != null and is_instance_valid(_hovered) and _hovered.kind == CardViewScript.Kind.CARD and _hovered.def != null:
		def = _hovered.def
		var uid := _hovered.uid
		if uid < 0 and _book != null and _book.count_of(def.id) > 0:
			uid = _book.uid_for_card(def.id)
		st = _book.get_stack(uid) if (_book != null and uid >= 0) else null
		is_picked = _is_picked_view(_hovered)
	elif _picked_id != &"":
		def = Db.card(_picked_id)
		st = _book.get_stack(_picked_uid) if (_book != null and _picked_uid >= 0) else null
		is_picked = true
	if def == null:
		_detail_name.text = ""
		_detail_meta.text = ""
		_detail_desc.text = "Survolez une carte pour lire ce qu'elle fait ; cliquez-la pour l'utiliser, l'équiper, la mettre en favori ou la jeter."
		_detail_usage_title.visible = false
		_detail_usage.text = ""
		_detail_warn.text = ""
		_update_actions(null, null, false)
		return
	var qty := _book.count_of(def.id) if _book != null else 0
	_detail_name.text = def.display_name
	var meta: Array[String] = []
	if def.number >= 0:
		meta.append("Page %03d" % def.number)
	meta.append("Rang %s" % Style.rank_label(def.rank))
	meta.append(Style.category_label(def.category))
	if Style.mode_of(def) != Style.Mode.MATERIAL:
		meta.append(Style.mode_label(def))
	meta.append("%d exemplaire%s" % [qty, _plural(qty)])
	if st != null and _is_equipped(st.uid):
		meta.append("équipée (%s)" % CardUsage.slot_name(def.equip_slot))
	_detail_meta.text = " · ".join(meta)
	_detail_desc.text = def.description
	_detail_usage_title.visible = true
	_detail_usage.text = CardUsage.usage_text(def)
	if Style.use_empties_page(def, st, qty):
		_detail_warn.text = "Dernier exemplaire : l'utiliser, le fusionner ou le jeter videra la page %03d (progression −1)." % def.number
	else:
		_detail_warn.text = ""
	_update_actions(def, st, is_picked)


## Boutons de la carte choisie : action principale selon use_mode, favori, jeter. Une carte seulement survolée
## n'a pas de boutons (ils agiraient sur une autre carte que celle qu'on lit).
func _update_actions(def: CardDef, st: CardStack, is_picked: bool) -> void:
	var show := def != null and is_picked
	_primary_button.visible = show and def.use_mode != CardDef.UseMode.NONE
	_fav_button.visible = show and def.use_mode != CardDef.UseMode.NONE
	_discard_button.visible = show
	_discard_button.disabled = not show or _picked_uid < 0
	if def == null:
		_action_hint.text = ""
	elif not is_picked:
		_action_hint.text = "Cliquez la carte pour agir."
	elif def.use_mode == CardDef.UseMode.NONE:
		_action_hint.text = "Rien à lancer : elle sert depuis votre livre."
	else:
		_action_hint.text = ""
	_action_hint.visible = _action_hint.text != ""
	if not show:
		return
	match def.use_mode:
		CardDef.UseMode.INSTANT:
			_primary_button.text = "Utiliser"
		CardDef.UseMode.EQUIP:
			_primary_button.text = "Déséquiper" if (st != null and _is_equipped(st.uid)) else "Équiper (%s)" % CardUsage.slot_name(def.equip_slot)
	_primary_button.disabled = _book == null or _book.count_of(def.id) <= 0
	var fav := _book.get_favorites().find(def.id) if _book != null else -1
	_fav_button.text = "Retirer des favoris" if fav >= 0 else "Ajouter aux favoris"


func _on_primary_pressed() -> void:
	_primary_action()


## Action principale de la carte choisie : Utiliser (INSTANT) ou Équiper / Déséquiper (EQUIP), par Book.use_stack —
## même requête que la barre rapide ; le serveur décide, la réponse (use_result) s'affiche dans le panneau.
func _primary_action() -> void:
	if _book == null or _picked_id == &"":
		return
	var def := Db.card(_picked_id)
	if def == null:
		return
	if def.use_mode == CardDef.UseMode.NONE:
		_say(CardUsage.drag_refusal_text(def), true)
		return
	var uid := _picked_uid if _picked_uid >= 0 else _book.uid_for_card(def.id)
	if uid < 0:
		_say(_reason_text(&"missing"), false)
		return
	_awaiting_use = def.id
	_book.use_stack(uid)


func _on_fav_pressed() -> void:
	if _book == null or _picked_id == &"":
		return
	var favs := _book.get_favorites()
	var at := favs.find(_picked_id)
	if at >= 0:
		_book.request_set_favorite(at, &"")
		return
	var free := favs.find(&"")
	if free < 0:
		_say("Barre rapide pleine : glissez la carte sur un emplacement pour remplacer son favori.", false)
		return
	_book.request_set_favorite(free, _picked_id)


func _on_use_result(_uid: int, ok: bool, reason: StringName) -> void:
	if not _browsing or _awaiting_use == &"":
		return
	var def := Db.card(_awaiting_use)
	_awaiting_use = &""
	if def == null:
		return
	if not ok:
		_say("« %s » : %s." % [def.display_name, _reason_text(reason)], false)
		return
	if def.use_mode == CardDef.UseMode.EQUIP:
		var eq_uid := _equipment.get_uid(def.equip_slot) if _equipment != null else -1
		var st: CardStack = _book.get_stack(eq_uid) if (eq_uid >= 0 and _book != null) else null
		var on := st != null and st.card_id == def.id
		_say("« %s » %s." % [def.display_name, ("équipée (%s)" % CardUsage.slot_name(def.equip_slot)) if on else "retirée"], false, true)
	else:
		_say("« %s » utilisée." % def.display_name, false, true)


func _reason_text(reason: StringName) -> String:
	if QuickBarScript.REASON_TEXT.has(reason):
		return QuickBarScript.REASON_TEXT[reason]
	push_warning("BookUI : raison d'échec inconnue « %s »" % reason)
	return "impossible d'utiliser la carte"


## Message bref : ligne du panneau de détail ; bulle près du curseur si near_cursor (glisser refusé, double-clic).
func _say(text: String, near_cursor: bool, good: bool = false) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", Style.GOLD if good else Style.WARN)
	if not near_cursor:
		return
	_tip_label.text = text
	_tip.visible = true
	_tip.reset_size()
	var vs := get_viewport_rect().size
	var at := get_global_mouse_position() + Vector2(18, 14)
	at.x = clampf(at.x, 4.0, maxf(4.0, vs.x - _tip.size.x - 4.0))
	at.y = clampf(at.y, 4.0, maxf(4.0, vs.y - _tip.size.y - 4.0))
	_tip.global_position = at
	_tip.modulate.a = 1.0
	if _tip_tween != null:
		_tip_tween.kill()
	if not is_inside_tree():
		return
	_tip_tween = create_tween()
	_tip_tween.tween_interval(TIP_HOLD_S)
	_tip_tween.tween_property(_tip, "modulate:a", 0.0, TIP_FADE_S)
	_tip_tween.tween_callback(func() -> void: _tip.visible = false)


func _on_discard_pressed() -> void:
	var uid := _picked_uid
	var st: CardStack = _book.get_stack(uid) if (_book != null and uid >= 0) else null
	if st == null:
		push_warning("BookUI : pile %d introuvable, rien à jeter" % uid)
		return
	var def := st.def()
	if def == null:
		return
	_confirm_uid = uid
	_confirm_label.text = "Jeter « %s » ? Les cartes jetées sont perdues." % def.display_name
	_confirm_spin.max_value = maxi(1, st.count)
	_confirm_spin.value = 1
	_confirm_spin.visible = st.count > 1
	var qty := _book.count_of(def.id)
	_confirm_warn.text = ("Dernier exemplaire : la page %03d sera vidée." % def.number) if (def.number >= 0 and qty == 1) else ""
	_confirm.visible = true


func _on_confirm_discard() -> void:
	if _book != null and _confirm_uid >= 0:
		_book.request_discard(_confirm_uid, int(_confirm_spin.value))
	_close_confirm()


func _close_confirm() -> void:
	_confirm_uid = -1
	if _confirm != null:
		_confirm.visible = false


# --- Glisser-déposer : favoris (page Favoris et barre rapide du HUD), équipement ------------------

func _get_drag(_at: Vector2, v: CardViewScript) -> Variant:
	if v.kind != CardViewScript.Kind.CARD or v.def == null:
		return null
	if v.def.use_mode == CardDef.UseMode.NONE:
		# Un matériau ou un outil passif ne va ni dans les favoris ni dans un emplacement : on le dit au lieu de rien.
		_pick(v)
		_say(CardUsage.drag_refusal_text(v.def), true)
		return null
	var preview: CardViewScript = CardViewScript.new()
	preview.size = FAV_SIZE
	preview.show_card(v.def)
	preview.modulate = Color(1, 1, 1, 0.85)
	v.set_drag_preview(preview)
	_drag_from_fav = v.fav_slot
	return {DRAG_KEY: v.def.id, "from_fav": v.fav_slot, "uid": v.uid}


func _can_drop(_at: Vector2, data: Variant, v: CardViewScript) -> bool:
	if not (data is Dictionary and (data as Dictionary).has(DRAG_KEY)):
		return false
	return v.fav_slot >= 0 or v.has_meta(EQUIP_META)


func _drop(_at: Vector2, data: Variant, v: CardViewScript) -> void:
	var d := data as Dictionary
	_drag_from_fav = -1
	if _book == null:
		return
	var card_id := StringName(d[DRAG_KEY])
	if v.has_meta(EQUIP_META):
		_drop_on_equipment(card_id, int(d.get("uid", -1)), v.get_meta(EQUIP_META))
		return
	var from: int = int(d.get("from_fav", -1))
	if from == v.fav_slot:
		return
	_book.request_set_favorite(v.fav_slot, card_id)


## Dépôt sur un emplacement d'équipement : une carte équipable de cet emplacement s'équipe (même requête que le bouton
## Équiper) ; sinon la raison est dite.
func _drop_on_equipment(card_id: StringName, uid: int, slot: CardDef.Slot) -> void:
	var def := Db.card(card_id)
	if def == null:
		return
	if def.use_mode != CardDef.UseMode.EQUIP:
		_say("« %s » ne s'équipe pas." % def.display_name, true)
		return
	if def.equip_slot != slot:
		_say("« %s » va dans l'emplacement %s." % [def.display_name, CardUsage.slot_name(def.equip_slot)], true)
		return
	if uid < 0 or _book.get_stack(uid) == null:
		uid = _book.uid_for_card(card_id)
	if uid < 0:
		_say(_reason_text(&"missing"), true)
		return
	if _is_equipped(uid):
		return
	_picked_id = card_id
	_picked_uid = uid
	_awaiting_use = card_id
	_book.use_stack(uid)


func _notification(what: int) -> void:
	if what != NOTIFICATION_DRAG_END:
		return
	# Un favori lâché ailleurs que sur un emplacement Favoris est retiré de la barre rapide.
	var from := _drag_from_fav
	_drag_from_fav = -1
	if from >= 0 and _book != null and _browsing and not get_viewport().gui_is_drag_successful():
		_book.request_set_favorite(from, &"")


# --- Signaux -------------------------------------------------------------------------------------

func _on_progress_changed(owned: int, total: int) -> void:
	_set_progress(owned, total)
	_mark_dirty()


func _on_open_changed(open: bool) -> void:
	if not open and _browsing:
		close_browse()


func _on_close_requested() -> void:
	if _browsing:
		close_browse()
	_close_victory()


func _on_book_completed() -> void:
	var total := _book.get_progress().y if _book != null else 0
	_victory_label.text = "Vous avez rempli les %d pages du livre.\nLa partie continue : l'île a encore des secrets." % total
	_victory_open = true
	_victory.visible = true
	_update_blocking()


func _close_victory() -> void:
	if not _victory_open:
		return
	_victory_open = false
	_victory.visible = false
	_update_blocking()


func _update_blocking() -> void:
	var b := _browsing or _victory_open
	if b == _blocking:
		return
	_blocking = b
	Events.set_ui_blocking(&"book_ui", b)
