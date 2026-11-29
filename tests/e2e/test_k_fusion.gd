# Rôle : scénario (k), voie « fusion » — l'Amulette du cyclope (autel, de nuit), la Boule de feu (autel) et le Festin royal
# (cuisine) sont obtenus par leur fusion de trois cartes réelle.
# Exécution : tests (session solo ; autel et cuisine posés par le test). En attente de l'artisanat (T13).
extends "res://tests/e2e/e2e_base.gd"


func test_cartes_fusionnees() -> void:
	Ledger.mark_route(Ledger.ROUTE_FUSION)
	if not await need("k : fusion", [SYS_CRAFT]):
		Ledger.expect_pending(Ledger.cards_of(Ledger.ROUTE_FUSION), String(SYS_CRAFT))
		return
	var stations: Array = [&"fusion_altar", &"kitchen"]
	for card_id: StringName in Ledger.cards_of(Ledger.ROUTE_FUSION):
		var recipe := find_recipe_for(card_id, stations)
		if recipe != null:
			assert_eq(recipe.inputs.size(), 3, "« %s » : une fusion de trois cartes" % card_id)
		await obtain_by_recipe(card_id, stations, "k : fusion", Ledger.ROUTE_FUSION)
