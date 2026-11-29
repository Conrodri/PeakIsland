# Rôle : scénario (i) — Carte au trésor : refusée (non consommée) hors du Vieux Chêne ; au Vieux Chêne → Ceinture de
# contrebandier + 60 Jenny ; une seconde carte y est refusée (quête cachée qh_tresor terminée).
# Exécution : tests (session solo, vrais systèmes et vrai contenu de data/). Le Vieux Chêne est une zone nommée (AreaTag)
# posée par le test, comme le ferait une scène de site.
extends "res://tests/e2e/e2e_base.gd"


func test_carte_au_tresor() -> void:
	if not await need("i : carte au trésor", []):
		return
	give(&"carte_au_tresor", 2)
	assert_eq(book.count_of(&"carte_au_tresor"), 2)
	open_book(true)
	var jenny_before := book.count_of(&"jenny")

	# Hors du Vieux Chêne : refusée, rien n'est consommé, rien ne se passe.
	assert_eq(world.area_at(player.global_position), &"", "le joueur n'est dans aucune zone nommée")
	assert_eq(use_card(&"carte_au_tresor"), &"conditions", "hors du Vieux Chêne : refusée")
	assert_eq(book.count_of(&"carte_au_tresor"), 2, "non consommée")
	assert_eq(events_of(&"card_used").size(), 0, "aucun card_used")
	assert_eq(book.count_of(&"ceinture_de_contrebandier"), 0)

	# Au Vieux Chêne : la quête cachée donne la ceinture et 60 Jenny.
	place_area(&"vieux_chene", player.global_position, 6.0)
	assert_eq(world.area_at(player.global_position), &"vieux_chene")
	assert_eq(Game.get_context(player.peer_id)["area"], &"vieux_chene", "le contexte serveur voit la zone")
	assert_eq(use_card(&"carte_au_tresor"), &"", "au Vieux Chêne : acceptée")
	assert_eq(book.count_of(&"carte_au_tresor"), 1, "une carte consommée")
	assert_eq(book.count_of(&"ceinture_de_contrebandier"), 1, "ceinture obtenue")
	assert_eq(book.count_of(&"jenny"), jenny_before + 60, "60 Jenny")
	assert_eq(Quests.get_state(player.peer_id, &"qh_tresor"), &"done", "quête cachée terminée")
	var used := events_of(&"card_used")
	assert_eq(used.size(), 1)
	if used.size() == 1:
		assert_eq(used[0]["card_id"], &"carte_au_tresor")

	# Une seconde carte y est refusée : le trésor est déjà trouvé. Elle reste dans le livre.
	assert_eq(use_card(&"carte_au_tresor"), &"conditions", "seconde carte refusée")
	assert_eq(book.count_of(&"carte_au_tresor"), 1, "non consommée")
	assert_eq(book.count_of(&"ceinture_de_contrebandier"), 1, "pas de seconde ceinture")
	assert_eq(book.count_of(&"jenny"), jenny_before + 60, "pas de seconds Jenny")
