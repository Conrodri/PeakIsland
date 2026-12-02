# Rôle : tests du Crafter (artisanat, fusion, achat, vente) sur le contenu réel — entrées, outils par tag, conditions,
# place dans le livre, proximité de la station, tout ou rien, doublons d'abord — T13.
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1). Contenu réel de data/.
extends "res://tests/crafting/trade_test_base.gd"

const BENCH := &"t_bench"
const ALTAR := &"t_altar"


## Capture les push_warning (le lanceur ne compte que les erreurs).
class WarningCatcher extends Logger:
	var _mutex := Mutex.new()
	var _messages: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_messages.append("%s %s" % [code, rationale])
		_mutex.unlock()

	## Vrai si un avertissement contient tous les fragments.
	func has(fragments: Array) -> bool:
		_mutex.lock()
		var msgs := _messages.duplicate()
		_mutex.unlock()
		for m: String in msgs:
			if fragments.all(func(f: String) -> bool: return m.contains(f)):
				return true
		return false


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
	give(&"ble", 3)       # la pile de blé survit au retrait de 2 : aucune place libérée pour la farine
	give(&"meule")
	fill_book()
	assert_eq(player.book.free_slots_left(), 0)
	var r := _craft(&"craft_farine_de_ble", BENCH)
	assert_false(r["ok"])
	assert_eq(r["reason"], Crafter.R_BOOK_FULL)
	assert_eq(player.book.count_of(&"ble"), 3, "aucune entrée retirée")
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
	assert_eq(_craft(&"achat_shop_marche_hache", shop.net_id)["reason"], Crafter.R_WRONG_STATION,
			"R1 M1 : en dialogue mais magasin pas ouvert par un choix")
	# Vrai parcours : le choix « Acheter ou vendre » (OpenTradeAction) enregistre le magasin dans la session.
	var opened: Array = []
	var cb := func(station_id: StringName, net: StringName) -> void: opened.append([station_id, net])
	Events.trade_open_requested.connect(cb)
	assert_true(player.interactor._server_dialogue_choice(shop.net_id, &"start", _trade_choice(shop)))
	Events.trade_open_requested.disconnect(cb)
	assert_eq(opened, [[&"shop_marche", shop.net_id]])
	assert_eq(player.interactor.get_trade_station(), &"shop_marche")
	assert_eq(player.interactor.get_dialogue_npc_id(), shop.net_id, "le vendeur reste en cours après le choix")
	assert_eq(_craft(&"achat_shop_forge_pioche", shop.net_id)["reason"], Crafter.R_WRONG_STATION, "stock d'un autre magasin")
	assert_true(_craft(&"achat_shop_marche_hache", shop.net_id)["ok"])
	assert_eq(player.book.count_of(&"jenny"), 70)
	player.interactor.end_dialogue()
	assert_eq(_craft(&"achat_shop_marche_hache", shop.net_id)["reason"], Crafter.R_WRONG_STATION, "session fermée")


## Indice du choix du nœud de départ qui ouvre un magasin.
func _trade_choice(npc: NPC) -> int:
	var dialogue := Db.dialogue(npc.get_def().dialogue_id)
	var start := dialogue.get_node_by_id(dialogue.start)
	for i in range(start.choices.size()):
		for a: Action in start.choices[i].actions:
			if a is OpenTradeAction:
				return i
	fail("aucun choix de départ n'ouvre de magasin")
	return -1


class _Never:
	extends Condition
	func _is_met(_player: Player) -> bool:
		return false


