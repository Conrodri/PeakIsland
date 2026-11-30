# Rôle : tests du livre — piles, livre plein, pages numérotées (§9.3), progression, fin de partie, favoris (§9.4),
# tri des emplacements libres, sérialisation.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur).
extends "res://tests/book/book_test_base.gd"


func test_add_and_stack() -> void:
	make_player()
	material(&"t_ble", 5)
	assert_eq(book.add_card(&"t_ble", 7, &"loot"), 7)
	assert_eq(book.count_of(&"t_ble"), 7)
	var sizes: Array[int] = []
	for s: CardStack in book.get_free_stacks():
		sizes.append(s.count)
	sizes.sort()
	assert_eq(sizes, [2, 5] as Array[int], "empilement jusqu'à stack_max")
	assert_eq(book.free_slots_left(), Book.FREE_CAPACITY - 2)
	assert_eq(book.add_card(&"t_ble", 3), 3)
	assert_eq(book.get_free_stacks().size(), 2, "le complément remplit la pile entamée")
	var uids := {}
	for s: CardStack in book.get_stacks():
		assert_false(uids.has(s.uid), "uid unique")
		uids[s.uid] = true
	assert_true(book.has_card(&"t_ble", 10))
	assert_false(book.has_card(&"t_ble", 11))


func test_book_full() -> void:
	make_player()
	material(&"t_pierre", 1)
	material(&"t_bois", 99)
	assert_eq(book.add_card(&"t_pierre", 50), Book.FREE_CAPACITY, "45 emplacements libres seulement")
	assert_eq(book.free_slots_left(), 0)
	assert_eq(book.add_card(&"t_bois", 1), 0, "livre plein : rien d'ajouté")
	assert_eq(book.count_of(&"t_bois"), 0)


func test_numbered_first_copy_goes_to_page_even_when_full() -> void:
	make_player()
	material(&"t_pierre", 1)
	var n := numbered(&"t_num", 0)
	book.add_card(&"t_pierre", Book.FREE_CAPACITY)
	var before := book.get_progress()
	assert_eq(book.add_card(&"t_num", 2), 1, "seul le premier exemplaire trouve sa place (sa page)")
	var page := book.get_page(n.number)
	assert_not_null(page)
	if page != null:
		assert_true(page.in_page)
		assert_eq(page.count, 1)
	assert_eq(book.get_progress().x, before.x + 1)
	# Faire de la place puis recevoir le doublon : il va en libre.
	var pierre := book.uid_for_card(&"t_pierre")
	book.request_discard(pierre, 1)
	assert_eq(book.free_slots_left(), 1, "request_discard libère un emplacement")
	assert_eq(book.add_card(&"t_num", 1), 1)
	assert_eq(book.count_of(&"t_num"), 2)
	var free_num := 0
	for s: CardStack in book.get_free_stacks():
		if s.card_id == &"t_num":
			free_num += s.count
	assert_eq(free_num, 1, "doublon en emplacement libre")


func test_numbered_second_copy_goes_free() -> void:
	make_player()
	var n := numbered(&"t_num", 0, 5)
	assert_eq(book.add_card(&"t_num", 3), 3)
	var page := book.get_page(n.number)
	assert_not_null(page)
	assert_eq(page.count, 1)
	assert_eq(book.get_free_stacks().size(), 1)
	assert_eq(book.get_free_stacks()[0].count, 2)


func test_recipe_takes_duplicate_and_page_stays() -> void:
	make_player()
	var n := numbered(&"t_num", 0, 5)
	book.add_card(&"t_num", 2)
	var page_uid := book.get_page(n.number).uid
	var progress := book.get_progress()
	assert_true(book.remove_card(&"t_num", 1))
	assert_eq(book.count_of(&"t_num"), 1)
	assert_not_null(book.get_page(n.number), "la page reste remplie")
	assert_eq(book.get_page(n.number).uid, page_uid, "l'exemplaire de la page n'a pas été pris")
	assert_eq(book.get_free_stacks().size(), 0)
	assert_eq(book.get_progress(), progress)


func test_last_copy_removed_empties_page() -> void:
	make_player()
	var n := numbered(&"t_num", 0)
	book.add_card(&"t_num", 1)
	var progress := book.get_progress()
	var seen: Array[Vector2i] = []
	book.progress_changed.connect(func(o: int, t: int) -> void: seen.append(Vector2i(o, t)))
	assert_true(book.remove_card(&"t_num", 1))
	assert_null(book.get_page(n.number), "page vide")
	assert_eq(book.get_progress().x, progress.x - 1, "progression −1")
	assert_eq(seen.size(), 1, "progress_changed émis")
	assert_false(book.remove_card(&"t_num", 1), "plus rien à retirer")


