# Rôle : interface commune d'artisanat, de fusion, d'achat et de vente — liste des recettes d'une station
# (Db.recipes_for), coût et produit dessinés comme des cartes, recettes impossibles grisées avec la raison, onglets
# achats / ventes pour un magasin, solde de Jenny toujours visible — ARCHI §5.5, §12.
# Exécution : client. S'ouvre sur Events.trade_open_requested (établi ou magasin via Game.open_trade), se ferme sur
# Events.ui_close_requested (Échap est arbitré par le HUD, ARCHI §8.1), bloque la souris par set_ui_blocking(&"trade").
# Aucune règle de jeu : chaque action part au serveur (Crafter.request_craft), qui revérifie tout.
extends Control

const CardViewScript := preload("res://ui/book/card_view.gd")
const Style := preload("res://ui/book/card_style.gd")

const BLOCK_SOURCE := &"trade"
const CARD_SIZE := Vector2(58, 72)
const DISTANCE_MARGIN := 1.0             # ferme l'interface si le joueur s'éloigne au-delà de max_distance + 1 m

enum Tab { CRAFT, BUY, SELL }
const TAB_TITLES := {Tab.CRAFT: "Fabrication", Tab.BUY: "Achats", Tab.SELL: "Ventes"}
const TAB_TITLES_SHOP := {Tab.CRAFT: "Échanges", Tab.BUY: "Achats", Tab.SELL: "Ventes"}
const ACTION_TEXT := {Tab.CRAFT: "Fabriquer", Tab.BUY: "Acheter", Tab.SELL: "Vendre"}
const CONFIRM_TEXT := "Confirmer (vide la page)"

const REASON_TEXT := {
	Crafter.R_MISSING_TOOL: "Outil requis : %s",
	Crafter.R_CONDITIONS: "Conditions non réunies.",
	Crafter.R_BOOK_FULL: "Livre plein : jetez une carte pour faire de la place.",
	Crafter.R_TOO_FAR: "Trop loin.",
	Crafter.R_NO_STATION: "Station introuvable.",
	Crafter.R_WRONG_STATION: "Cette station ne propose pas cette recette.",
	Crafter.R_DEAD: "Vous êtes mort.",
	Crafter.R_UNKNOWN_RECIPE: "Recette inconnue.",
	Crafter.R_ERROR: "Erreur : voir le journal.",
}

var _player: Player
var _station_id: StringName = &""
var _station_net_id: StringName = &""
var _currency_id: StringName = &""          # monnaie du monde, lue une fois par ouverture (erreur journalisée une fois)
var _open: bool = false
var _tab: int = Tab.CRAFT
var _tabs_present: Array[int] = []
var _recipes: Array[RecipeDef] = []        # recettes visibles de la station, tous onglets
var _confirming: StringName = &""          # recette dont le bouton attend une seconde pression (page menacée)
var _dirty: bool = false

var _panel: PanelContainer
var _title: Label
var _balance: Label
var _tab_bar: TabBar
var _list: VBoxContainer
var _status: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	Events.trade_open_requested.connect(_on_open_requested)
	Events.ui_close_requested.connect(close)


func is_open() -> bool:
	return _open


## Ouvre la station. player : joueur local (par défaut Game.get_local_player()).
func open(station_id: StringName, station_net_id: StringName, player: Player = null) -> void:
	if station_id == &"":
		push_error("TradeUI.open : station vide")
		return
	if _open:
		_close(false)
	_player = player if player != null else Game.get_local_player()
	if _player == null or _player.book == null or _player.crafter == null:
		push_error("TradeUI.open('%s') : aucun joueur local utilisable" % station_id)
		_player = null
		return
	_station_id = station_id
	_station_net_id = station_net_id
	_currency_id = _currency()
	_confirming = &""
	_player.book.changed.connect(_mark_dirty)
	_player.crafter.craft_result.connect(_on_craft_result)
	_open = true
	visible = true
	_title.text = _station_title()
	_status.text = ""
	_collect()
	_build_tabs()
	_rebuild()
	Events.set_ui_blocking(BLOCK_SOURCE, true)


## Ferme la fenêtre et la session de commerce côté serveur (Interactor.end_dialogue).
func close() -> void:
	_close(true)


