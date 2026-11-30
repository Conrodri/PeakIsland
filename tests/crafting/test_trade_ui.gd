# Rôle : tests de l'interface commune de commerce (TradeUI) — recettes masquées, onglets achats / ventes, solde,
# raisons de refus, avertissement de page, blocage de la souris, fermeture sur ui_close_requested — T13.
# Exécution : lanceur de tests headless. Contenu réel de data/.
extends "res://tests/crafting/trade_test_base.gd"

const UI_SCENE := preload("res://ui/trade/trade_ui.tscn")

var ui: Control


func before_each() -> void:
	super.before_each()
	ui = UI_SCENE.instantiate() as Control
	add_child(ui)


func after_each() -> void:
	super.after_each()
	Db.clear_test_defs()


func test_hidden_recipe_absent_until_all_inputs_owned() -> void:
	make_station(&"t_kitchen", &"kitchen")
	give(&"pain")
	give(&"tarte_du_pecheur")
	ui.open(&"kitchen", &"t_kitchen", player)
	assert_false(ui.visible_recipe_ids().has(&"fusion_festin_royal"), "il manque un plat")
	assert_true(ui.visible_recipe_ids().has(&"craft_goujon_grille"), "recette ordinaire visible")
	give(&"carpe_doree")
	await wait_frames(2)
	assert_true(ui.visible_recipe_ids().has(&"fusion_festin_royal"), "les trois plats sont là")


func test_shop_has_buy_and_sell_tabs_and_balance() -> void:
	make_npc(&"t_basile", &"basile")
	give(&"jenny", 42)
	ui.open(&"shop_marche", &"t_basile", player)
	assert_eq(ui.tabs(), [ui.Tab.BUY, ui.Tab.SELL])
	assert_eq(ui.balance_text(), "Jenny : 42")
	assert_true(ui.visible_recipe_ids().has(&"achat_shop_marche_hache"))
	assert_false(ui.visible_recipe_ids().has(&"vente_shop_marche_ble"), "ventes dans l'autre onglet")
	ui.select_tab(ui.Tab.SELL)
	assert_true(ui.visible_recipe_ids().has(&"vente_shop_marche_ble"))
	assert_eq(ui.balance_text(), "Jenny : 42", "solde visible dans les deux onglets")


func test_impossible_recipe_shows_reason() -> void:
	make_npc(&"t_basile", &"basile")
	give(&"jenny", 5)
	ui.open(&"shop_marche", &"t_basile", player)
	assert_true(ui.reason_text(&"achat_shop_marche_hache").begins_with("Il manque"), ui.reason_text(&"achat_shop_marche_hache"))
	give(&"jenny", 100)
	await wait_frames(2)
	assert_eq(ui.reason_text(&"achat_shop_marche_hache"), "")


func test_workbench_without_tool_shows_tool_reason() -> void:
	make_station(&"t_bench", &"baker_bench")
	give(&"ble", 2)
	ui.open(&"baker_bench", &"t_bench", player)
	assert_eq(ui.tabs().size(), 1, "pas d'onglets pour un établi")
	assert_true(ui.reason_text(&"craft_farine_de_ble").begins_with("Outil requis"), ui.reason_text(&"craft_farine_de_ble"))


func test_page_warning_only_when_last_copy_would_go() -> void:
	make_station(&"t_altar", &"fusion_altar")
	give(&"feu_follet")
	give(&"torche")
	give(&"champignon_lunaire")
	ui.open(&"fusion_altar", &"t_altar", player)
	assert_true(ui.empties_a_page(&"fusion_boule_de_feu"), "dernier exemplaire = page menacée")
	give(&"feu_follet")
	give(&"torche")
	give(&"champignon_lunaire")
	await wait_frames(2)
	assert_false(ui.empties_a_page(&"fusion_boule_de_feu"), "un doublon protège la page")


func test_page_warning_asks_confirmation_before_crafting() -> void:
	make_station(&"t_altar", &"fusion_altar")
	give(&"feu_follet")
	give(&"torche")
	give(&"champignon_lunaire")
	ui.open(&"fusion_altar", &"t_altar", player)
	ui.activate(&"fusion_boule_de_feu")
	assert_eq(player.book.count_of(&"boule_de_feu"), 0, "première pression : confirmation seulement")
	ui.activate(&"fusion_boule_de_feu")
	assert_eq(player.book.count_of(&"boule_de_feu"), 3, "seconde pression : fusion")


