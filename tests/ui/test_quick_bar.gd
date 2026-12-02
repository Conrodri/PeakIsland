# Rôle : tests de la barre rapide — favoris pleins et vides, quantité 0 grisée mais conservée, barre grisée
# livre fermé, modes lisibles (×N, ∞, temps de torche figé ou en cours), sélection, message d'échec, barre de vie
# — ARCHI §9.2, §9.4.
# Exécution : lanceur de tests headless.
extends TestCase

const FakeBook := preload("res://tests/ui/fake_book.gd")
const Fixtures := preload("res://tests/ui/ui_fixtures.gd")
const QuickBarScript := preload("res://ui/hud/quick_bar.gd")
const CardView := preload("res://ui/book/card_view.gd")

var _book: FakeBook
var _equipment: Equipment
var _health: Health
var _bar: QuickBarScript


func before_each() -> void:
	Fixtures.register_basic()
	_book = FakeBook.new()
	_book.favorites = [&"t_caillou", &"t_hache", &"t_pain"]
	_book.add_test_stack(1, &"t_caillou", 3)
	_book.add_test_stack(2, &"t_hache", 1)
	_equipment = Equipment.new()
	_health = Health.new()
	_bar = (load("res://ui/hud/quick_bar.tscn") as PackedScene).instantiate() as QuickBarScript
	add_child(_bar)
	_bar.bind(_book, _equipment, _health)


func after_each() -> void:
	_bar.bind(null, null, null)
	_book.free()
	_equipment.free()
	_health.free()


func test_three_favorites_three_full_six_empty() -> void:
	assert_eq(_bar.filled_count(), 3, "3 emplacements pleins")
	var empty := 0
	for i in range(Book.QUICK_SLOTS):
		if _bar.get_slot_view(i).kind != CardView.Kind.CARD:
			empty += 1
	assert_eq(empty, 6, "6 emplacements vides")


func test_zero_quantity_greyed_but_kept() -> void:
	var v := _bar.get_slot_view(2)
	assert_eq(v.kind, CardView.Kind.CARD, "favori à quantité 0 toujours présent")
	assert_eq(v.title, "Pain d'essai")
	assert_true(v.dimmed, "favori à quantité 0 grisé")
	assert_false(_bar.get_slot_view(0).dimmed, "favori possédé non grisé")
	_book.add_test_stack(3, &"t_pain", 2)
	_book.changed.emit()
	assert_false(_bar.get_slot_view(2).dimmed, "réobtenue : l'emplacement se rallume")


func test_bar_greyed_when_book_closed() -> void:
	assert_true(_bar.is_greyed(), "livre fermé : barre grisée")
	_book.is_open = true
	assert_false(_bar.is_greyed(), "livre ouvert : barre en couleur")
	_book.is_open = false
	assert_true(_bar.is_greyed(), "refermé : de nouveau grisée")


## G2 : la lettre de rang (H, F…) n'a pas de légende en combat ; le nom grisé de la carte, livre fermé, se lisait
## mal sous la barre de vie. Livre fermé : seule l'aide d'ouverture ; livre ouvert : nom et description.
func test_quick_bar_hides_rank_and_closed_name() -> void:
	for i in range(Book.QUICK_SLOTS):
		assert_false(_bar.get_slot_view(i).show_rank, "pas de lettre de rang dans l'emplacement %d" % (i + 1))
	assert_false(_bar._name_label.visible, "livre fermé : pas de nom de carte")
	assert_true(_bar._desc_label.text.contains("ouvrir le livre"), "livre fermé : aide d'ouverture")
	_book.is_open = true
	assert_true(_bar._name_label.visible, "livre ouvert : nom de la carte sélectionnée")
	assert_eq(_bar._name_label.text, "Caillou d'essai")


func test_modes_readable() -> void:
	assert_eq(_bar.get_slot_view(0).corner_text, "×3", "consommable : quantité")
	assert_eq(_bar.get_slot_view(1).corner_text, "∞", "définitive : ∞")
	assert_eq(_bar.get_slot_view(2).corner_text, "×0", "consommable épuisé")


## Torche rangée : temps restant figé, grisé, signe pause, pas de décompte ; en main : décompte normal.
func test_torch_time_frozen_badge_when_stowed() -> void:
	var torch := Fixtures.card(&"t_torche", "Torche d'essai", &"combat", CardDef.UseMode.EQUIP, 0, -1, 300.0)
	torch.equip_slot = CardDef.Slot.WEAPON
	torch.lifetime_while_equipped = true
	var st := _book.add_test_stack(4, &"t_torche")
	st.left_s = 300.0
	_book.favorites = [&"t_caillou", &"t_hache", &"t_pain", &"t_torche"]
	_book.changed.emit()
	var v := _bar.get_slot_view(3)
	assert_eq(v.corner_text, "5:00", "rangée : temps restant figé affiché")
	assert_true(v.corner_paused, "rangée : badge en pause (grisé)")
	assert_true(_bar._tick.is_stopped(), "rangée : aucun décompte")
	st.left_s = 0.0
	st.expires_at = Game.server_time() + 120.0
	_book.changed.emit()
	assert_eq(v.corner_text, "2:00", "en main : décompte")
	assert_false(v.corner_paused, "en main : badge normal")
	assert_false(_bar._tick.is_stopped(), "en main : le décompte tourne")


func test_key_text_on_every_slot() -> void:
	for i in range(Book.QUICK_SLOTS):
		assert_true(_bar.get_slot_view(i).key_text != "", "touche affichée sur l'emplacement %d" % (i + 1))


func test_selected_slot_highlighted_with_name() -> void:
	_book.is_open = true
	_book.selected_slot = 1
	_book.selection_changed.emit(1)
	assert_true(_bar.get_slot_view(1).selected, "emplacement sélectionné mis en avant")
	assert_false(_bar.get_slot_view(0).selected)
	assert_eq(_bar._name_label.text, "Hache d'essai", "nom de la carte sélectionnée")
	assert_eq(_bar._desc_label.text, "Description de Hache d'essai.", "une seule ligne de description")


func test_failed_use_shows_reason() -> void:
	_book.use_result.emit(1, false, &"no_los")
	assert_eq(_bar._feedback.text, "Cible hors de vue")
	assert_true(_bar._feedback.modulate.a > 0.9, "message visible")
	_book.use_result.emit(1, false, &"conditions")
	assert_true(_bar._feedback.text.begins_with("Conditions non remplies"))


func test_health_bar_follows_hp() -> void:
	_health.max_hp = 120.0
	_health.hp = 45.0
	_health.hp_changed.emit(45.0, 120.0)
	assert_eq(_bar._hp_label.text, "45 / 120")
	assert_eq(_bar._hp_bar.value, 45.0)


func test_page_warning_on_last_numbered_consumable() -> void:
	_book.counts[&"t_caillou"] = 1
	_book.changed.emit()
	assert_true(_bar.get_slot_view(0).warn_page, "dernier exemplaire d'une carte numérotée consommable : signalé")
	assert_false(_bar.get_slot_view(1).warn_page)
