# Rôle : scénario (f) — refus du serveur : usage d'une carte livre fermé, usage d'une carte non possédée, interaction
# hors de portée. Rien n'est consommé, aucun événement n'est émis, aucun dialogue ne s'ouvre.
# Exécution : tests (session solo, vrais systèmes et vrai contenu de data/).
extends "res://tests/e2e/e2e_base.gd"


func test_usage_livre_ferme_refuse() -> void:
	if not await need("f1 : usage livre fermé", []):
		return
	assert_false(book.is_open)
	assert_eq(use_card(&"caillou"), &"closed", "livre fermé : carte refusée")
	assert_eq(book.count_of(&"caillou"), 10, "rien n'est consommé")
	assert_eq(events_of(&"card_used").size(), 0, "aucun événement card_used")
	# Fermé aussi pour une carte d'équipement : elle ne s'équipe pas.
	give(&"hache")
	assert_eq(use_card(&"hache"), &"closed", "équiper livre fermé : refusé")
	assert_null(player.equipment.get_weapon(), "rien d'équipé")


func test_carte_non_possedee_refusee() -> void:
	if not await need("f2 : carte non possédée", []):
		return
	open_book(true)   # le livre est ouvert : le refus vient bien de la carte absente, pas du livre fermé
	assert_eq(book.count_of(&"hache"), 0)
	assert_eq(book.uid_for_card(&"hache"), -1, "aucune pile pour une carte non possédée")
	assert_eq(use_card(&"hache"), &"missing", "carte non possédée : refusée")
	assert_eq(book.count_of(&"caillou"), 10)
	assert_eq(events_of(&"card_used").size(), 0)
	# Une pile épuisée ne se relance pas non plus.
	assert_true(book.remove_card(&"rocher", 3))
	assert_eq(use_card(&"rocher"), &"missing", "pile épuisée : refusée")


func test_interaction_hors_de_portee_refusee() -> void:
	if not await need("f3 : interaction hors de portée", []):
		return
	var far := npc_far(&"marius", 40.0)
	var talked_before := events_of(&"npc_talked").size()
	assert_false(player.interactor._server_interact(far.net_id), "PNJ à 40 m : interaction refusée")
	assert_eq(events_of(&"npc_talked").size(), talked_before, "aucun npc_talked")
	assert_eq(player.interactor.get_dialogue_npc_id(), &"", "aucune session de dialogue ouverte")
	# Un choix de dialogue sans session est refusé de même, et n'exécute aucune action.
	assert_false(player.interactor._server_dialogue_choice(far.net_id, &"start", 0), "choix hors dialogue refusé")
	assert_eq(book.count_of(&"canne_a_peche"), 0)
	assert_eq(Quests.get_state(player.peer_id, &"q_goujons"), &"none")
	# Le même PNJ, ramené à portée, est accepté : le refus venait bien de la distance.
	far.global_position = player.global_position + Vector3(0.0, 0.0, -1.5)
	assert_true(player.interactor._server_interact(far.net_id), "à 1,5 m : interaction acceptée")
	assert_eq(player.interactor.get_dialogue_npc_id(), far.net_id, "session de dialogue ouverte")