func test_activate_sends_request_and_updates_balance() -> void:
	make_npc(&"t_basile", &"basile")
	give(&"ble", 3)
	give(&"jenny", 1)
	ui.open(&"shop_marche", &"t_basile", player)
	ui.select_tab(ui.Tab.SELL)
	ui.activate(&"vente_shop_marche_ble")
	assert_eq(player.book.count_of(&"ble"), 2)
	await wait_frames(2)
	assert_eq(ui.balance_text(), "Jenny : %d" % player.book.count_of(&"jenny"))
	assert_true(player.book.count_of(&"jenny") > 1)


func test_blocks_mouse_and_closes_on_ui_close_requested() -> void:
	make_station(&"t_bench", &"baker_bench")
	ui.open(&"baker_bench", &"t_bench", player)
	assert_true(ui.is_open())
	assert_true(Events.is_ui_blocking(), "souris libérée")
	Events.ui_close_requested.emit()
	assert_false(ui.is_open())
	assert_false(Events.is_ui_blocking(), "souris rendue")


func test_opens_on_trade_open_requested() -> void:
	make_station(&"t_bench", &"baker_bench")
	Game._players[PEER] = player
	Events.trade_open_requested.emit(&"baker_bench", &"t_bench")
	var opened: bool = ui.is_open()
	Game._players.erase(PEER)
	assert_true(opened)


func test_closes_when_player_walks_away() -> void:
	make_station(&"t_bench", &"baker_bench")
	ui.open(&"baker_bench", &"t_bench", player)
	player.global_position = Vector3(30, 0, 0)
	await wait_frames(2)
	assert_false(ui.is_open())


func test_close_ends_server_dialogue_session() -> void:
	make_npc(&"t_basile", &"basile")
	ui.open(&"shop_marche", &"t_basile", player)
	assert_eq(player.interactor.get_dialogue_npc_id(), &"t_basile", "session ouverte")
	ui.close()
	assert_eq(player.interactor.get_dialogue_npc_id(), &"", "fermer la fenêtre ferme la session")


func test_reopen_keeps_session_but_walking_away_ends_it() -> void:
	var npc := make_npc(&"t_basile", &"basile")
	ui.open(&"shop_marche", &"t_basile", player)
	ui.open(&"shop_marche", &"t_basile", player)
	assert_eq(player.interactor.get_dialogue_npc_id(), &"t_basile", "rouvrir ne coupe pas la session")
	player.global_position = npc.global_position + Vector3(0, 0, npc.max_distance + 10.0)
	player.interactor._process(0.0)
	assert_eq(player.interactor.get_dialogue_npc_id(), &"", "éloignement : session fermée par le serveur")


func test_death_ends_session() -> void:
	make_npc(&"t_basile", &"basile")
	player.health.hp = 0.0
	assert_true(player.health.is_dead(), "précondition")
	player.interactor._process(0.0)
	assert_eq(player.interactor.get_dialogue_npc_id(), &"", "mort : session fermée")


## R2 F7 : monnaie absente du monde → une seule erreur par ouverture (plus une par recette et par reconstruction).
func test_missing_currency_logged_once() -> void:
	var w := WorldDef.new()
	w.currency_card = &""
	Db.register_test_def(w)
	make_npc(&"t_basile", &"basile")
	begin_expect_errors()
	ui.open(&"shop_marche", &"t_basile", player)
	ui.select_tab(ui.Tab.CRAFT)
	var n := end_expect_errors()
	assert_eq(n, 1, "une seule erreur pour toute l'ouverture")
	assert_eq(ui.tabs(), [ui.Tab.CRAFT], "sans monnaie : ni achats ni ventes")
	assert_eq(ui.balance_text(), "")


func test_currency_comes_from_world_def() -> void:
	var w := WorldDef.new()
	w.currency_card = &"t_or"
	var c := CardDef.new()
	c.id = &"t_or"
	c.display_name = "Or"
	Db.register_test_def(c)
	Db.register_test_def(w)
	make_npc(&"t_basile", &"basile")
	player.book.add_card(&"t_or", 3)
	ui.open(&"shop_marche", &"t_basile", player)
	assert_eq(ui.balance_text(), "Or : 3", "solde de la monnaie du monde")
	assert_eq(ui.tabs(), [ui.Tab.CRAFT], "aucune recette n'utilise t_or : plus d'achats / ventes")
