# Rôle : scénario (q), exemple de contenu ajouté sans code (T21, docs/GUIDE_CONTENU.md) — Noé (PNJ) lance la quête q_pinces par
# son vrai dialogue ; le crabe des grèves (monstre) lâche la Pince de crabe (carte libre, voie « butin ») ; trois pinces remises
# à Noé terminent la quête (12 Jennys). La scène du site (Anse aux Crabes, biome « lande ») est vérifiée par tests/sites.
# Exécution : tests (session solo ; monstre, PNJ, dialogue et quête réels de data/ ; IA du monstre coupée).
extends "res://tests/e2e/e2e_base.gd"

const SCENARIO := "q : anse aux crabes (T21)"
const StartQuestActionScript := preload("res://core/defs/actions/start_quest_action.gd")
const TakeCardActionScript := preload("res://core/defs/actions/take_card_action.gd")
const MAX_KILLS := 30   # pince à 70 % : trois pinces en 30 crabes, échec seulement si le butin est cassé


## Tue un crabe réel posé devant le joueur ; vrai si monster_killed a été émis.
func _kill_crab(dx: float) -> bool:
	var before := events_of(&"monster_killed").size()
	var m := await spawn_monster(&"crabe", ground_near(dx, -6.0))
	if m == null:
		return false
	if not strike(m, [&"melee"] as Array[StringName], &"body"):
		return false
	await wait_physics_frames(2)
	return events_of(&"monster_killed").size() > before


func test_crabes_pinces_et_quete_de_noe() -> void:
	Ledger.mark_route(Ledger.ROUTE_BUTIN)
	if not await need(SCENARIO, [SYS_MONSTERS]):
		Ledger.expect_pending([&"pince_de_crabe"] as Array[StringName], String(SYS_MONSTERS))
		return

	# Noé lance la quête par son dialogue (choix « Marché conclu. »).
	var starts := func(c: DialogueChoice) -> bool: return choice_has_action(c, StartQuestActionScript)
	assert_true(dialogue_pick(npc(&"noe"), starts), "Noé : quête acceptée")
	assert_eq(Quests.get_state(player.peer_id, &"q_pinces"), &"active", "q_pinces en cours")

	# Crabes : la pince tombe à 70 % (aucun tag exigé) ; on en tue jusqu'à en avoir trois.
	var kills := 0
	while book.count_of(&"pince_de_crabe") < 3 and kills < MAX_KILLS:
		assert_true(await _kill_crab(float(kills % 3) - 1.0), "crabe %d tué" % (kills + 1))
		kills += 1
	cover_if_present(&"pince_de_crabe", Ledger.ROUTE_BUTIN, SCENARIO)
	assert_eq(book.count_of(&"pince_de_crabe"), 3, "trois pinces en %d crabes" % kills)

	# Remise : HasCard(3) + quête active → TakeCard puis EmitEvent(delivered) → récompense de la quête.
	var jenny_before := book.count_of(&"jenny")
	var delivers := func(c: DialogueChoice) -> bool: return choice_has_action(c, TakeCardActionScript)
	assert_true(dialogue_pick(npc(&"noe"), delivers), "Noé : trois pinces remises")
	assert_eq(book.count_of(&"pince_de_crabe"), 0, "les pinces ont été prises")
	assert_eq(Quests.get_state(player.peer_id, &"q_pinces"), &"done", "q_pinces terminée")
	assert_eq(book.count_of(&"jenny"), jenny_before + 12, "12 Jennys de récompense")
