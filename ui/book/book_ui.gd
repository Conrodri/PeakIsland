# Rôle : livre complet (book_browse, curseur libre) : page Favoris en premier (glisser une carte dessus = favori,
# glisser un favori dehors = vider), grille des pages numérotées (page vide = numéro seul), emplacements libres dans
# l'ordre de get_free_stacks, compteur « x / N » et emplacements libres restants, description de la carte survolée,
# jeter une carte avec confirmation, avertissement de page vidée ; écran de victoire — ARCHI §9.2, §9.3, §9.4.
# Exécution : client (joueur local). Aucune règle de jeu : tout passe par les demandes de Book.
extends Control

const CardViewScript := preload("res://ui/book/card_view.gd")
const Style := preload("res://ui/book/card_style.gd")

const SHEET_SIZE := Vector2(1240, 680)
const FAV_SIZE := Vector2(54, 66)
const PAGE_SIZE := Vector2(76, 94)
const FREE_SIZE := Vector2(50, 57)
const PAGE_COLUMNS := 6
const FREE_COLUMNS := 9
const DRAG_KEY := "peak_card"

var _book: Book
var _equipment: Equipment
var _browsing: bool = false
var _victory_open: bool = false
var _blocking: bool = false
var _dirty: bool = true
var _drag_from_fav: int = -1
var _hovered: CardViewScript
var _picked_uid: int = -1        # pile choisie d'un clic (pour la jeter) ; -1 = aucune
var _confirm_uid: int = -1

var _browse: Control
var _sheet: PanelContainer
var _progress_label: Label
var _progress_bar: ProgressBar
var _free_label: Label
var _fav_views: Array[CardViewScript] = []
var _page_grid: GridContainer
var _page_views: Array[CardViewScript] = []
var _free_grid: GridContainer
var _free_views: Array[CardViewScript] = []
var _detail_name: Label
var _detail_meta: Label
var _detail_desc: Label
var _detail_warn: Label
var _discard_button: Button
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
		_unlink(_book.changed, _mark_dirty)
		_unlink(_book.favorites_changed, _mark_dirty)
		_unlink(_book.progress_changed, _on_progress_changed)
		_unlink(_book.open_changed, _on_open_changed)
	if _equipment != null:
		_unlink(_equipment.changed, _mark_dirty)
	_book = book
	_equipment = equipment
	if _book != null:
		_book.changed.connect(_mark_dirty)
		_book.favorites_changed.connect(_mark_dirty)
		_book.progress_changed.connect(_on_progress_changed)
		_book.open_changed.connect(_on_open_changed)
	if _equipment != null:
		_equipment.changed.connect(_mark_dirty)
	if _book == null and _browsing:
		close_browse()
	_mark_dirty()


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
	_rebuild()
	_update_blocking()


## Ferme le livre complet ; le livre reste ouvert (mode combat).
func close_browse() -> void:
	_browsing = false
	_browse.visible = false
	_hovered = null
	_picked_uid = -1
	_close_confirm()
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
	spread.add_child(_build_right_page())
	var footer := _label("Glisser une carte sur un favori pour l'ajouter à la barre rapide · glisser un favori hors de la page pour le retirer · Échap ou B : fermer", &"MutedLabel")
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(footer)
	_build_confirm()
	_build_victory()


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
	page.size_flags_stretch_ratio = 1.0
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


func _build_right_page() -> Control:
	var page := _page_panel()
	page.size_flags_stretch_ratio = 1.0
	var box := page.get_child(0) as VBoxContainer
	box.add_child(_label("Emplacements libres", &"HeaderLabel"))
	var scroll := _scroll()
	box.add_child(scroll)
	_free_grid = _grid(FREE_COLUMNS, 5)
	scroll.add_child(_free_grid)
	var detail := PanelContainer.new()
	detail.custom_minimum_size.y = 170
	box.add_child(detail)
	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 3)
	detail.add_child(dbox)
	var top := HBoxContainer.new()
	dbox.add_child(top)
	_detail_name = _label("", &"HeaderLabel")
	_detail_name.add_theme_font_size_override("font_size", 21)
	_detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_detail_name)
	_discard_button = Button.new()
	_discard_button.text = "Jeter…"
	_discard_button.disabled = true
	_discard_button.pressed.connect(_on_discard_pressed)
	top.add_child(_discard_button)
	_detail_meta = _label("", &"MutedLabel")
	dbox.add_child(_detail_meta)
	_detail_desc = _label("", &"")
	_detail_desc.add_theme_font_size_override("font_size", 16)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dbox.add_child(_detail_desc)
	_detail_warn = _label("", &"WarnLabel")
	_detail_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dbox.add_child(_detail_warn)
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


func _overlay(node_name: String, dim: Color) -> Control:
	var o := ColorRect.new()
	o.name = node_name
	o.color = dim
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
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