## R1 M1 : un magasin derrière un choix aux conditions non remplies reste fermé — le Crafter ne déduit plus l'offre
## de la structure du dialogue (ancien _npc_offers), seul le choix réellement joué compte.
func test_shop_behind_unmet_choice_conditions_stays_closed() -> void:
	var trade := OpenTradeAction.new()
	trade.station_id = &"shop_marche"
	var choice := DialogueChoice.new()
	choice.text = "Acheter (réservé)"
	choice.conditions = [_Never.new()] as Array[Condition]
	choice.actions = [trade] as Array[Action]
	var node := DialogueNode.new()
	node.id = &"start"
	node.choices = [choice] as Array[DialogueChoice]
	var dlg := DialogueDef.new()
	dlg.id = &"t20_dlg"
	dlg.start = &"start"
	dlg.nodes = [node] as Array[DialogueNode]
	var def := NPCDef.new()
	def.id = &"t20_vendeur"
	def.display_name = "Vendeur réservé"
	def.dialogue_id = &"t20_dlg"
	def.visual = load("res://visuals/characters/npc_villager.tscn") as PackedScene
	Db.register_test_def(dlg)
	Db.register_test_def(def)
	var npc := make_npc(&"t_reserve", &"t20_vendeur", false)
	give(&"jenny", 100)
	player.interactor.begin_dialogue(npc.net_id, &"start")
	assert_false(player.interactor._server_dialogue_choice(npc.net_id, &"start", 0), "conditions non remplies")
	assert_eq(player.interactor.get_trade_station(), &"")
	assert_eq(_craft(&"achat_shop_marche_hache", npc.net_id)["reason"], Crafter.R_WRONG_STATION)
	assert_eq(player.book.count_of(&"jenny"), 100)
	Db.clear_test_defs()


## R2 M4 : deux sorties distinctes se disputent la dernière place (room_for vérifie chacune seule) : la recette
## échoue en cours de route et tout est annulé (sortie déjà ajoutée retirée, entrée rendue).
func test_craft_failing_midway_is_rolled_back() -> void:
	for id: StringName in [&"t20_out_a", &"t20_out_b"]:
		var c := CardDef.new()
		c.id = id
		c.display_name = String(id)
		c.stack_max = 1
		Db.register_test_def(c)
	var r := RecipeDef.new()
	r.id = &"t20_two_outputs"
	r.display_name = "Deux sorties"
	r.station = &"t20_station"
	var input := CardAmount.new()
	input.card_id = &"jenny"
	input.count = 1
	r.inputs = [input] as Array[CardAmount]
	var outputs: Array[CardAmount] = []
	for id: StringName in [&"t20_out_a", &"t20_out_b"]:
		var ca := CardAmount.new()
		ca.card_id = id
		ca.count = 1
		outputs.append(ca)
	r.outputs = outputs
	Db.register_test_def(r)
	make_station(BENCH, &"t20_station")
	give(&"jenny", 5)
	fill_book()
	assert_true(player.book.remove_card(&"t13_filler_0"))
	assert_eq(player.book.free_slots_left(), 1, "précondition : une seule place libre")
	assert_false(player.crafter.can_craft(r), "place cumulée vérifiée : deux sorties, une seule place")
	var obtained_before := events_of(&"card_obtained").size()
	var res := _craft(&"t20_two_outputs", BENCH)
	assert_false(res["ok"])
	assert_eq(events_of(&"card_obtained").size(), obtained_before, "aucune carte ajoutée puis retirée : pas d'effet de bord")
	assert_eq(res["reason"], Crafter.R_BOOK_FULL)
	assert_eq(player.book.count_of(&"jenny"), 5, "entrée rendue")
	assert_eq(player.book.count_of(&"t20_out_a"), 0, "sortie ajoutée retirée")
	assert_eq(player.book.count_of(&"t20_out_b"), 0)
	assert_eq(player.book.free_slots_left(), 1, "livre revenu à l'état initial")
	assert_eq(events_of(&"crafted").size(), 0)
	Db.clear_test_defs()