func _close(end_session: bool) -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(_player):
		if end_session and _player.interactor != null:
			_player.interactor.request_end_dialogue()
		if _player.book.changed.is_connected(_mark_dirty):
			_player.book.changed.disconnect(_mark_dirty)
		if _player.crafter.craft_result.is_connected(_on_craft_result):
			_player.crafter.craft_result.disconnect(_on_craft_result)
	_player = null
	_recipes.clear()
	Events.set_ui_blocking(BLOCK_SOURCE, false)


## Identifiants des recettes affichées dans l'onglet courant, dans l'ordre.
func visible_recipe_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for r: RecipeDef in _recipes:
		if _tab_of(r) == _tab:
			out.append(r.id)
	return out


## Onglets disponibles (valeurs de Tab) ; au plus un = pas de barre d'onglets.
func tabs() -> Array[int]:
	return _tabs_present.duplicate()


func current_tab() -> int:
	return _tab


func select_tab(tab: int) -> void:
	if not _tabs_present.has(tab):
		push_warning("TradeUI.select_tab : onglet %d absent" % tab)
		return
	_tab = tab
	_confirming = &""
	if _tab_bar != null and _tabs_present.size() > 1:
		_tab_bar.current_tab = _tabs_present.find(tab)
	_rebuild()


## Texte du solde (toujours visible).
func balance_text() -> String:
	return _balance.text


## Raison affichée sous la recette (vide = faisable) ; la recette doit être visible dans l'onglet courant.
func reason_text(recipe_id: StringName) -> String:
	var r := _find(recipe_id)
	if r == null:
		return ""
	return _reason_text(r, _player.crafter.refusal_for(r))


## Vrai si fabriquer vide la page d'une carte numérotée (aucun doublon ne la remplacerait).
func empties_a_page(recipe_id: StringName) -> bool:
	var r := _find(recipe_id)
	return r != null and _page_threatened(r)


## Action du bouton de la recette : demande au serveur ; une recette qui vide une page demande une confirmation.
func activate(recipe_id: StringName) -> void:
	var r := _find(recipe_id)
	if not _open or r == null:
		return
	if _player.crafter.refusal_for(r) != &"":
		return
	if _page_threatened(r) and _confirming != r.id:
		_confirming = r.id
		_rebuild()
		return
	_confirming = &""
	_player.crafter.request_craft(r.id, _station_net_id)


func _process(_delta: float) -> void:
	if not _open:
		return
	if not is_instance_valid(_player):
		close()
		return
	var node := WorldState.find(_station_net_id) as Interactable
	if node != null and _player.global_position.distance_to(node.global_position) > node.max_distance + DISTANCE_MARGIN:
		close()
		return
	if _dirty:
		_dirty = false
		_rebuild()


# --- Données -------------------------------------------------------------------------------------

func _on_open_requested(station_id: StringName, station_net_id: StringName) -> void:
	open(station_id, station_net_id)


func _mark_dirty() -> void:
	_dirty = true


func _on_craft_result(recipe_id: StringName, ok: bool, reason: StringName) -> void:
	var r := _find(recipe_id)
	var label := r.display_name if r != null else String(recipe_id)
	if ok:
		_status.text = "Fait : %s." % label
		Events.toast.emit(_status.text)
	else:
		_status.text = "Refusé : %s" % (_reason_text(r, reason) if r != null else String(reason))
		Events.toast.emit(_status.text)
	_dirty = true


## Recettes de la station visibles pour ce joueur : une recette masquée n'apparaît qu'avec toutes ses entrées.
func _collect() -> void:
	_recipes.clear()
	for r: RecipeDef in Db.recipes_for(_station_id):
		if r == null:
			push_error("TradeUI : recette nulle pour la station '%s'" % _station_id)
			continue
		_recipes.append(r)
	_recipes = _recipes.filter(func(r: RecipeDef) -> bool: return not r.hidden or _owns_all_inputs(r))


func _owns_all_inputs(r: RecipeDef) -> bool:
	for ca: CardAmount in r.inputs:
		if ca == null or _player.book.count_of(ca.card_id) < ca.count:
			return false
	return true


func _find(recipe_id: StringName) -> RecipeDef:
	for r: RecipeDef in _recipes:
		if r.id == recipe_id:
			return r
	return null


