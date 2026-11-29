# Rôle : scénario (l) — économie : avec la dotation de départ (20 J), on achète la Faux (15 J), on vend du blé (1 J pièce),
# puis on achète la Hache (30 J) chez Basile.
# Exécution : tests (session solo ; Basile = vrai PNJ, recettes de magasin réelles de data/recipes/). En attente de
# l'artisanat (T13).
extends "res://tests/e2e/e2e_base.gd"


func test_faux_puis_ble_puis_hache() -> void:
	if not await need("l : économie", [SYS_CRAFT]):
		return
	var basile := npc(&"basile")
	assert_eq(book.count_of(&"jenny"), 20, "dotation de départ")

	# 1. La Faux (15 J) est à la portée de la dotation ; la Hache (30 J) ne l'est pas encore.
	var too_early := await craft(&"achat_shop_marche_hache", basile)
	assert_false(too_early["ok"], "hache trop chère avec 20 J")
	assert_eq(book.count_of(&"hache"), 0)
	assert_eq(book.count_of(&"jenny"), 20, "rien n'est débité sur un refus")
	var scythe := await craft(&"achat_shop_marche_faux", basile)
	assert_true(scythe["ok"], "achat de la Faux (raison %s)" % scythe["reason"])
	assert_eq(book.count_of(&"faux"), 1)
	assert_eq(book.count_of(&"jenny"), 5, "20 − 15")

	# 2. Du blé vendu à 1 J pièce : 25 blés (récoltés ailleurs : voir le scénario c) portent la bourse à 30 J.
	give(&"ble", 25)
	for i in range(25):
		var sale := await craft(&"vente_shop_marche_ble", basile)
		if not sale["ok"]:
			fail("vente %d refusée (raison %s)" % [i + 1, sale["reason"]])
			return
	assert_eq(book.count_of(&"ble"), 0, "25 blés vendus")
	assert_eq(book.count_of(&"jenny"), 30, "5 + 25")

	# 3. La Hache (30 J).
	var axe := await craft(&"achat_shop_marche_hache", basile)
	assert_true(axe["ok"], "achat de la Hache (raison %s)" % axe["reason"])
	assert_eq(book.count_of(&"hache"), 1)
	assert_eq(book.count_of(&"jenny"), 0, "30 − 30")
