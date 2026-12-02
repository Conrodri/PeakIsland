# Rôle : tests des actions du livre complet — glisser refusé expliqué (carte non utilisable), panneau de détail
# (ligne Usage, boutons selon la carte), Utiliser / Équiper par Book.use_stack (chemin de la barre rapide) et refus
# lisible (REASON_TEXT), double-clic, Ajouter aux / Retirer des favoris (premier emplacement libre), bande
# Équipement (dépôt = équiper, mauvais emplacement expliqué), dépôt sur la barre rapide du HUD pendant le livre
# complet — ARCHI §9.4, §10.
# Exécution : lanceur de tests headless.
extends TestCase

const FakeBook := preload("res://tests/ui/fake_book.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")
const BookUIScript := preload("res://ui/book/book_ui.gd")
const QuickBarScript := preload("res://ui/hud/quick_bar.gd")
const CardView := preload("res://ui/book/card_view.gd")

var _book: FakeBook
var _equipment: Equipment
var _ui: BookUIScript


func before_each() -> void:
	Fixtures.register_basic()
	(Db.card(&"t_hache") as CardDef).equip_slot = CardDef.Slot.WEAPON
	_book = FakeBook.new()
	_book.favorites = [&"t_caillou"]
	_book.add_test_stack(1, &"t_caillou", 1, true)      # page 000
	_book.add_test_stack(2, &"t_hache", 1)
	_book.add_test_stack(3, &"t_pain", 4)
	_book.add_test_stack(4, &"t_ble", 1, true)          # page 001, matériau
	_book.progress = Vector2i(2, 2)
	_book.is_open = true
	_equipment = Equipment.new()
	_ui = (load("res://ui/book/book_ui.tscn") as PackedScene).instantiate() as BookUIScript
	add_child(_ui)
	_ui.bind(_book, _equipment)
	_ui.open_browse()


func after_each() -> void:
	if _ui.is_blocking():
		Events.ui_close_requested.emit()
	_ui.bind(null, null)
	_book.free()
	_equipment.free()


func _click(v: CardView, double: bool = false) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = double
	_ui._on_view_input(click, v)


func _free_view(title: String) -> CardView:
	for v in _ui._free_views:
		if v.title == title:
			return v
	fail("vue « %s » absente des emplacements libres" % title)
	return null


func test_dragging_unusable_card_explains_and_changes_nothing() -> void:
	var ble := _ui._page_views[1]
	assert_eq(ble.title, "Blé d'essai")
	assert_null(_ui._get_drag(Vector2.ZERO, ble), "pas de glisser pour un matériau")
	assert_true(_ui._tip.visible, "bulle près du curseur")
	assert_true(_ui._tip_label.text.contains("Blé d'essai") and _ui._tip_label.text.contains("ne s'utilise pas"),
			"message nommant la carte (%s)" % _ui._tip_label.text)
	assert_eq(_ui._feedback.text, _ui._tip_label.text, "même message dans le panneau")
	assert_true(_book.calls.is_empty(), "aucune demande envoyée (%s)" % [_book.calls])
	assert_eq(_ui._drag_from_fav, -1, "aucun glisser en cours")


func test_detail_of_unusable_card_has_no_use_button() -> void:
	_click(_ui._page_views[1])
	assert_true(_ui._detail_usage_title.visible, "titre Usage")
	assert_true(_ui._detail_usage.text != "", "ligne Usage remplie")
	assert_false(_ui._primary_button.visible, "pas de bouton Utiliser pour un matériau")
	assert_false(_ui._fav_button.visible, "pas de favori pour un matériau")
	assert_true(_ui._discard_button.visible and not _ui._discard_button.disabled, "on peut toujours la jeter")
	_click(_ui._page_views[1], true)
	assert_true(_ui._feedback.text.contains("ne s'utilise pas"), "double-clic : refus expliqué (%s)" % _ui._feedback.text)
	assert_true(_book.calls.is_empty())