func _is_shop() -> bool:
	for r: RecipeDef in _recipes:
		if _tab_of(r) != Tab.CRAFT:
			return true
	return false


## La monnaie est une carte du livre (ARCHI §5.5.1) désignée par WorldDef.currency_card. Lue une fois par
## ouverture (_currency_id) : l'erreur d'une monnaie absente n'est journalisée qu'une fois, pas par recette.
func _currency() -> StringName:
	var w := Db.world()
	if w == null or w.currency_card == &"":
		push_error("TradeUI : WorldDef.currency_card absent, ni achats ni ventes ni solde")
		return &""
	return w.currency_card


func _tab_of(r: RecipeDef) -> int:
	if _currency_id == &"":
		return Tab.CRAFT
	for ca: CardAmount in r.inputs:
		if ca != null and ca.card_id == _currency_id:
			return Tab.BUY
	for ca: CardAmount in r.outputs:
		if ca != null and ca.card_id == _currency_id:
			return Tab.SELL
	return Tab.CRAFT


func _station_title() -> String:
	var node := WorldState.find(_station_net_id) as Interactable
	if node is NPC:
		var def := (node as NPC).get_def()
		if def != null:
			return def.display_name
	if node != null and node.prompt != "" and node.prompt != "Interagir":
		return node.prompt
	return String(_station_id)


## Vrai si la recette retire le dernier exemplaire d'une carte numérotée (sa page se viderait).
func _page_threatened(r: RecipeDef) -> bool:
	var needs: Dictionary = {}
	for ca: CardAmount in r.inputs:
		if ca != null:
			needs[ca.card_id] = int(needs.get(ca.card_id, 0)) + ca.count
	for card_id: StringName in needs:
		var def := Db.card(card_id)
		if def != null and def.number >= 0 and _player.book.count_of(card_id) <= int(needs[card_id]):
			return true
	return false


func _reason_text(r: RecipeDef, reason: StringName) -> String:
	match reason:
		&"":
			return ""
		Crafter.R_MISSING_INPUTS:
			return "Il manque : %s" % ", ".join(_missing_list(r))
		Crafter.R_MISSING_TOOL:
			return REASON_TEXT[reason] % ", ".join(_missing_tools(r))
	return REASON_TEXT.get(reason, "Impossible (%s)." % reason)


func _missing_list(r: RecipeDef) -> Array[String]:
	var out: Array[String] = []
	for ca: CardAmount in r.inputs:
		if ca == null:
			continue
		var have := _player.book.count_of(ca.card_id)
		if have < ca.count:
			out.append("%s ×%d" % [_card_name(ca.card_id), ca.count - have])
	return out


func _missing_tools(r: RecipeDef) -> Array[String]:
	var out: Array[String] = []
	for tag: StringName in r.tool_tags:
		if not _player.book.has_tag(tag):
			out.append(Db.card_names_for_tag(tag))
	return out


func _card_name(card_id: StringName) -> String:
	var def := Db.card(card_id)
	return def.display_name if def != null else String(card_id)


