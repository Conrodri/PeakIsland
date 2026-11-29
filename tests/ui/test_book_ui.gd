# Rôle : tests du livre complet — compteur « x / N », page vide sans nom, emplacements libres dans l'ordre du
# livre, glisser-déposer des favoris, jeter avec confirmation, page menacée, écran de victoire — ARCHI §9.2–§9.4.
# Exécution : lanceur de tests headless.
extends TestCase

const FakeBook := preload("res://tests/ui/fake_book.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")
const BookUIScript := preload("res://ui/book/book_ui.gd")
const CardView := preload("res://ui/book/card_view.gd")

var _book: FakeBook
var _ui: BookUIScript


func before_each() -> void:
	Fixtures.register_basic()
	_book = FakeBook.new()
	_book.favorites = [&"t_caillou"]
	_book.add_test_stack(1, &"t_caillou", 1, true)      # page 000
	_book.add_test_stack(2, &"t_hache", 1)
	_book.add_test_stack(3, &"t_pain", 4)
	_book.progress = Vector2i(1, 3)
	_book.free_left = 43
	_book.is_open = true                                # mode combat : open_browse ne redemande pas l'ouverture
	_ui = (load("res://ui/book/book_ui.tscn") as PackedScene).instantiate() as BookUIScript
	add_child(_ui)
	_ui.bind(_book, null)


func after_each() -> void:
	if _ui.is_blocking():
		Events.ui_close_requested.emit()
	_ui.bind(null, null)
	_book.free()


func test_progress_counter() -> void:
	_book.progress_changed.emit(3, 20)
	assert_true(_ui.get_progress_text().contains("3 / 20"), "affiche « 3 / 20 » (%s)" % _ui.get_progress_text())


func test_empty_page_shows_number_only() -> void:
	_ui.open_browse()
	assert_eq(_ui._page_views.size(), 3, "une case par page numérotée")
	var filled := _ui._page_views[0]
	assert_eq(filled.kind, CardView.Kind.CARD, "page 000 remplie")
	assert_eq(filled.title, "Caillou d'essai")
	for n: int in [1, 2]:
		var v := _ui._page_views[n]
		assert_eq(v.kind, CardView.Kind.EMPTY_PAGE, "page %03d vide" % n)
		assert_eq(v.title, "", "page vide : aucun nom")
		assert_null(v.def, "page vide : aucune carte")
		assert_eq(v.page_number, n, "page vide : numéro affiché")


func test_free_slots_in_book_order_and_counter() -> void:
	_ui.open_browse()
	assert_eq(_ui._free_views.size(), Book.FREE_CAPACITY, "45 emplacements libres dessinés")
	assert_eq(_ui._free_views[0].title, "Hache d'essai", "ordre de get_free_stacks")
	assert_eq(_ui._free_views[1].title, "Pain d'essai")
	assert_eq(_ui._free_views[1].corner_text, "×4", "nombre d'exemplaires")
	assert_eq(_ui._free_views[2].kind, CardView.Kind.EMPTY)
	assert_true(_ui._free_label.text.begins_with("43 "), "emplacements libres restants (%s)" % _ui._free_label.text)


func test_drop_card_on_favorite_and_drag_out_clears() -> void:
	_ui.open_browse()
	var fav := _ui._fav_views[4]
	var hache := _ui._free_views[0]
	assert_true(_ui._can_drop(Vector2.ZERO, {"peak_card": &"t_hache", "from_fav": -1}, fav), "dépôt permis sur un favori")
	assert_false(_ui._can_drop(Vector2.ZERO, {"peak_card": &"t_hache", "from_fav": -1}, hache), "dépôt refusé ailleurs")
	_ui._drop(Vector2.ZERO, {"peak_card": &"t_hache", "from_fav": -1}, fav)
	assert_eq(_book.calls, ["set_favorite:4:t_hache"])
	# Favori glissé puis lâché hors d'un emplacement Favoris : vidé.
	_ui._drag_from_fav = 0
	_ui._notification(Node.NOTIFICATION_DRAG_END)
	assert_eq(_book.calls[-1], "set_favorite:0:", "favori lâché dehors → request_set_favorite(0, &\"\")")


func test_material_cannot_be_dragged_to_favorites() -> void:
	_book.add_test_stack(4, &"t_ble", 1)
	_ui.open_browse()
	var ble: CardView = null
	for v in _ui._free_views:
		if v.title == "Blé d'essai":
			ble = v
	assert_not_null(ble, "matériau affiché")
	if ble != null:
		assert_null(_ui._get_drag(Vector2.ZERO, ble), "un matériau ne se glisse pas vers les favoris")


func test_discard_needs_confirmation() -> void:
	_ui.open_browse()
	var pain := _ui._free_views[1]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_ui._on_view_input(click, pain)
	assert_false(_ui._discard_button.disabled, "carte choisie : bouton Jeter actif")
	_ui._on_discard_pressed()
	assert_true(_ui._confirm.visible, "confirmation demandée")
	assert_true(_book.calls.is_empty(), "rien de jeté avant confirmation")
	_ui._confirm_spin.value = 2
	_ui._on_confirm_discard()
	assert_eq(_book.calls, ["discard:3:2"], "request_discard(uid, nombre)")
	assert_false(_ui._confirm.visible)


func test_last_copy_of_page_is_flagged() -> void:
	_ui.open_browse()
	assert_true(_ui._page_views[0].warn_page, "dernier Caillou de la page 000 : usage signalé")
	_ui._on_view_hovered(_ui._page_views[0], true)
	assert_true(_ui._detail_warn.text.contains("page 000"), "avertissement dans la description")
	_ui._on_view_hovered(_ui._page_views[0], false)


func test_victory_screen_is_sober_and_dismissable() -> void:
	Events.book_completed_local.emit()
	assert_true(_ui._victory.visible, "écran de victoire")
	assert_true(_ui.is_blocking(), "curseur libre pendant la victoire")
	Events.ui_close_requested.emit()
	assert_false(_ui._victory.visible, "on continue à jouer")
	assert_false(_ui.is_blocking())


func test_closing_book_closes_browse() -> void:
	_book.is_open = true
	_ui.open_browse()
	_book.is_open = false
	assert_false(_ui.is_browsing(), "livre fermé (mort…) : livre complet fermé")