func test_use_button_takes_quick_bar_path_and_shows_refusal() -> void:
	_click(_free_view("Pain d'essai"))
	assert_true(_ui._detail_usage.text.contains("Utiliser"), "Usage : comment s'en servir (%s)" % _ui._detail_usage.text)
	assert_true(_ui._primary_button.visible, "bouton visible")
	assert_eq(_ui._primary_button.text, "Utiliser")
	_ui._on_primary_pressed()
	assert_eq(_book.calls, ["use_stack:3"], "Book.use_stack(uid) : même requête que la barre rapide")
	_book.use_result.emit(3, false, &"cooldown")
	assert_true(_ui._feedback.text.contains(QuickBarScript.REASON_TEXT[&"cooldown"]),
			"refus lisible (%s)" % _ui._feedback.text)
	_ui._on_primary_pressed()
	_book.use_result.emit(3, true, &"")
	assert_true(_ui._feedback.text.contains("utilisée"), "succès signalé (%s)" % _ui._feedback.text)


func test_use_result_outside_book_is_ignored() -> void:
	_book.use_result.emit(3, false, &"closed")       # usage par la barre rapide : pas de message dans le livre
	assert_eq(_ui._feedback.text, "")


func test_hovered_card_shows_info_but_no_buttons() -> void:
	_click(_free_view("Pain d'essai"))
	_ui._on_view_hovered(_free_view("Hache d'essai"), true)
	assert_eq(_ui._detail_name.text, "Hache d'essai", "le survol montre l'autre carte")
	assert_false(_ui._primary_button.visible, "pas d'action sur une carte seulement survolée")
	assert_true(_ui._action_hint.visible, "indice : cliquer pour agir")
	_ui._on_view_hovered(_free_view("Hache d'essai"), false)
	assert_eq(_ui._detail_name.text, "Pain d'essai", "retour à la carte choisie")
	assert_true(_ui._primary_button.visible)


func test_equip_button_double_click_and_equipment_strip() -> void:
	var hache := _free_view("Hache d'essai")
	_click(hache)
	assert_eq(_ui._primary_button.text, "Équiper (Main)")
	assert_true(_ui._detail_usage.text.begins_with("S'équipe (main)"), "Usage (%s)" % _ui._detail_usage.text)
	_ui._on_primary_pressed()
	assert_eq(_book.calls, ["use_stack:2"], "Équiper = Book.use_stack")
	_click(hache, true)
	assert_eq(_book.calls[-1], "use_stack:2", "double-clic = action principale")
	# Le serveur a équipé la hache : badge, bande Équipement, bouton Déséquiper.
	_equipment._slots = {int(CardDef.Slot.WEAPON): 2}
	_ui._rebuild()
	var weapon := _ui._equip_views[0]
	assert_eq(weapon.kind, CardView.Kind.CARD, "emplacement Main occupé")
	assert_eq(weapon.title, "Hache d'essai")
	assert_true(weapon.equipped, "badge « équipée »")
	assert_true(_free_view("Hache d'essai").equipped, "badge aussi dans les emplacements libres")
	assert_eq(_ui._equip_views[1].kind, CardView.Kind.EMPTY, "Tête vide")
	assert_eq(_ui._primary_button.text, "Déséquiper")
	assert_true(_ui._detail_meta.text.contains("équipée (Main)"), "méta (%s)" % _ui._detail_meta.text)
	_book.calls.clear()
	_ui._awaiting_use = &"t_hache"
	_book.use_result.emit(2, true, &"")
	assert_true(_ui._feedback.text.contains("équipée"), "retour « équipée » (%s)" % _ui._feedback.text)


