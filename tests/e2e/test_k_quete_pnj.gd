# Rôle : scénario (k), voie « quête ou don de PNJ » — la Canne (Marius), la Lettre scellée (Gaspard) et la Meule (Lucette,
# 3 Blés remis) par les vrais dialogues ; les Bottes de marche (Rolan, 3 loups tués) ; la Canne v2 (Marius, 5 goujons pêchés).
# Exécution : tests (session solo ; PNJ réels et dialogues réels de data/dialogues/). Les dialogues sont actifs tout de suite ;
# les loups attendent les monstres (T12), la pêche attend la récolte (T13).
extends "res://tests/e2e/e2e_base.gd"

const SCENARIO := "k : quête de PNJ"
const StartQuestActionScript := preload("res://core/defs/actions/start_quest_action.gd")
const TakeCardActionScript := preload("res://core/defs/actions/take_card_action.gd")


func _starts_quest(c: DialogueChoice) -> bool:
	return choice_has_action(c, StartQuestActionScript)


func _delivers(c: DialogueChoice) -> bool:
	return choice_has_action(c, TakeCardActionScript)


func test_dialogues_canne_lettre_meule() -> void:
	Ledger.mark_route(Ledger.ROUTE_QUETE_PNJ)
	if not await need("k : quête de PNJ (dialogues)", []):
		return
	# Marius donne la canne en lançant la quête des goujons.
	assert_true(dialogue_pick(npc(&"marius"), _starts_quest), "Marius : quête acceptée")
	cover_if_present(&"canne_a_peche", Ledger.ROUTE_QUETE_PNJ, SCENARIO)
	# Gaspard donne la lettre en lançant la course.
	assert_true(dialogue_pick(npc(&"gaspard"), _starts_quest), "Gaspard : course acceptée")
	cover_if_present(&"lettre_scellee", Ledger.ROUTE_QUETE_PNJ, SCENARIO)
	# Lucette : quête, puis trois blés remis → la meule.
	assert_true(dialogue_pick(npc(&"lucette"), _starts_quest), "Lucette : quête acceptée")
	assert_eq(book.count_of(&"meule"), 0)
	give(&"ble", 3)
	assert_true(dialogue_pick(npc(&"lucette"), _delivers), "Lucette : trois blés remis")
	assert_eq(book.count_of(&"ble"), 0, "les blés ont été pris")
	assert_eq(Quests.get_state(player.peer_id, &"q_meule"), &"done")
	cover_if_present(&"meule", Ledger.ROUTE_QUETE_PNJ, SCENARIO)


func test_bottes_de_marche_trois_loups() -> void:
	Ledger.mark_route(Ledger.ROUTE_QUETE_PNJ)
	if not await need("k : quête de PNJ (loups)", [SYS_MONSTERS]):
		Ledger.expect_pending([&"bottes_de_marche"] as Array[StringName], String(SYS_MONSTERS))
		return
	assert_true(dialogue_pick(npc(&"rolan"), _starts_quest), "Rolan : quête acceptée")
	for i in range(3):
		assert_eq(book.count_of(&"bottes_de_marche"), 0, "pas de bottes avant le troisième loup")
		var wolf := await spawn_monster(&"loup", ground_near(float(i) - 1.0, -6.0))
		if wolf == null:
			return
		assert_true(strike(wolf, [&"melee"] as Array[StringName]), "loup %d tué" % (i + 1))
		await wait_physics_frames(2)
	assert_eq(Quests.get_state(player.peer_id, &"q_loups"), &"done")
	cover_if_present(&"bottes_de_marche", Ledger.ROUTE_QUETE_PNJ, SCENARIO)


func test_canne_v2_cinq_goujons() -> void:
	Ledger.mark_route(Ledger.ROUTE_QUETE_PNJ)
	if not await need("k : quête de PNJ (pêche)", [SYS_GATHER]):
		Ledger.expect_pending([&"canne_a_peche_v2"] as Array[StringName], String(SYS_GATHER))
		return
	assert_true(dialogue_pick(npc(&"marius"), _starts_quest), "Marius : quête acceptée")
	equip(&"canne_a_peche")
	var spot := spawn_gather(&"goujon", &"fishing_rod", 0.3, 0.0)
	for i in range(5):
		assert_true(await gather(spot), "pêche %d" % (i + 1))
	cover_if_present(&"canne_a_peche_v2", Ledger.ROUTE_QUETE_PNJ, SCENARIO)
