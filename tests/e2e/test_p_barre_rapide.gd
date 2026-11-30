# Rôle : scénario (p) — barre rapide : un nouveau joueur a caillou et rocher en favoris 1 et 2 ; use_slot(0) lance un
# caillou ; la pile épuisée garde son favori ; un caillou ramassé est de nouveau lançable.
# Exécution : tests (session solo, vrais systèmes et vrai contenu de data/).
extends "res://tests/e2e/e2e_base.gd"


func test_barre_rapide() -> void:
	if not await need("p : barre rapide", []):
		return
	var fav := book.get_favorites()
	assert_eq(fav.size(), Book.QUICK_SLOTS, "neuf emplacements")
	assert_eq(fav[0], &"caillou", "favori 1 = caillou")
	assert_eq(fav[1], &"rocher", "favori 2 = rocher")
	assert_eq(fav[2], &"", "le Jenny (matériau) n'est pas un favori")

	# use_slot(0) lance un caillou (livre ouvert, visée de la caméra du joueur local).
	open_book(true)
	book.use_slot(0)
	assert_eq(results.size(), 1, "un résultat d'usage")
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	assert_eq(book.count_of(&"caillou"), 9, "une carte consommée")
	assert_eq(book.selected_slot, 0, "l'emplacement lancé est sélectionné")
	await wait_projectiles()

	# Pile épuisée : le favori est conservé, l'emplacement est seulement inutilisable.
	assert_true(book.remove_card(&"caillou", book.count_of(&"caillou")))
	assert_eq(book.count_of(&"caillou"), 0)
	assert_eq(book.get_favorites()[0], &"caillou", "favori conservé quand la pile est épuisée")
	book.use_slot(0)
	assert_false(results[-1]["ok"], "rien à lancer")
	assert_eq(results[-1]["reason"], &"missing")

	# Caillou ramassé : de nouveau lançable, sans rien reconfigurer.
	assert_true(await wait_cooldown(&"caillou"), "caillou rechargé")
	assert_eq(give(&"caillou", 1, &"pickup"), 1)
	assert_eq(book.get_favorites()[0], &"caillou", "toujours en favori")
	book.use_slot(0)
	assert_true(results[-1]["ok"], "relancé après le ramassage (raison %s)" % results[-1]["reason"])
	assert_eq(book.count_of(&"caillou"), 0)
	await wait_projectiles()
