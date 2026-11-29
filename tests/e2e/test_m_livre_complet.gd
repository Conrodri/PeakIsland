# Rôle : scénario (m) — livre complet : les 20 cartes numérotées détenues ensemble → progression 20 / 20 et
# `book_completed` émis une fois ; consommer ensuite une carte de page fait reculer le compteur sans réémettre l'événement ;
# une fusion prend le doublon et laisse la page remplie.
# Exécution : tests (session solo, vrais systèmes et vrai contenu de data/).
extends "res://tests/e2e/e2e_base.gd"


func test_vingt_pages_une_seule_victoire() -> void:
	if not await need("m1 : livre complet", []):
		return
	var pages := Db.numbered_cards()
	assert_eq(pages.size(), 20, "20 cartes numérotées dans le contenu")
	assert_eq(book.get_progress(), Vector2i(0, 20), "départ : aucune page remplie")
	for c: CardDef in pages:
		assert_eq(give(c.id), 1, "« %s » rangée" % c.id)
	assert_eq(book.get_progress(), Vector2i(20, 20), "progression 20 / 20")
	assert_true(book.completed, "livre marqué complet")
	var done := events_of(&"book_completed")
	assert_eq(done.size(), 1, "book_completed émis une fois")
	if done.size() == 1:
		assert_eq(done[0]["count"], 20)

	# Consommer une carte de page (la tarte, consommable) fait reculer le compteur, sans nouvel événement.
	open_book(true)
	assert_eq(use_card(&"tarte_du_pecheur"), &"", "tarte mangée")
	assert_eq(book.count_of(&"tarte_du_pecheur"), 0)
	assert_eq(book.get_progress(), Vector2i(19, 20), "la page vidée fait reculer la progression")
	assert_eq(events_of(&"book_completed").size(), 1, "pas de nouvel événement en reculant")
	assert_true(book.completed, "la victoire reste acquise")

	# La retrouver complète le livre de nouveau, sans réémettre l'événement.
	give(&"tarte_du_pecheur")
	assert_eq(book.get_progress(), Vector2i(20, 20))
	assert_eq(events_of(&"book_completed").size(), 1, "toujours un seul book_completed")


func test_le_doublon_est_pris_avant_la_page() -> void:
	if not await need("m2 : doublon consommé avant la page", []):
		return
	var tarte := Db.card(&"tarte_du_pecheur")
	give(&"tarte_du_pecheur", 2)
	assert_not_null(book.get_page(tarte.number), "la page de la tarte est remplie")
	assert_eq(book.count_of(&"tarte_du_pecheur"), 2)
	assert_eq(book.get_progress().x, 1)
	assert_true(book.remove_card(&"tarte_du_pecheur", 1), "retrait d'un exemplaire (comme une recette)")
	assert_eq(book.count_of(&"tarte_du_pecheur"), 1)
	assert_not_null(book.get_page(tarte.number), "le doublon est parti, la page reste remplie")
	assert_eq(book.get_progress().x, 1, "la progression n'a pas bougé")
	assert_true(book.get_page(tarte.number).in_page)


func test_la_fusion_prend_le_doublon() -> void:
	if not await need("m3 : fusion et doublon", [SYS_CRAFT]):
		return
	var tarte := Db.card(&"tarte_du_pecheur")
	var carpe := Db.card(&"carpe_doree")
	# Une tarte et une carpe en double : la fusion du Festin royal (pain + tarte + carpe) prend les doublons.
	give(&"pain")
	give(&"tarte_du_pecheur", 2)
	give(&"carpe_doree", 2)
	var pages_before := book.get_progress().x
	assert_eq(pages_before, 2, "tarte et carpe sont dans leur page")
	var r := await craft(&"fusion_festin_royal", bench(&"kitchen"))
	assert_true(r["ok"], "fusion du Festin royal acceptée (raison %s)" % r["reason"])
	assert_eq(book.count_of(&"festin_royal"), 1)
	assert_eq(book.count_of(&"tarte_du_pecheur"), 1, "un seul exemplaire pris")
	assert_eq(book.count_of(&"carpe_doree"), 1)
	assert_not_null(book.get_page(tarte.number), "la page de la tarte reste remplie")
	assert_not_null(book.get_page(carpe.number), "la page de la carpe reste remplie")
	assert_eq(book.get_progress().x, 3, "tarte, carpe, et la page du Festin royal en plus")