# --- Construction de l'interface -----------------------------------------------------------------

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(820, 560)
	center.add_child(_panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_panel.add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root.add_child(header)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_balance = Label.new()
	_balance.add_theme_font_size_override("font_size", 20)
	_balance.add_theme_color_override("font_color", Style.GOLD)
	header.add_child(_balance)
	var close_button := Button.new()
	close_button.text = "Fermer"
	close_button.pressed.connect(close)
	header.add_child(close_button)
	_tab_bar = TabBar.new()
	_tab_bar.tab_changed.connect(_on_tab_changed)
	root.add_child(_tab_bar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Style.MUTED)
	root.add_child(_status)


func _build_tabs() -> void:
	_tabs_present.clear()
	for t: int in [Tab.CRAFT, Tab.BUY, Tab.SELL]:
		for r: RecipeDef in _recipes:
			if _tab_of(r) == t:
				_tabs_present.append(t)
				break
	var titles: Dictionary = TAB_TITLES_SHOP if _is_shop() else TAB_TITLES
	_tab_bar.clear_tabs()
	for t: int in _tabs_present:
		_tab_bar.add_tab(titles[t])
	_tab_bar.visible = _tabs_present.size() > 1
	_tab = _tabs_present[0] if not _tabs_present.is_empty() else Tab.CRAFT
	if _tab_bar.visible:
		_tab_bar.current_tab = 0


func _on_tab_changed(index: int) -> void:
	if index < 0 or index >= _tabs_present.size():
		return
	_tab = _tabs_present[index]
	_confirming = &""
	_rebuild()


func _rebuild() -> void:
	if not _open:
		return
	_collect_keep_visible()
	_balance.text = "" if _currency_id == &"" \
			else "%s : %d" % [_card_name(_currency_id), _player.book.count_of(_currency_id)]
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var shown := 0
	for r: RecipeDef in _recipes:
		if _tab_of(r) != _tab:
			continue
		_list.add_child(_make_row(r))
		shown += 1
	if shown == 0:
		var empty := Label.new()
		empty.text = "Rien à proposer pour l'instant."
		empty.add_theme_color_override("font_color", Style.MUTED)
		_list.add_child(empty)


## Recalcule la liste visible (une recette masquée peut apparaître en cours d'ouverture) sans changer d'onglet.
func _collect_keep_visible() -> void:
	var before := _recipes.size()
	_collect()
	if _recipes.size() != before:
		var keep := _tab
		_build_tabs()
		if _tabs_present.has(keep):
			_tab = keep
			if _tab_bar.visible:
				_tab_bar.set_block_signals(true)
				_tab_bar.current_tab = _tabs_present.find(keep)
				_tab_bar.set_block_signals(false)


func _make_row(r: RecipeDef) -> Control:
	var refusal := _player.crafter.refusal_for(r)
	var row := PanelContainer.new()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	row.add_child(box)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 170
	box.add_child(info)
	var name_label := Label.new()
	name_label.text = r.display_name
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	if not r.tool_tags.is_empty():
		var tools := Label.new()
		var names: Array[String] = []
		for tag: StringName in r.tool_tags:
			names.append(Db.card_names_for_tag(tag))
		tools.text = "Outil : %s" % ", ".join(names)
		tools.add_theme_color_override("font_color", Style.MUTED)
		tools.add_theme_font_size_override("font_size", 13)
		tools.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(tools)
	for ca: CardAmount in r.inputs:
		box.add_child(_card_view(ca, true))
	var arrow := Label.new()
	arrow.text = "→"
	arrow.add_theme_font_size_override("font_size", 24)
	box.add_child(arrow)
	for ca: CardAmount in r.outputs:
		box.add_child(_card_view(ca, false))
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(side)
	var reason := Label.new()
	reason.text = _reason_text(r, refusal)
	reason.add_theme_color_override("font_color", Style.DANGER)
	reason.add_theme_font_size_override("font_size", 14)
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.visible = refusal != &""
	side.add_child(reason)
	var warn_page := refusal == &"" and _page_threatened(r)
	if warn_page:
		var warn := Label.new()
		warn.text = "Attention : vide une page du livre."
		warn.add_theme_color_override("font_color", Style.WARN)
		warn.add_theme_font_size_override("font_size", 14)
		side.add_child(warn)
	var button := Button.new()
	button.text = CONFIRM_TEXT if (warn_page and _confirming == r.id) else ACTION_TEXT[_tab_of(r)]
	button.disabled = refusal != &""
	button.custom_minimum_size.x = 150
	button.pressed.connect(activate.bind(r.id))
	box.add_child(button)
	if refusal != &"":
		row.modulate = Color(1, 1, 1, 0.62)
	return row


func _card_view(ca: CardAmount, is_input: bool) -> Control:
	var cv: Control = CardViewScript.new()
	cv.custom_minimum_size = CARD_SIZE
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var def := Db.card(ca.card_id) if ca != null else null
	if def == null:
		push_error("TradeUI : carte inconnue dans une recette")
		cv.show_empty()
		return cv
	cv.show_card(def)
	cv.corner_text = "×%d" % ca.count if ca.count > 1 else ""
	if is_input:
		var have := _player.book.count_of(ca.card_id)
		cv.dimmed = have < ca.count
		cv.warn_page = def.number >= 0 and have <= ca.count and not cv.dimmed
	cv.apply()
	return cv