func test_duplicate_moves_up_when_page_emptied() -> void:
	make_player()
	var n := numbered(&"t_num", 0)
	book.add_card(&"t_num", 2)
	var page_uid := book.get_page(n.number).uid
	var dup_uid := book.get_free_stacks()[0].uid
	var progress := book.get_progress()
	book.remove_stack(page_uid)
	var page := book.get_page(n.number)
	assert_not_null(page, "le doublon remonte en page")
	assert_eq(page.uid, dup_uid, "uid conservé en passant de libre à page")
	assert_true(page.in_page)
	assert_eq(book.get_free_stacks().size(), 0)
	assert_eq(book.get_progress(), progress)


func test_equipped_card_in_page_counts() -> void:
	make_player()
	var c := equip_card(&"t_chapeau", CardDef.Slot.HEAD, {&"max_hp": 10.0})
	c.number = NUM_BASE
	var before := book.get_progress().x
	book.add_card(&"t_chapeau")
	book.set_open(true)
	var uid := book.get_page(c.number).uid
	assert_eq(use(uid), &"")
	assert_true(player.equipment.is_equipped(uid))
	assert_not_null(book.get_page(c.number), "carte équipée toujours en page")
	assert_eq(book.get_progress().x, before + 1, "la page compte")


func test_book_completed_once() -> void:
	make_player()
	numbered(&"t_n0", 0)
	numbered(&"t_n1", 1)
	numbered(&"t_n2", 2)
	var local_done: Array[int] = []
	var on_local := func() -> void: local_done.append(1)
	Events.book_completed_local.connect(on_local)
	var all := Db.numbered_cards()
	for i in range(all.size() - 1):
		book.add_card(all[i].id)
	assert_false(book.completed)
	assert_eq(events_of(&"book_completed").size(), 0)
	book.add_card(all[-1].id)
	assert_true(book.completed)
	assert_eq(book.get_progress(), Vector2i(all.size(), all.size()))
	book.remove_card(all[0].id, 1)
	assert_true(book.completed, "perdre une carte n'annule pas la victoire")
	book.add_card(all[0].id)
	Events.book_completed_local.disconnect(on_local)
	var done := events_of(&"book_completed")
	assert_eq(done.size(), 1, "book_completed une seule fois")
	if done.size() == 1:
		assert_eq(done[0]["count"], all.size())
	assert_eq(local_done.size(), 1, "Events.book_completed_local une seule fois")


func test_card_obtained_event() -> void:
	make_player()
	material(&"t_ble", 99)
	var local: Array[Array] = []
	var on_local := func(id: StringName, n: int) -> void: local.append([id, n])
	Events.card_obtained_local.connect(on_local)
	book.add_card(&"t_ble", 4, &"loot")
	Events.card_obtained_local.disconnect(on_local)
	var got := events_of(&"card_obtained")
	assert_eq(got.size(), 1)
	if got.size() == 1:
		assert_eq(got[0]["card_id"], &"t_ble")
		assert_eq(got[0]["count"], 4)
		assert_eq(got[0]["source"], &"loot")
	assert_eq(events[0]["peer"], 1)
	assert_eq(local.size(), 1, "card_obtained_local chez le propriétaire")


func test_round_trip_to_dict() -> void:
	make_player()
	material(&"t_ble", 5)
	var n := numbered(&"t_num", 0, 3)
	var fx := RecordEffect.new()
	var timed := instant(&"t_torche", 0, 1, fx_list(fx))
	timed.lifetime_s = 300.0
	instant(&"t_charges", 3, 1, fx_list(fx))
	book.add_card(&"t_ble", 7)
	book.add_card(&"t_num", 3)
	book.add_card(&"t_torche")
	book.add_card(&"t_charges")
	book.request_set_favorite(2, &"t_torche")
	book.completed = true
	var d := book.to_dict()
	var parsed := JSON.parse_string(JSON.stringify(d, "", true, true)) as Dictionary
	var b2 := Book.new()
	b2.from_dict(parsed)
	assert_eq(b2.to_dict(), d, "aller-retour to_dict / from_dict identique (via JSON)")
	assert_eq(b2.count_of(&"t_ble"), 7)
	assert_not_null(b2.get_page(n.number))
	assert_eq(b2.get_favorites()[2], &"t_torche")
	assert_true(b2.completed)
	b2.free()