func test_drop_on_equipment_slot() -> void:
	var weapon := _ui._equip_views[0]
	var head := _ui._equip_views[1]
	var hache := {"peak_card": &"t_hache", "from_fav": -1, "uid": 2}
	var pain := {"peak_card": &"t_pain", "from_fav": -1, "uid": 3}
	assert_true(_ui._can_drop(Vector2.ZERO, hache, weapon), "dépôt accepté sur un emplacement d'équipement")
	_ui._drop(Vector2.ZERO, hache, head)
	assert_true(_book.calls.is_empty(), "mauvais emplacement : rien")
	assert_true(_ui._tip_label.text.contains("emplacement Main"), "raison dite (%s)" % _ui._tip_label.text)
	_ui._drop(Vector2.ZERO, pain, weapon)
	assert_true(_book.calls.is_empty(), "carte non équipable : rien")
	assert_true(_ui._tip_label.text.contains("ne s'équipe pas"), "raison dite (%s)" % _ui._tip_label.text)
	_ui._drop(Vector2.ZERO, hache, weapon)
	assert_eq(_book.calls, ["use_stack:2"], "dépôt sur Main = équiper")


func test_add_and_remove_favorite() -> void:
	_click(_free_view("Pain d'essai"))
	assert_eq(_ui._fav_button.text, "Ajouter aux favoris")
	_ui._on_fav_pressed()
	assert_eq(_book.calls, ["set_favorite:1:t_pain"], "premier emplacement libre (0 est pris)")
	_book.calls.clear()
	_click(_ui._page_views[0])
	assert_eq(_ui._fav_button.text, "Retirer des favoris")
	_ui._on_fav_pressed()
	assert_eq(_book.calls, ["set_favorite:0:"], "retirer = vider son emplacement")


func test_add_favorite_when_bar_full() -> void:
	var full: Array[StringName] = []
	for i in range(Book.QUICK_SLOTS):
		if i == 0:
			full.append(&"t_caillou")
		else:
			full.append(Fixtures.card(StringName("t_autre_%d" % i), "Autre %d" % i, &"combat", CardDef.UseMode.INSTANT, 1).id)
	_book.favorites = full
	_click(_free_view("Pain d'essai"))
	_ui._on_fav_pressed()
	assert_true(_book.calls.is_empty(), "barre pleine : rien remplacé en douce")
	assert_true(_ui._feedback.text.contains("pleine"), "raison dite (%s)" % _ui._feedback.text)


func test_drop_on_hud_quick_bar_while_browsing() -> void:
	_ui.close_browse()
	var bar := (load("res://ui/hud/quick_bar.tscn") as PackedScene).instantiate() as QuickBarScript
	add_child(bar)
	bar.bind(_book, _equipment, null)
	_ui.attach_quick_bar(bar)
	var slot := bar.get_slot_view(5)
	assert_eq(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "hors du livre complet : la barre ne capte pas la souris")
	_ui.open_browse()
	assert_eq(slot.mouse_filter, Control.MOUSE_FILTER_STOP, "livre complet : la barre accepte les dépôts")
	assert_eq(slot.fav_slot, 5)
	assert_true(_ui._browse.offset_bottom < 0.0, "la bande de la barre rapide reste découverte (%s)" % _ui._browse.offset_bottom)
	var pain := {"peak_card": &"t_pain", "from_fav": -1, "uid": 3}
	assert_true(_ui._can_drop(Vector2.ZERO, pain, slot))
	_ui._drop(Vector2.ZERO, pain, slot)
	assert_eq(_book.calls, ["set_favorite:5:t_pain"], "même requête que la page Favoris")
	# Favori de la barre glissé puis lâché hors d'un emplacement : retiré.
	_ui._drag_from_fav = 0
	_ui._notification(Node.NOTIFICATION_DRAG_END)
	assert_eq(_book.calls[-1], "set_favorite:0:")
	_ui.close_browse()
	assert_eq(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "livre complet fermé : barre rendue au jeu")
	_ui.attach_quick_bar(null)
	bar.bind(null, null, null)
	bar.queue_free()