func _make_view(view_size: Vector2) -> CardViewScript:
	var v: CardViewScript = CardViewScript.new()
	v.custom_minimum_size = view_size
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	v.set_drag_forwarding(_get_drag.bind(v), _can_drop.bind(v), _drop.bind(v))
	v.mouse_entered.connect(_on_view_hovered.bind(v, true))
	v.mouse_exited.connect(_on_view_hovered.bind(v, false))
	v.gui_input.connect(_on_view_input.bind(v))
	return v


## Taille de référence 1280 × 720 ; le livre grandit avec l'écran sans dépasser.
func _apply_scale() -> void:
	var vs := get_viewport_rect().size
	var s := clampf(minf(vs.x / (SHEET_SIZE.x + 40.0), vs.y / (SHEET_SIZE.y + 40.0)), 0.5, 1.6)
	_sheet.pivot_offset = SHEET_SIZE * 0.5
	_sheet.scale = Vector2(s, s)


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
	_rebuild_free(now)
	var left := _book.free_slots_left()
	_free_label.text = "%d emplacement%s libre%s restant%s" % [left, _plural(left), _plural(left), _plural(left)]
	if _picked_uid >= 0 and _book.get_stack(_picked_uid) == null:
		_picked_uid = -1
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
		var key := Settings.get_binding_text(StringName("card_slot_%d" % (i + 1)))
		v.key_text = key if key != "" else str(i + 1)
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
	v.equipped = _equipment != null and _equipment.is_equipped(st.uid)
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


# --- Description, sélection, jeter ---------------------------------------------------------------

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
	_picked_uid = v.uid if v.kind == CardViewScript.Kind.CARD else -1
	_apply_selection()
	_update_detail()


func _apply_selection() -> void:
	for views: Array[CardViewScript] in [_fav_views, _page_views, _free_views]:
		for v in views:
			var sel := _picked_uid >= 0 and v.uid == _picked_uid
			if v.selected != sel:
				v.selected = sel
				v.apply()


func _update_detail() -> void:
	var def: CardDef = null
	var st: CardStack = null
	if _hovered != null and _hovered.kind == CardViewScript.Kind.CARD:
		def = _hovered.def
		st = _book.get_stack(_hovered.uid) if (_book != null and _hovered.uid >= 0) else null
	elif _picked_uid >= 0 and _book != null:
		st = _book.get_stack(_picked_uid)
		def = st.def() if st != null else null
	_discard_button.disabled = _picked_uid < 0
	if def == null:
		_detail_name.text = ""
		_detail_meta.text = ""
		_detail_desc.text = "Survolez une carte pour lire sa description ; cliquez-la pour pouvoir la jeter."
		_detail_warn.text = ""
		return
	var qty := _book.count_of(def.id) if _book != null else 0
	_detail_name.text = def.display_name
	var meta: Array[String] = []
	if def.number >= 0:
		meta.append("Page %03d" % def.number)
	meta.append("Rang %s" % Style.rank_label(def.rank))
	meta.append(Style.category_label(def.category))
	meta.append(Style.mode_label(def))
	meta.append("%d exemplaire%s" % [qty, _plural(qty)])
	if _equipment != null and st != null and _equipment.is_equipped(st.uid):
		meta.append("équipée")
	_detail_meta.text = " · ".join(meta)
	_detail_desc.text = def.description
	if Style.use_empties_page(def, st, qty):
		_detail_warn.text = "Dernier exemplaire : l'utiliser, le fusionner ou le jeter videra la page %03d (progression −1)." % def.number
	elif Style.mode_of(def) == Style.Mode.MATERIAL:
		_detail_warn.text = "Matériau : sert aux recettes et aux échanges, ne va pas dans la barre rapide."
	else:
		_detail_warn.text = ""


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


# --- Glisser-déposer des favoris -----------------------------------------------------------------

func _get_drag(_at: Vector2, v: CardViewScript) -> Variant:
	if v.kind != CardViewScript.Kind.CARD or v.def == null:
		return null
	if v.def.use_mode == CardDef.UseMode.NONE:
		return null                                  # un matériau ne peut pas devenir favori
	var preview: CardViewScript = CardViewScript.new()
	preview.size = FAV_SIZE
	preview.show_card(v.def)
	preview.modulate = Color(1, 1, 1, 0.85)
	v.set_drag_preview(preview)
	_drag_from_fav = v.fav_slot
	return {DRAG_KEY: v.def.id, "from_fav": v.fav_slot}


func _can_drop(_at: Vector2, data: Variant, v: CardViewScript) -> bool:
	return data is Dictionary and (data as Dictionary).has(DRAG_KEY) and v.fav_slot >= 0


func _drop(_at: Vector2, data: Variant, v: CardViewScript) -> void:
	var d := data as Dictionary
	_drag_from_fav = -1
	if _book == null:
		return
	var from: int = int(d.get("from_fav", -1))
	if from == v.fav_slot:
		return
	_book.request_set_favorite(v.fav_slot, StringName(d[DRAG_KEY]))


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


func _unlink(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)
