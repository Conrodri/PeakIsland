# Rôle : tests de Book.use_stack (bouton Utiliser / Équiper du livre complet) : même requête que la barre rapide
# (visée de Player.get_aim, cible du TargetSelector), refus serveur identiques, bascule d'équipement — ARCHI §9.4, §10.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur).
extends "res://tests/book/book_test_base.gd"


func test_use_stack_equips_then_unequips() -> void:
	make_player()
	equip_card(&"t_casque", CardDef.Slot.HEAD, {&"armor": 2.0})
	book.add_card(&"t_casque")
	book.set_open(true)
	var uid := book.uid_for_card(&"t_casque")
	book.use_stack(uid)
	assert_eq(results[-1]["reason"], &"", "équipée")
	assert_true(player.equipment.is_equipped(uid))
	assert_eq(player.equipment.get_uid(CardDef.Slot.HEAD), uid)
	book.use_stack(uid)
	assert_eq(results[-1]["reason"], &"")
	assert_false(player.equipment.is_equipped(uid), "même geste : retirée")


func test_use_stack_refusals_match_quick_bar() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_pomme", 1, 5, fx_list(fx))
	book.add_card(&"t_pomme", 2)
	material(&"t_pierre", 9)
	book.add_card(&"t_pierre", 1)
	var uid := book.uid_for_card(&"t_pomme")
	book.use_stack(uid)
	assert_eq(results[-1]["reason"], &"closed", "livre fermé : refusé comme par la barre rapide")
	book.set_open(true)
	book.use_stack(book.uid_for_card(&"t_pierre"))
	assert_eq(results[-1]["reason"], &"not_usable", "matériau : refusé")
	book.use_stack(uid)
	assert_eq(results[-1]["reason"], &"", "lancée")
	assert_eq(fx.calls.size(), 1)
	assert_eq(book.count_of(&"t_pomme"), 1, "consommée")


func test_use_stack_does_not_change_selection() -> void:
	make_player()
	instant(&"t_pomme", 1, 5, fx_list(RecordEffect.new()))
	book.add_card(&"t_pomme", 1)
	book.set_open(true)
	book.select_slot(4)
	book.use_stack(book.uid_for_card(&"t_pomme"))
	assert_eq(book.selected_slot, 4, "la sélection de la barre rapide ne bouge pas")
