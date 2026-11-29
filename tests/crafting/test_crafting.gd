# Rôle : tests du Crafter (artisanat, fusion, achat, vente) sur le contenu réel — entrées, outils par tag, conditions,
# place dans le livre, proximité de la station, tout ou rien, doublons d'abord — T13.
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1). Contenu réel de data/.
extends "res://tests/crafting/trade_test_base.gd"

const BENCH := &"t_bench"
const ALTAR := &"t_altar"


func _craft(recipe_id: StringName, station_net: StringName) -> Dictionary:
	var before := results.size()
	player.crafter.request_craft(recipe_id, station_net)
	if results.size() != before + 1:
		fail("craft_result non reçu pour %s" % recipe_id)
		return {"ok": false, "reason": &"<aucun>"}
	return results[-1]


func test_flour_needs_wheat_and_grinder_card_and_keeps_grinder() -> void:
	make_station(BENCH, &"baker_bench")
	give(&"ble", 2)
	assert_false(player.crafter.can_craft(Db.recipe(&"craft_farine_de_ble")), "sans meule")
	var r := _craft(&"craft_farine_de_ble", BENCH)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_MISSING_TOOL)
	assert_eq(player.book.count_of(&"ble"), 2, "rien retiré")
	give(&"meule")
	assert_true(player.crafter.can_craft(Db.recipe(&"craft_farine_de_ble")))
	r = _craft(&"craft_farine_de_ble", BENCH)
	assert_true(r["ok"], str(r["reason"]))
	assert_eq(player.book.count_of(&"ble"), 0)
	assert_eq(player.book.count_of(&"farine_de_ble"), 1)
	assert_eq(player.book.count_of(&"meule"), 1, "la meule reste dans le livre")
	var crafted := events_of(&"crafted")
	assert_eq(crafted.size(), 1)
	assert_eq(crafted[0]["recipe_id"], &"craft_farine_de_ble")
	assert_eq(crafted[0]["station"], &"baker_bench")
	var got: Array[Dictionary] = []
	for p: Dictionary in events_of(&"card_obtained"):
		if p["card_id"] == &"farine_de_ble":
			got.append(p)
	assert_eq(got.size(), 1)
	assert_eq(got[0]["source"], &"craft")


func test_missing_inputs_refused_and_nothing_removed() -> void:
	make_station(BENCH, &"baker_bench")
	give(&"ble", 1)
	give(&"meule")
	var r := _craft(&"craft_farine_de_ble", BENCH)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_MISSING_INPUTS)
	assert_eq(player.book.count_of(&"ble"), 1)
	assert_eq(events_of(&"crafted").size(), 0)


func test_full_book_refuses_and_removes_nothing() -> void:
	make_station(BENCH, &"baker_bench")
	give(&"ble", 2)
	give(&"meule")
	fill_book()
	assert_eq(player.book.free_slots_left(), 0)
	var r := _craft(&"craft_farine_de_ble", BENCH)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_BOOK_FULL)
	assert_eq(player.book.count_of(&"ble"), 2, "aucune entrée retirée")
	assert_eq(player.book.count_of(&"farine_de_ble"), 0)


func test_request_far_from_station_refused() -> void:
	make_station(BENCH, &"baker_bench", Vector3(40, 0, 0))
	give(&"ble", 2)
	give(&"meule")
	var r := _craft(&"craft_farine_de_ble", BENCH)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_TOO_FAR)
	assert_eq(player.book.count_of(&"ble"), 2)


func test_unknown_station_and_wrong_station_refused() -> void:
	make_station(BENCH, &"baker_bench")
	make_station(ALTAR, &"fusion_altar")
	give(&"ble", 2)
	give(&"meule")
	assert_eq(_craft(&"craft_farine_de_ble", &"t_nowhere")["reason"], Crafter.R_NO_STATION)
	assert_eq(_craft(&"craft_farine_de_ble", &"")["reason"], Crafter.R_NO_STATION)
	assert_eq(_craft(&"craft_farine_de_ble", ALTAR)["reason"], Crafter.R_WRONG_STATION)
	begin_expect_errors()
	assert_eq(_craft(&"recette_inexistante", BENCH)["reason"], Crafter.R_UNKNOWN_RECIPE)
	end_expect_errors()
	assert_eq(player.book.count_of(&"ble"), 2)


func test_amulet_fusion_refused_by_day_done_by_night() -> void:
	make_station(ALTAR, &"fusion_altar")
	give(&"oeil_de_cyclope")
	give(&"feu_follet")
	give(&"coeur_de_golem")
	set_night(false)
	var r := _craft(&"fusion_amulette_du_cyclope", ALTAR)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_CONDITIONS)
	assert_eq(player.book.count_of(&"oeil_de_cyclope"), 1, "rien retiré de jour")
	set_night(true)
	r = _craft(&"fusion_amulette_du_cyclope", ALTAR)
	assert_true(r["ok"], str(r["reason"]))
	assert_eq(player.book.count_of(&"amulette_du_cyclope"), 1)
	assert_eq(player.book.count_of(&"oeil_de_cyclope"), 0)
	assert_eq(player.book.count_of(&"feu_follet"), 0)