func test_favorite_kept_at_zero_then_usable_again() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 1)
	book.request_set_favorite(0, &"t_caillou")
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"")
	assert_eq(book.count_of(&"t_caillou"), 0)
	assert_eq(book.get_favorites()[0], &"t_caillou", "le favori reste à quantité 0")
	assert_eq(book.uid_for_card(&"t_caillou"), -1)
	book.use_slot(0)
	assert_eq(results[-1]["reason"], &"missing", "emplacement épuisé : missing")
	assert_eq(book.selected_slot, 0)
	book.add_card(&"t_caillou", 2)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"", "de nouveau lançable")
	assert_eq(book.count_of(&"t_caillou"), 1)


func test_starting_cards_become_favorites_in_order() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	material(&"t_jenny", 9999)
	instant(&"t_rocher", 1, 10, fx_list(fx))
	book.add_card(&"t_caillou", 10, &"start")
	book.add_card(&"t_rocher", 3, &"start")
	book.add_card(&"t_jenny", 20, &"start")
	book.add_card(&"t_rocher", 1, &"loot")
	var favs := book.get_favorites()
	assert_eq(favs.size(), Book.QUICK_SLOTS)
	assert_eq(favs[0], &"t_caillou")
	assert_eq(favs[1], &"t_rocher")
	for i in range(2, Book.QUICK_SLOTS):
		assert_eq(favs[i], &"", "aucun autre favori automatique")
	var d := book.to_dict()
	assert_eq((d["favorites"] as Array)[0], "t_caillou", "favoris dans to_dict")


func test_favorite_rules() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	material(&"t_ble", 99)
	var changes: Array[int] = []
	book.favorites_changed.connect(func() -> void: changes.append(1))
	book.request_set_favorite(0, &"t_ble")
	assert_eq(book.get_favorites()[0], &"", "matériau refusé en favori")
	book.request_set_favorite(0, &"t_caillou")
	book.request_set_favorite(4, &"t_caillou")
	assert_eq(book.get_favorites()[0], &"", "favori déplacé")
	assert_eq(book.get_favorites()[4], &"t_caillou")
	book.request_set_favorite(4, &"")
	assert_eq(book.get_favorites()[4], &"", "&\"\" vide l'emplacement")
	assert_eq(changes.size(), 4, "3 changements + le refus du matériau, renvoyé au propriétaire (R2 F4)")


func test_select_step_skips_empty_slots() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_a", 1, 99, fx_list(fx))
	instant(&"t_b", 1, 99, fx_list(fx))
	book.request_set_favorite(2, &"t_a")
	book.request_set_favorite(6, &"t_b")
	var seen: Array[int] = []
	book.selection_changed.connect(func(s: int) -> void: seen.append(s))
	book.select_step(1)
	assert_eq(book.selected_slot, 2)
	book.select_step(1)
	assert_eq(book.selected_slot, 6)
	book.select_step(1)
	assert_eq(book.selected_slot, 2, "retour au début")
	book.select_step(-1)
	assert_eq(book.selected_slot, 6)
	book.select_slot(8)
	assert_eq(seen, [2, 6, 2, 6, 8] as Array[int])


func test_free_stacks_sorted_by_category_then_name() -> void:
	make_player()
	var a := make_card(&"t_zeta", &"combat")
	a.display_name = "Zeta"
	var b := make_card(&"t_alpha", &"combat")
	b.display_name = "alpha"
	var c := make_card(&"t_pain", &"food")
	c.display_name = "Pain"
	var d := make_card(&"t_bois", &"material")
	d.display_name = "Bois"
	var e := make_card(&"t_hache", &"tool")
	e.display_name = "Hache"
	var f := make_card(&"t_cle", &"special")
	f.display_name = "Clé"
	for id: StringName in [&"t_cle", &"t_bois", &"t_pain", &"t_zeta", &"t_hache", &"t_alpha"]:
		book.add_card(id)
	var order: Array[StringName] = []
	for s: CardStack in book.get_free_stacks():
		order.append(s.card_id)
	assert_eq(order, [&"t_alpha", &"t_zeta", &"t_hache", &"t_pain", &"t_bois", &"t_cle"] as Array[StringName])


func test_open_close_request() -> void:
	make_player()
	var seen: Array[bool] = []
	book.open_changed.connect(func(o: bool) -> void: seen.append(o))
	book.request_set_open(true)
	assert_true(book.is_open)
	book.request_set_open(false)
	assert_false(book.is_open)
	assert_eq(seen, [true, false] as Array[bool])


func test_remove_card_fails_without_enough() -> void:
	make_player()
	material(&"t_ble", 99)
	book.add_card(&"t_ble", 2)
	assert_false(book.remove_card(&"t_ble", 3))
	assert_eq(book.count_of(&"t_ble"), 2, "rien de retiré")