## Place cumulée d'une liste d'actions (récompense de quête, choix de dialogue) : jenny (nouvelle pile) puis deux
## cartes non empilables, deux places libres seulement : la liste est refusée en entier, rien n'est donné.
func test_action_list_checks_cumulated_room() -> void:
	for id: StringName in [&"t22_unique_a", &"t22_unique_b"]:
		var c := CardDef.new()
		c.id = id
		c.display_name = String(id)
		c.stack_max = 1
		Db.register_test_def(c)
	fill_book()
	assert_true(player.book.remove_card(&"t13_filler_0"))
	assert_true(player.book.remove_card(&"t13_filler_1"))
	assert_eq(player.book.free_slots_left(), 2)
	var list: Array[Action] = []
	for spec: Array in [[&"jenny", 40], [&"t22_unique_a", 1], [&"t22_unique_b", 1]]:
		var a := GiveCardAction.new()
		a.card_id = spec[0]
		a.count = spec[1]
		list.append(a)
	assert_false(Action.all_can_execute(list, player, "test"), "3 piles pour 2 places")
	assert_false(Action.execute_all(list, player, "test"))
	assert_eq(player.book.count_of(&"jenny"), 0, "aucun don partiel")
	assert_eq(player.book.count_of(&"t22_unique_a"), 0)
	list.remove_at(0)
	assert_true(Action.execute_all(list, player, "test"), "2 piles pour 2 places")
	Db.clear_test_defs()


## R1 B4 : noms d'outils servis par Db (GatherNode, TradeUI), plus par le Crafter.
func test_db_card_names_for_tag() -> void:
	for id: StringName in [&"t20_canne", &"t20_canne_v2"]:
		var c := CardDef.new()
		c.id = id
		c.display_name = "Canne %s" % id
		c.tags = [&"t20_peche"] as Array[StringName]
		Db.register_test_def(c)
	var names := Db.card_names_for_tag(&"t20_peche")
	assert_true(names.contains("Canne t20_canne") and names.contains(" ou ") and names.contains("Canne t20_canne_v2"), names)
	assert_eq(Db.card_names_for_tag(&"t20_aucun"), "t20_aucun", "aucune carte : le tag lui-même")
	var g := make_gather(&"t20_lac", &"t20_goujon", Vector3(1, 0, 0), &"t20_peche")
	assert_eq(g.get_prompt(player), "Il faut %s équipé" % names)


## R3 A5 : la demande RPC d'un autre pair est refusée sans rien fabriquer ni répondre.
func test_req_craft_from_non_owner_refused() -> void:
	var other := PLAYER_SCENE.instantiate() as Player
	other.name = "2"
	add_child(other)
	other.peer_id = 2
	other.global_position = Vector3.ZERO
	make_station(BENCH, &"baker_bench")
	var got: Array = []
	var cb := func(recipe_id: StringName, ok: bool, reason: StringName) -> void: got.append([recipe_id, ok, reason])
	other.crafter.craft_result.connect(cb)
	var catcher := WarningCatcher.new()
	OS.add_logger(catcher)
	other.crafter._req_craft(&"craft_farine_de_ble", BENCH)   # pair hors-ligne : expéditeur 1, propriétaire 2
	OS.remove_logger(catcher)
	assert_true(catcher.has(["Crafter._req_craft : demande du pair 1 refusée (propriétaire 2)"]), "refus journalisé")
	assert_false(catcher.has(["fabrication"]), "la demande n'a pas atteint _server_craft")
	assert_eq(got.size(), 0, "aucune réponse")
	assert_eq(results.size(), 0, "rien chez le propriétaire 1 non plus")
	other.queue_free()


## R3 A5 : demandes malformées du propriétaire (recette vide ou inconnue, station vide) via la vraie RPC.
func test_req_craft_malformed_requests_refused() -> void:
	make_station(BENCH, &"baker_bench")
	give(&"ble", 2)
	give(&"meule")
	player.crafter._req_craft(&"", BENCH)
	assert_eq(results[-1]["reason"], Crafter.R_UNKNOWN_RECIPE, "recette vide : refus sans erreur de données")
	begin_expect_errors()
	player.crafter._req_craft(&"recette_inexistante", BENCH)
	end_expect_errors()
	assert_eq(results[-1]["reason"], Crafter.R_UNKNOWN_RECIPE)
	player.crafter._req_craft(&"craft_farine_de_ble", &"")
	assert_eq(results[-1]["reason"], Crafter.R_NO_STATION, "station vide")
	assert_eq(results.size(), 3)
	assert_eq(player.book.count_of(&"ble"), 2, "rien retiré")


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
