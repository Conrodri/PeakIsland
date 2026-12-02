# Rôle : scénario (k), voie « quête cachée » — le Blé, le Goujon, l'Herbe médicinale, le Minerai de fer et la Bûche par leur récolte
# (quête cachée répétable qh_*, outil équipé si besoin) ; la Chope du voyageur par la tournée des trois taverniers (qh_chope).
# Exécution : tests (session solo ; PNJ réels, points de récolte posés par le test d'après CARDS §5.4 avec des durées réduites).
# La tournée des taverniers est active tout de suite ; les récoltes attendent la récolte (T13).
extends "res://tests/e2e/e2e_base.gd"

const SCENARIO := "k : quête cachée"

## kind, tag d'outil exigé, carte d'outil à équiper, durée de récolte (réduite), carte obtenue.
const HARVESTS: Array[Array] = [
	[&"wheat", &"", &"", 0.0, &"ble"],
	[&"goujon", &"fishing_rod", &"canne_a_peche", 0.3, &"goujon"],
	[&"tall_grass", &"scythe", &"faux", 0.0, &"herbe_medicinale"],
	[&"iron_vein", &"pickaxe", &"pioche", 0.3, &"minerai_de_fer"],
	[&"wood", &"axe", &"hache", 0.3, &"buche"],
]


func test_tournee_des_taverniers() -> void:
	Ledger.mark_route(Ledger.ROUTE_QUETE_CACHEE)
	if not await need("k : quête cachée (taverniers)", []):
		return
	assert_eq(book.count_of(&"chope_du_voyageur"), 0)
	var tavernkeepers: Array[StringName] = [&"gaspard", &"maelle", &"orso"]
	for i in range(tavernkeepers.size()):
		assert_eq(book.count_of(&"chope_du_voyageur"), 0, "pas de chope avant le troisième tavernier")
		assert_true(player.interactor._server_interact(npc(tavernkeepers[i]).net_id), "parler à %s" % tavernkeepers[i])
	cover_if_present(&"chope_du_voyageur", Ledger.ROUTE_QUETE_CACHEE, SCENARIO)
	assert_eq(Quests.get_state(player.peer_id, &"qh_chope"), &"done", "quête cachée terminée")


func test_recoltes() -> void:
	Ledger.mark_route(Ledger.ROUTE_QUETE_CACHEE)
	if not await need("k : quête cachée (récoltes)", [SYS_GATHER]):
		var pending_cards: Array[StringName] = [&"ble", &"goujon", &"herbe_medicinale", &"minerai_de_fer", &"buche"]
		Ledger.expect_pending(pending_cards, String(SYS_GATHER))
		return
	for h: Array in HARVESTS:
		var kind: StringName = h[0]
		var tool_tag: StringName = h[1]
		var tool_card: StringName = h[2]
		var duration: float = h[3]
		var card_id: StringName = h[4]
		if tool_card != &"":
			equip(tool_card)
		var node := spawn_gather(kind, tool_tag, duration, 60.0)
		assert_true(await gather(node), "récolte « %s »" % kind)
		cover_if_present(card_id, Ledger.ROUTE_QUETE_CACHEE, SCENARIO)
