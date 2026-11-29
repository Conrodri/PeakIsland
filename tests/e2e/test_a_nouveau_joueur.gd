# Rôle : scénario (a) — un nouveau joueur reçoit la dotation de départ (caillou ×10, rocher ×3, jenny ×20), a le livre
# fermé et tous ses PV ; un caillou lancé retire un exemplaire de la pile.
# Exécution : tests (session solo, vrais systèmes et vrai contenu de data/).
extends "res://tests/e2e/e2e_base.gd"


func test_nouveau_joueur() -> void:
	if not await need("a : nouveau joueur", []):
		return
	assert_eq(book.count_of(&"caillou"), 10, "caillou ×10")
	assert_eq(book.count_of(&"rocher"), 3, "rocher ×3")
	assert_eq(book.count_of(&"jenny"), 20, "jenny ×20")
	assert_false(book.is_open, "livre fermé au départ")
	assert_true(player.health.max_hp > 0.0, "PV max positifs")
	assert_eq(player.health.hp, player.health.max_hp, "PV pleins")
	assert_false(player.health.is_dead())
	# Dotation = exactement ce que dit le monde, rien de plus.
	var expected: Dictionary = {}
	for ca: CardAmount in Db.world().starting_cards:
		expected[ca.card_id] = ca.count
	assert_eq(snapshot_cards(), expected, "le livre contient exactement WorldDef.starting_cards")

	# Un caillou lancé (livre ouvert) retire un exemplaire de la pile et part en projectile.
	open_book(true)
	assert_eq(use_card(&"caillou"), &"", "lancer d'un caillou accepté")
	assert_eq(book.count_of(&"caillou"), 9, "un exemplaire retiré de la pile")
	assert_eq(book.count_of(&"rocher"), 3, "les autres piles sont intactes")
	await wait_projectiles()
