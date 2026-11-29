# Rôle : scénario (d) — quête des 5 goujons : le dialogue de Marius donne la quête et la canne, 5 pêches avec la canne
# équipée (sans canne équipée, rien), la Canne à pêche v2 est reçue, la quête est terminée.
# Exécution : tests (session solo ; Marius = vrai PNJ et vrai dialogue ; point de pêche posé par le test d'après CARDS §5.4,
# durée réduite à 0,3 s pour tenir les 20 s). En attente de la récolte (T13).
extends "res://tests/e2e/e2e_base.gd"

const StartQuestActionScript := preload("res://core/defs/actions/start_quest_action.gd")


func test_quete_des_cinq_goujons() -> void:
	if not await need("d : quête des 5 goujons", [SYS_GATHER]):
		return
	var marius := npc(&"marius")
	assert_eq(Quests.get_state(player.peer_id, &"q_goujons"), &"none", "quête non commencée")
	assert_eq(book.count_of(&"canne_a_peche"), 0)

	# Le dialogue réel donne la quête et la canne.
	assert_true(dialogue_pick(marius, func(c: DialogueChoice) -> bool: return choice_has_action(c, StartQuestActionScript)), "quête acceptée")
	assert_eq(Quests.get_state(player.peer_id, &"q_goujons"), &"active", "quête active")
	assert_eq(book.count_of(&"canne_a_peche"), 1, "canne à pêche donnée")

	# Sans la canne équipée : rien ne mord.
	var spot := spawn_gather(&"goujon", &"fishing_rod", 0.3, 0.0)
	assert_false(await gather(spot, 0.6), "canne non équipée : pas de pêche")
	assert_eq(book.count_of(&"goujon"), 0)

	# Canne équipée : cinq pêches, cinq goujons, puis la récompense.
	equip(&"canne_a_peche")
	for i in range(5):
		assert_true(await gather(spot), "pêche %d" % (i + 1))
		if i < 4:
			assert_eq(Quests.get_state(player.peer_id, &"q_goujons"), &"active", "encore active après %d pêches" % (i + 1))
			assert_eq(book.count_of(&"canne_a_peche_v2"), 0)
	assert_eq(book.count_of(&"goujon"), 5, "5 goujons (quête cachée qh_goujon)")
	assert_eq(book.count_of(&"canne_a_peche_v2"), 1, "Canne à pêche v2 reçue")
	assert_eq(Quests.get_state(player.peer_id, &"q_goujons"), &"done", "quête terminée")
