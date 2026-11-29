# Rôle : scénario (k), voie « achat » — chaque carte vendue en magasin est obtenue chez son vendeur, par la recette de magasin
# réelle (Jenny contre carte, ou troc de la Carpe dorée contre la Carte au trésor).
# Exécution : tests (session solo ; vendeurs = vrais PNJ posés par le test ; le Crafter valide l'achat). En attente de
# l'artisanat (T13). Alimente le registre de traçabilité vérifié par test_zz_bilan.gd.
extends "res://tests/e2e/e2e_base.gd"


func test_cartes_achetees() -> void:
	Ledger.mark_route(Ledger.ROUTE_ACHAT)
	if not await need("k : achat", [SYS_CRAFT]):
		Ledger.expect_pending(Ledger.cards_of(Ledger.ROUTE_ACHAT), String(SYS_CRAFT))
		return
	for card_id: StringName in Ledger.cards_of(Ledger.ROUTE_ACHAT):
		await obtain_by_recipe(card_id, shop_stations(), "k : achat", Ledger.ROUTE_ACHAT)
