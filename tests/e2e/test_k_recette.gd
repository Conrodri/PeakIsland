# Rôle : scénario (k), voie « recette » — chaque carte d'artisanat est obtenue à son établi (boulanger, cuisine, forge, tailleur
# de pierre) par la recette réelle, entrées et outil fournis ; le Jenny, lui, par une vente à un marchand.
# Exécution : tests (session solo ; stations = CraftStation et vendeurs posés par le test). En attente de l'artisanat (T13).
extends "res://tests/e2e/e2e_base.gd"


func test_cartes_fabriquees() -> void:
	Ledger.mark_route(Ledger.ROUTE_RECETTE)
	if not await need("k : recette", [SYS_CRAFT]):
		Ledger.expect_pending(Ledger.cards_of(Ledger.ROUTE_RECETTE), String(SYS_CRAFT))
		return
	var stations: Array = BENCH_STATIONS.duplicate()
	stations.append_array(shop_stations())   # le Jenny s'obtient par une vente
	for card_id: StringName in Ledger.cards_of(Ledger.ROUTE_RECETTE):
		await obtain_by_recipe(card_id, stations, "k : recette", Ledger.ROUTE_RECETTE)
