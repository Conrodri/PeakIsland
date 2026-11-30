# Rôle : tests des points de récolte (GatherNode) — outil équipé, conditions, durée, épuisement et réapparition
# via WorldState, événement gathered, quêtes cachées du contenu réel — T13.
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1). Contenu réel de data/.
extends "res://tests/crafting/trade_test_base.gd"


func test_wheat_emits_gathered_and_hidden_quest_gives_wheat() -> void:
	make_gather(&"t_wheat", &"wheat")
	assert_true(player.interactor._server_interact(&"t_wheat"), "chemin serveur complet (portée, can_interact)")
	var g := events_of(&"gathered")
	assert_eq(g.size(), 1)
	assert_eq(g[0]["kind"], &"wheat")
	assert_eq(g[0]["node_id"], &"t_wheat")
	assert_eq(g[0]["tool_card"], &"")
	assert_eq(player.book.count_of(&"ble"), 1, "la quête cachée qh_ble donne la carte")


func test_gather_node_gives_no_card_itself() -> void:
	var node := make_gather(&"t_none", &"kind_without_quest")
	node.interact_server(player)
	assert_eq(events_of(&"gathered").size(), 1)
	assert_eq(player.book.get_stacks().size(), 0, "aucune carte donnée par le point lui-même")


func test_exhausted_then_back_after_respawn() -> void:
	var node := make_gather(&"t_respawn", &"wheat", Vector3(1, 0, 0), &"", [], 0.0, 0.3)
	node.interact_server(player)
	assert_false(node.can_interact(player), "épuisé")
	assert_true(node.is_exhausted())
	node.interact_server(player)
	assert_eq(events_of(&"gathered").size(), 1, "un point épuisé ne se récolte pas")
	assert_eq(node.get_prompt(player), GatherNode.HIDDEN_RULE_TEXT)
	assert_true(await wait_until(func() -> bool: return node.can_interact(player), 3.0), "de retour après respawn_s")
	node.interact_server(player)
	assert_eq(events_of(&"gathered").size(), 2)


func test_exhaustion_is_world_state_visible_to_late_nodes() -> void:
	var node := make_gather(&"t_late", &"wheat")
	node.interact_server(player)
	assert_true(float(WorldState.get_state(&"t_late", 0.0)) > Game.server_time(), "état au WorldState")
	assert_true(WorldState.to_dict().has("t_late"), "présent dans l'instantané envoyé aux arrivants")
	remove_child(node)
	node.free()
	var late := make_gather(&"t_late", &"wheat")
	assert_true(late.is_exhausted(), "un pair arrivé après voit le point épuisé")


func test_respawn_zero_is_inexhaustible() -> void:
	var node := make_gather(&"t_lake", &"goujon", Vector3(1, 0, 0), &"", [], 0.0, 0.0)
	node.interact_server(player)
	assert_true(node.can_interact(player))
	node.interact_server(player)
	assert_eq(events_of(&"gathered").size(), 2)
	assert_false(WorldState.to_dict().has("t_lake"), "aucun état d'épuisement")


func test_fishing_needs_equipped_rod() -> void:
	var node := make_gather(&"t_pond", &"goujon", Vector3(1, 0, 0), &"fishing_rod", [], 0.0, 0.0)
	assert_false(node.can_interact(player), "sans canne")
	assert_true(node.get_prompt(player).begins_with("Il faut"), node.get_prompt(player))
	assert_false(player.interactor._server_interact(&"t_pond"), "le serveur refuse")
	give(&"canne_a_peche")
	assert_false(node.can_interact(player), "canne dans le livre mais non équipée")
	equip(&"canne_a_peche")
	assert_true(node.can_interact(player), "canne équipée")
	assert_true(player.interactor._server_interact(&"t_pond"))
	var g := events_of(&"gathered")
	assert_eq(g.size(), 1)
	assert_eq(g[0]["tool_card"], &"canne_a_peche")
	assert_true((g[0]["tags"] as Array).has(&"fishing_rod"))
	assert_eq(player.book.count_of(&"goujon"), 1, "qh_goujon")


func test_better_rod_tag_refuses_basic_rod() -> void:
	var node := make_gather(&"t_deep", &"carpe_doree", Vector3(1, 0, 0), &"fishing_rod_v2", [], 0.0, 120.0)
	give(&"canne_a_peche")
	equip(&"canne_a_peche")
	assert_false(node.can_interact(player), "la canne simple ne suffit pas")
	give(&"canne_a_peche_v2")
	equip(&"canne_a_peche_v2")
	assert_true(node.can_interact(player))


func test_moon_mushroom_refused_by_day_taken_by_night() -> void:
	var conds: Array[Condition] = [night_condition()]
	var node := make_gather(&"t_moon", &"moon_mushroom", Vector3(1, 0, 0), &"", conds)
	set_night(false)
	assert_false(node.can_interact(player), "de jour")
	var hint := node.get_prompt(player).to_lower()
	assert_false(hint.contains("nuit"), "l'invite ne dévoile pas la règle : " + hint)
	assert_false(player.interactor._server_interact(&"t_moon"))
	assert_eq(events_of(&"gathered").size(), 0)
	set_night(true)
	assert_true(node.can_interact(player), "de nuit")
	assert_true(player.interactor._server_interact(&"t_moon"))
	assert_eq(events_of(&"gathered").size(), 1)
	assert_eq(player.book.count_of(&"champignon_lunaire"), 1, "qh_champignon")


func test_duration_completes_when_player_stays() -> void:
	var node := make_gather(&"t_slow", &"iron_vein", Vector3(1, 0, 0), &"", [], 0.3, 60.0)
	node.interact_server(player)
	assert_eq(events_of(&"gathered").size(), 0, "pas instantané")
	await wait_frames(3)
	assert_eq(events_of(&"gathered").size(), 0, "pas encore")
	assert_true(await wait_until(func() -> bool: return events_of(&"gathered").size() == 1, 3.0), "terminé")
	assert_true(node.is_exhausted())


func test_duration_cancelled_when_player_walks_away() -> void:
	var node := make_gather(&"t_far", &"iron_vein", Vector3(1, 0, 0), &"", [], 0.4, 60.0)
	node.interact_server(player)
	await wait_frames(3)
	player.global_position = Vector3(30, 0, 0)
	await wait_seconds(0.6)   # attente négative : la durée de récolte (0,4 s) doit être largement écoulée
	assert_eq(events_of(&"gathered").size(), 0, "annulée : joueur éloigné")
	assert_false(node.is_exhausted(), "le point n'est pas épuisé par une récolte annulée")


func test_hint_target_shows_tool_requirement_when_not_interactive() -> void:
	var node := make_gather(&"t_pond_hint", &"goujon", Vector3(0, 0, -1.5), &"fishing_rod", [], 0.0, 0.0)
	var it := player.interactor
	it._process(0.0)
	assert_eq(it.get_target(), null, "non interactif : pas de cible")
	assert_eq(it.get_hint_target(), node, "mais c'est l'objet d'indice")
	var prompt := (load("res://ui/hud/interact_prompt.tscn") as PackedScene).instantiate()
	add_child(prompt)
	prompt.show_for(null, player)
	await wait_frames(2)
	assert_true(String(prompt.get_text()).begins_with("Il faut"), "indice affiché : « %s »" % prompt.get_text())
	assert_false(String(prompt.get_text()).contains("—"), "sans touche")
	give(&"canne_a_peche")
	equip(&"canne_a_peche")
	it._process(0.0)
	assert_eq(it.get_target(), node, "outil équipé : cible interactive")
	prompt.queue_free()