func test_fireball_fusion_gives_three_cards_and_keeps_page_with_duplicate() -> void:
	make_station(ALTAR, &"fusion_altar")
	give(&"feu_follet", 2)       # une page + un doublon
	give(&"torche")
	give(&"champignon_lunaire")
	var number := Db.card(&"feu_follet").number
	assert_true(player.book.get_page(number) != null, "page remplie avant")
	var r := _craft(&"fusion_boule_de_feu", ALTAR)
	assert_true(r["ok"], str(r["reason"]))
	assert_eq(player.book.count_of(&"boule_de_feu"), 3, "trois cartes pour trois entrées")
	assert_eq(player.book.count_of(&"feu_follet"), 1)
	assert_true(player.book.get_page(number) != null, "la page reste remplie : le doublon est pris d'abord")


func test_fusion_with_single_follet_empties_page() -> void:
	make_station(ALTAR, &"fusion_altar")
	give(&"feu_follet")
	give(&"torche")
	give(&"champignon_lunaire")
	var r := _craft(&"fusion_boule_de_feu", ALTAR)
	assert_true(r["ok"], str(r["reason"]))
	assert_true(player.book.get_page(Db.card(&"feu_follet").number) == null, "dernier exemplaire : page vidée")


func test_buy_removes_jenny_and_sell_gives_jenny() -> void:
	var shop := make_npc(&"t_basile", &"basile")
	give(&"jenny", 100)
	var r := _craft(&"achat_shop_marche_hache", shop.net_id)
	assert_true(r["ok"], str(r["reason"]))
	assert_eq(player.book.count_of(&"jenny"), 70)
	assert_eq(player.book.count_of(&"hache"), 1)
	give(&"ble", 3)
	var before := player.book.count_of(&"jenny")
	r = _craft(&"vente_shop_marche_ble", shop.net_id)
	assert_true(r["ok"], str(r["reason"]))
	assert_eq(player.book.count_of(&"ble"), 2)
	assert_true(player.book.count_of(&"jenny") > before, "la vente donne des Jenny")


func test_buy_without_enough_jenny_refused() -> void:
	var shop := make_npc(&"t_basile", &"basile")
	give(&"jenny", 10)
	var r := _craft(&"achat_shop_marche_hache", shop.net_id)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_MISSING_INPUTS)
	assert_eq(player.book.count_of(&"jenny"), 10)


func test_shop_requires_dialogue_with_that_npc_and_its_own_stock() -> void:
	var shop := make_npc(&"t_basile", &"basile", false)
	give(&"jenny", 100)
	assert_eq(_craft(&"achat_shop_marche_hache", shop.net_id)["reason"], Crafter.R_WRONG_STATION, "pas en dialogue")
	player.interactor.begin_dialogue(shop.net_id, Db.dialogue(shop.get_def().dialogue_id).start)
	assert_eq(_craft(&"achat_shop_forge_pioche", shop.net_id)["reason"], Crafter.R_WRONG_STATION, "stock d'un autre magasin")
	assert_true(_craft(&"achat_shop_marche_hache", shop.net_id)["ok"])
	assert_eq(player.book.count_of(&"jenny"), 70)


func test_shop_far_from_npc_refused() -> void:
	var shop := make_npc(&"t_basile", &"basile", true, Vector3(30, 0, 0))
	give(&"jenny", 100)
	assert_eq(_craft(&"achat_shop_marche_hache", shop.net_id)["reason"], Crafter.R_TOO_FAR)
	assert_eq(player.book.count_of(&"jenny"), 100)


func test_dead_player_refused() -> void:
	make_station(BENCH, &"baker_bench")
	give(&"ble", 2)
	give(&"meule")
	player.health.hp = 0.0
	var r := _craft(&"craft_farine_de_ble", BENCH)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_DEAD)
	assert_eq(player.book.count_of(&"ble"), 2)


func test_craft_station_opens_trade_ui_event() -> void:
	var st := make_station(BENCH, &"baker_bench")
	var opened: Array[Array] = []
	var cb := func(station_id: StringName, net: StringName) -> void: opened.append([station_id, net])
	Events.trade_open_requested.connect(cb)
	st.interact_local(player)
	Events.trade_open_requested.disconnect(cb)
	assert_eq(opened.size(), 1)
	assert_eq(opened[0][0], &"baker_bench")
	assert_eq(opened[0][1], BENCH)
