# Rôle : valide les PNJ, dialogues et quêtes de data/ (T10b) contre le catalogue docs/CARDS.md (§3.4, §5.2).
# Exécution : lanceur de tests headless (serveur hors-ligne). Charge les .tres directement (pas de Db).
extends TestCase

const Catalog := preload("res://tests/content_catalog.gd")

const NPC_DIR := "res://data/npcs"
const DIALOGUE_DIR := "res://data/dialogues"
const QUEST_DIR := "res://data/quests"
const VISUAL_FMT := "res://visuals/characters/npc_%s.tscn"
const REST_PRICE := 5

# Rôles de PNJ admis (CARDS §5.2). Les cartes du catalogue sont découvertes dans data/cards/ (T22).
const ROLES: Array[String] = ["tavernkeeper", "vendor", "cook", "villager", "adventurer", "smuggler"]

# CARDS §5.2 : id → rôle attendu, pour les PNJ du catalogue (un PNJ ajouté n'a pas à y figurer : les règles générales le couvrent).
const NPC_ROLES: Dictionary = {
	"gaspard": "tavernkeeper", "maelle": "tavernkeeper", "orso": "tavernkeeper", "honorine": "tavernkeeper",
	"basile": "vendor", "brunhilde": "vendor", "suzon": "cook",
	"lucette": "villager", "marius": "villager", "firmin": "villager", "perrine": "villager",
	"rolan": "adventurer", "ysee": "adventurer", "le_furet": "smuggler",
	"anselme": "adventurer", "noe": "villager",
}

# CARDS §5.2 / §5.5 : PNJ → magasin ouvert par son dialogue, pour les vendeurs du catalogue. Un autre PNJ peut ouvrir au plus un magasin existant.
const NPC_SHOPS: Dictionary = {
	"gaspard": "shop_taverne", "maelle": "shop_taverne", "orso": "shop_taverne",
	"honorine": "shop_hotel", "basile": "shop_marche", "brunhilde": "shop_forge",
	"suzon": "shop_port", "le_furet": "shop_contrebandier",
}

# CARDS §3.4 : valeurs attendues des quêtes du catalogue (une quête ajoutée n'a pas à y figurer). id → [hidden, auto_start, repeatable, objectifs [[event, filtres, count]], récompenses [[carte, n]]].
const QUESTS: Dictionary = {
	"qh_ble": [true, true, true, [["gathered", {"kind": "wheat"}, 1]], [["ble", 1]]],
	"qh_caillou": [true, true, true, [["gathered", {"kind": "pebbles"}, 1]], [["caillou", 3]]],
	"qh_goujon": [true, true, true, [["gathered", {"kind": "goujon"}, 1]], [["goujon", 1]]],
	"qh_carpe": [true, true, true, [["gathered", {"kind": "carpe_doree"}, 1]], [["carpe_doree", 1]]],
	"qh_herbe": [true, true, true, [["gathered", {"kind": "tall_grass"}, 1]], [["herbe_medicinale", 1]]],
	"qh_minerai": [true, true, true, [["gathered", {"kind": "iron_vein"}, 1]], [["minerai_de_fer", 1]]],
	"qh_champignon": [true, true, true, [["gathered", {"kind": "moon_mushroom"}, 1]], [["champignon_lunaire", 1]]],
	"qh_buche": [true, true, true, [["gathered", {"kind": "wood"}, 1]], [["buche", 1]]],
	"qh_tresor": [true, true, false, [["card_used", {"card_id": "carte_au_tresor", "area": "vieux_chene"}, 1]],
		[["ceinture_de_contrebandier", 1], ["jenny", 60]]],
	"qh_chope": [true, true, false, [["npc_talked", {"npc_id": "gaspard"}, 1], ["npc_talked", {"npc_id": "maelle"}, 1],
		["npc_talked", {"npc_id": "orso"}, 1]], [["chope_du_voyageur", 1]]],
	"q_meule": [false, false, false, [["delivered", {"card_id": "ble", "npc_id": "lucette"}, 1]], [["meule", 1]]],
	"q_goujons": [false, false, false, [["gathered", {"kind": "goujon"}, 5]], [["canne_a_peche_v2", 1]]],
	"q_loups": [false, false, false, [["monster_killed", {"monster_id": "loup"}, 3]], [["bottes_de_marche", 1], ["jenny", 15]]],
	"q_courrier": [false, false, false, [["delivered", {"card_id": "lettre_scellee", "npc_id": "orso"}, 1]],
		[["jenny", 40], ["torche", 2]]],
	"q_cyclope": [false, false, false, [["monster_killed", {"monster_id": "cyclope"}, 1]], [["jenny", 80]]],
	"q_pantin": [false, false, false, [["monster_hit", {"monster_id": "pantin"}, 3]], [["jenny", 10]]],
	"q_pinces": [false, false, false, [["delivered", {"card_id": "pince_de_crabe", "npc_id": "noe"}, 1]], [["jenny", 12]]],
}

# Quêtes de PNJ du catalogue (le flux général est vérifié pour toutes les quêtes) : quête → [PNJ qui la donne, carte donnée au départ (ou ""), PNJ qui reçoit la remise (ou ""), carte remise, nombre].
const NPC_QUESTS: Dictionary = {
	"q_meule": ["lucette", "", "lucette", "ble", 3],
	"q_goujons": ["marius", "canne_a_peche", "", "", 0],
	"q_loups": ["rolan", "", "", "", 0],
	"q_courrier": ["gaspard", "lettre_scellee", "orso", "lettre_scellee", 1],
	"q_cyclope": ["ysee", "", "", "", 0],
	"q_pantin": ["anselme", "", "", "", 0],
	"q_pinces": ["noe", "", "noe", "pince_de_crabe", 3],
}


# --- Chargement ---------------------------------------------------------------------------------

func _load_dir(dir_path: String) -> Dictionary:
	var out: Dictionary = {}
	var ids := Catalog.ids_at(dir_path)
	assert_false(ids.is_empty(), "dossier lisible et non vide : " + dir_path)
	for id: StringName in ids:
		var fname := "%s.tres" % id
		var res := load(dir_path.path_join(fname))
		assert_not_null(res, "chargement de %s/%s" % [dir_path, fname])
		if res != null:
			out[String(id)] = res
	return out


func _npcs() -> Dictionary:
	return _load_dir(NPC_DIR)


func _dialogues() -> Dictionary:
	return _load_dir(DIALOGUE_DIR)


func _quests() -> Dictionary:
	return _load_dir(QUEST_DIR)


func _all_choices(d: DialogueDef) -> Array[DialogueChoice]:
	var out: Array[DialogueChoice] = []
	for n: DialogueNode in d.nodes:
		for c: DialogueChoice in n.choices:
			out.append(c)
	return out


func _has_quest_state(c: DialogueChoice, quest_id: String, state: String) -> bool:
	for cond: Condition in c.conditions:
		if cond is QuestStateCondition and not cond.negate:
			var qs := cond as QuestStateCondition
			if str(qs.quest_id) == quest_id and str(qs.state) == state:
				return true
	return false


func _has_card_cond(c: DialogueChoice, card_id: String, count: int, negate: bool) -> bool:
	for cond: Condition in c.conditions:
		if cond is HasCardCondition and cond.negate == negate:
			var hc := cond as HasCardCondition
			if str(hc.card_id) == card_id and hc.count == count:
				return true
	return false


func _actions_of(c: DialogueChoice, script_class: String) -> Array[Action]:
	var out: Array[Action] = []
	for a: Action in c.actions:
		if a != null and a.get_script() != null and (a.get_script() as Script).get_global_name() == script_class:
			out.append(a)
	return out


# --- Tests --------------------------------------------------------------------------------------

func test_every_file_loads_with_id_equal_to_file_name() -> void:
	var sets: Array[Array] = [[_npcs(), "NPCDef"], [_dialogues(), "DialogueDef"], [_quests(), "QuestDef"]]
	for s: Array in sets:
		var defs: Dictionary = s[0]
		assert_true(defs.size() >= 16, "au moins les 16 définitions du catalogue : %s (%d)" % [s[1], defs.size()])
		for file_id: String in defs:
			var res: Resource = defs[file_id]
			assert_eq((res.get_script() as Script).get_global_name(), StringName(s[1]), "type de " + file_id)
			assert_eq(str(res.get("id")), file_id, "id de " + file_id)


func test_npcs_match_catalogue_and_cover_six_roles() -> void:
	var npcs := _npcs()
	var dialogues := _dialogues()
	var roles: Dictionary = {}
	var tints: Dictionary = {}
	for npc_id: String in NPC_ROLES:
		assert_true(npcs.has(npc_id), "PNJ du catalogue présent : " + npc_id)
		if npcs.has(npc_id):
			assert_eq(str((npcs[npc_id] as NPCDef).role), NPC_ROLES[npc_id], "rôle de " + npc_id)
	assert_eq(npcs.size(), dialogues.size(), "un dialogue par PNJ")
	for npc_id: String in npcs:
		var npc: NPCDef = npcs[npc_id]
		var role := str(npc.role)
		assert_true(role in ROLES, "rôle connu de %s : %s" % [npc_id, role])
		assert_false(npc.display_name.is_empty(), "nom affiché de " + npc_id)
		assert_true(dialogues.has(str(npc.dialogue_id)), "dialogue de %s : %s" % [npc_id, npc.dialogue_id])
		assert_not_null(npc.visual, "visuel de " + npc_id)
		if npc.visual != null:
			assert_eq(npc.visual.resource_path, VISUAL_FMT % role, "visuel selon le rôle : " + npc_id)
		assert_false(tints.has(npc.tint), "teinte propre à %s" % npc_id)
		tints[npc.tint] = true
		roles[role] = true
	assert_eq(roles.size(), 6, "les 6 rôles sont couverts")


func test_every_quest_is_well_formed() -> void:
	for quest_id: String in _quests():
		var q: QuestDef = _quests()[quest_id]
		assert_false(q.title.is_empty(), "titre de " + quest_id)
		assert_true(q.objectives.size() >= 1, "au moins un objectif : " + quest_id)
		for o: QuestObjective in q.objectives:
			assert_true(o.count >= 1, "compteur d'un objectif de " + quest_id)
		for r: Action in q.rewards:
			assert_true(r is GiveCardAction, "récompense GiveCardAction de " + quest_id)


## Une quête qui ne démarre pas toute seule doit être proposée par un dialogue : sinon personne ne peut la lancer.
func test_every_manual_quest_is_offered_by_a_dialogue() -> void:
	var offered: Dictionary = {}
	for d: DialogueDef in _dialogues().values():
		for c: DialogueChoice in _all_choices(d):
			for a: Action in _actions_of(c, "StartQuestAction"):
				offered[str((a as StartQuestAction).quest_id)] = true
	for quest_id: String in _quests():
		var q: QuestDef = _quests()[quest_id]
		if not q.auto_start:
			assert_true(offered.has(quest_id), "la quête « %s » (auto_start faux) n'est démarrée par aucun dialogue : ajoute un choix avec StartQuestAction chez le PNJ qui la donne" % quest_id)


func test_quests_match_catalogue() -> void:
	var quests := _quests()
	for quest_id: String in QUESTS:
		assert_true(quests.has(quest_id), "quête présente : " + quest_id)
		if not quests.has(quest_id):
			continue
		var q: QuestDef = quests[quest_id]
		var spec: Array = QUESTS[quest_id]
		assert_eq(q.hidden, spec[0], "hidden de " + quest_id)
		assert_eq(q.auto_start, spec[1], "auto_start de " + quest_id)
		assert_eq(q.repeatable, spec[2], "repeatable de " + quest_id)
		assert_false(q.title.is_empty(), "titre de " + quest_id)
		var objs: Array = spec[3]
		assert_eq(q.objectives.size(), objs.size(), "objectifs de " + quest_id)
		for i: int in range(mini(objs.size(), q.objectives.size())):
			var o: QuestObjective = q.objectives[i]
			var expected: Array = objs[i]
			assert_eq(str(o.event), expected[0], "événement %s[%d]" % [quest_id, i])
			_assert_filters(o.filters, expected[1], "%s[%d]" % [quest_id, i])
			assert_eq(o.count, expected[2], "compteur %s[%d]" % [quest_id, i])
		var rewards: Array = spec[4]
		assert_eq(q.rewards.size(), rewards.size(), "récompenses de " + quest_id)
		for i: int in range(mini(rewards.size(), q.rewards.size())):
			var r := q.rewards[i] as GiveCardAction
			assert_not_null(r, "récompense GiveCardAction %s[%d]" % [quest_id, i])
			if r != null:
				assert_eq(str(r.card_id), rewards[i][0], "carte de récompense %s[%d]" % [quest_id, i])
				assert_eq(r.count, rewards[i][1], "nombre de récompense %s[%d]" % [quest_id, i])


func _assert_filters(actual: Dictionary, expected: Dictionary, ctx: String) -> void:
	assert_eq(actual.size(), expected.size(), "nombre de filtres " + ctx)
	for k: String in expected:
		assert_true(actual.has(k), "filtre %s présent : %s" % [k, ctx])
		if actual.has(k):
			assert_eq(typeof(actual[k]), TYPE_STRING_NAME, "filtre %s en StringName : %s" % [k, ctx])
			assert_eq(str(actual[k]), expected[k], "filtre %s : %s" % [k, ctx])


func test_dialogue_graph_is_sound() -> void:
	for did: String in _dialogues():
		var d: DialogueDef = _dialogues()[did]
		var ids: Dictionary = {}
		for n: DialogueNode in d.nodes:
			assert_not_null(n, "nœud non nul dans " + did)
			assert_false(ids.has(n.id), "nœud unique %s/%s" % [did, n.id])
			assert_false(n.text.is_empty(), "texte du nœud %s/%s" % [did, n.id])
			ids[n.id] = n
		assert_true(ids.has(d.start), "nœud de départ %s/%s" % [did, d.start])
		for n: DialogueNode in d.nodes:
			for c: DialogueChoice in n.choices:
				assert_false(c.text.is_empty(), "texte de choix dans %s/%s" % [did, n.id])
				assert_true(c.next == &"" or ids.has(c.next), "next %s/%s → %s" % [did, n.id, c.next])
				for cond: Condition in c.conditions:
					assert_not_null(cond, "condition non nulle dans %s/%s" % [did, n.id])
				for a: Action in c.actions:
					assert_not_null(a, "action non nulle dans %s/%s" % [did, n.id])
		# Chaque nœud doit mener à une sortie par des choix sans condition (jamais bloqué).
		for n: DialogueNode in d.nodes:
			assert_true(_reaches_exit(n, ids), "sortie accessible depuis %s/%s" % [did, n.id])


func _reaches_exit(start: DialogueNode, ids: Dictionary) -> bool:
	var seen: Dictionary = {}
	var stack: Array[DialogueNode] = [start]
	while not stack.is_empty():
		var n: DialogueNode = stack.pop_back()
		if seen.has(n.id):
			continue
		seen[n.id] = true
		if n.choices.is_empty():
			return true     # bouton « Fermer »
		for c: DialogueChoice in n.choices:
			if not c.conditions.is_empty():
				continue
			if c.next == &"":
				return true
			if ids.has(c.next):
				stack.append(ids[c.next])
	return false


func test_every_tavernkeeper_offers_paid_rest() -> void:
	var npcs := _npcs()
	var dialogues := _dialogues()
	var count := 0
	for npc_id: String in npcs:
		var npc: NPCDef = npcs[npc_id]
		if npc.role != &"tavernkeeper":
			continue
		count += 1
		var d: DialogueDef = dialogues.get(str(npc.dialogue_id))
		assert_not_null(d, "dialogue du tavernier " + npc_id)
		if d == null:
			continue
		var found := false
		for c: DialogueChoice in _all_choices(d):
			if c.actions.size() != 2 or not (c.actions[1] is RestAction):
				continue
			var take := c.actions[0] as TakeCardAction
			if take != null and take.card_id == &"jenny" and take.count == REST_PRICE \
					and _has_card_cond(c, "jenny", REST_PRICE, false):
				found = true
		assert_true(found, "repos payant (HasCard jenny %d → TakeCard puis Rest) chez %s" % [REST_PRICE, npc_id])
	assert_true(count >= 4, "au moins les 4 taverniers du catalogue (%d)" % count)


func test_shops_are_opened_by_the_right_npcs() -> void:
	var dialogues := _dialogues()
	for did: String in dialogues:
		var stations: Array[String] = []
		for c: DialogueChoice in _all_choices(dialogues[did]):
			for a: Action in _actions_of(c, "OpenTradeAction"):
				stations.append(str((a as OpenTradeAction).station_id))
		if NPC_SHOPS.has(did):
			assert_eq(stations.size(), 1, "un seul magasin chez " + did)
			if stations.size() == 1:
				assert_eq(stations[0], NPC_SHOPS[did], "magasin de " + did)
		else:
			assert_true(stations.size() <= 1, "au plus un magasin chez " + did)
			for st: String in stations:
				assert_true(StringName(st) in _shop_stations(), "magasin « %s » de %s : aucune recette de data/recipes/ n'y est liée" % [st, did])


func _shop_stations() -> Array[StringName]:
	var out: Array[StringName] = []
	for r: Variant in _load_dir("res://data/recipes").values():
		if r is RecipeDef and not out.has((r as RecipeDef).station):
			out.append((r as RecipeDef).station)
	return out


func test_every_card_id_is_in_catalogue() -> void:
	var card_ids: Array[String] = []
	for id: StringName in _load_dir("res://data/cards"):
		card_ids.append(str(id))
	var cited: Array[String] = []
	for d: DialogueDef in _dialogues().values():
		for c: DialogueChoice in _all_choices(d):
			for cond: Condition in c.conditions:
				if cond is HasCardCondition:
					cited.append(str((cond as HasCardCondition).card_id))
			for a: Action in c.actions:
				cited.append_array(_cards_of_action(a))
	for q: QuestDef in _quests().values():
		for a: Action in q.rewards:
			cited.append_array(_cards_of_action(a))
		for o: QuestObjective in q.objectives:
			if o.filters.has("card_id"):
				cited.append(str(o.filters["card_id"]))
	assert_true(cited.size() > 20, "cartes citées : %d" % cited.size())
	for card_id: String in cited:
		assert_true(card_id in card_ids, "carte du catalogue : " + card_id)


func _cards_of_action(a: Action) -> Array[String]:
	var out: Array[String] = []
	if a is GiveCardAction:
		out.append(str((a as GiveCardAction).card_id))
	elif a is TakeCardAction:
		out.append(str((a as TakeCardAction).card_id))
	elif a is EmitEventAction and (a as EmitEventAction).payload.has("card_id"):
		out.append(str((a as EmitEventAction).payload["card_id"]))
	return out


func test_quest_references_exist() -> void:
	var quests := _quests()
	for did: String in _dialogues():
		for c: DialogueChoice in _all_choices(_dialogues()[did]):
			for cond: Condition in c.conditions:
				if cond is QuestStateCondition:
					var qs := cond as QuestStateCondition
					assert_true(quests.has(str(qs.quest_id)), "quête citée %s dans %s" % [qs.quest_id, did])
					assert_true(str(qs.state) in ["none", "active", "done"], "état %s dans %s" % [qs.state, did])
			for a: Action in _actions_of(c, "StartQuestAction"):
				var sq := a as StartQuestAction
				assert_true(quests.has(str(sq.quest_id)), "quête démarrée %s dans %s" % [sq.quest_id, did])
				assert_false((quests.get(str(sq.quest_id), QuestDef.new()) as QuestDef).hidden, "quête démarrée visible : " + did)


func test_npc_quests_are_given_followed_and_delivered() -> void:
	var dialogues := _dialogues()
	for quest_id: String in NPC_QUESTS:
		var spec: Array = NPC_QUESTS[quest_id]
		var giver: DialogueDef = dialogues.get(spec[0])
		assert_not_null(giver, "dialogue du donneur de " + quest_id)
		if giver == null:
			continue
		# Le dialogue suit l'état de la quête.
		for state: String in ["none", "active", "done"]:
			var has_branch := false
			for c: DialogueChoice in _all_choices(giver):
				has_branch = has_branch or _has_quest_state(c, quest_id, state)
			assert_true(has_branch, "branche %s de %s chez %s" % [state, quest_id, spec[0]])
		# Départ (et don éventuel) protégé par QuestStateCondition none sur le même choix.
		var starts := 0
		for c: DialogueChoice in _all_choices(giver):
			for a: Action in _actions_of(c, "StartQuestAction"):
				if str((a as StartQuestAction).quest_id) != quest_id:
					continue
				starts += 1
				assert_true(_has_quest_state(c, quest_id, "none"), "départ de %s protégé" % quest_id)
				var gives := _actions_of(c, "GiveCardAction")
				if spec[1] == "":
					assert_true(gives.is_empty(), "aucun don au départ de " + quest_id)
				else:
					assert_eq(gives.size(), 1, "don au départ de " + quest_id)
					if gives.size() == 1:
						assert_eq(str((gives[0] as GiveCardAction).card_id), spec[1], "carte donnée par " + spec[0])
		assert_eq(starts, 1, "un seul choix démarre " + quest_id)
		if spec[2] == "":
			continue
		# Remise : HasCard + quête active → TakeCard puis EmitEvent(delivered) au filtre de l'objectif.
		var receiver: DialogueDef = dialogues.get(spec[2])
		var delivered := false
		for c: DialogueChoice in _all_choices(receiver):
			var emits := _actions_of(c, "EmitEventAction")
			if emits.is_empty():
				continue
			var e := emits[0] as EmitEventAction
			if e.event != &"delivered" or str(e.payload.get("card_id", "")) != spec[3]:
				continue
			delivered = true
			assert_eq(str(e.payload.get("npc_id", "")), spec[2], "npc_id de la remise de " + quest_id)
			assert_true(_has_card_cond(c, spec[3], spec[4], false), "remise conditionnée par HasCard : " + quest_id)
			assert_true(_has_quest_state(c, quest_id, "active"), "remise seulement en cours : " + quest_id)
			assert_eq(c.actions.size(), 2, "TakeCard puis EmitEvent : " + quest_id)
			var take := c.actions[0] as TakeCardAction
			assert_not_null(take, "TakeCardAction en premier : " + quest_id)
			if take != null:
				assert_eq(str(take.card_id), spec[3], "carte prise : " + quest_id)
				assert_eq(take.count, spec[4], "nombre pris : " + quest_id)
		assert_true(delivered, "remise de %s chez %s" % [quest_id, spec[2]])


func test_gifts_only_at_quest_start() -> void:
	# Toute GiveCardAction d'un dialogue est un don de départ de quête, donc jamais donnée deux fois.
	for did: String in _dialogues():
		for c: DialogueChoice in _all_choices(_dialogues()[did]):
			if _actions_of(c, "GiveCardAction").is_empty():
				continue
			var starts := _actions_of(c, "StartQuestAction")
			assert_eq(starts.size(), 1, "don accompagné d'un départ de quête dans " + did)
			if starts.size() == 1:
				var quest_id := str((starts[0] as StartQuestAction).quest_id)
				assert_true(_has_quest_state(c, quest_id, "none"), "don protégé par QuestStateCondition none dans " + did)


# --- Tuteur de Blémont (Anselme) -------------------------------------------------------------------------------

## Sujets que le tuteur doit couvrir : nœud → fragments attendus dans son texte (minuscules).
const TUTOR_TOPICS: Dictionary = {
	"but": ["vingt pages", "complet"],
	"livre": ["{key:book_toggle}", "{key:book_browse}"],
	"cartes": ["jenny", "{key:interact}"],
	"cartes_usage": ["{key:card_slot_1}", "{key:card_use}"],
	"combat": ["{key:attack}", "{key:target_next}"],
	"mort": ["cimetière", "taverne", "aucune carte"],
	"pantin_offer": ["pantin", "{key:book_toggle}", "{key:card_slot_1}"],
}


func test_tutor_explains_every_topic_and_every_node_is_reachable() -> void:
	var d: DialogueDef = _dialogues().get("anselme")
	assert_not_null(d, "dialogue du tuteur")
	if d == null:
		return
	var by_id: Dictionary = {}
	for n: DialogueNode in d.nodes:
		by_id[str(n.id)] = n
	for node_id: String in TUTOR_TOPICS:
		assert_true(by_id.has(node_id), "sujet %s" % node_id)
		if not by_id.has(node_id):
			continue
		var text := (by_id[node_id] as DialogueNode).text.to_lower()
		for frag: String in TUTOR_TOPICS[node_id]:
			assert_true(text.contains(frag), "%s parle de « %s »" % [node_id, frag])
	# Aucun nœud mort : tout nœud est atteignable depuis le départ (choix conditionnels compris).
	var seen: Dictionary = {str(d.start): true}
	var stack: Array[String] = [str(d.start)]
	while not stack.is_empty():
		var n: DialogueNode = by_id.get(stack.pop_back())
		if n == null:
			continue
		for c: DialogueChoice in n.choices:
			if c.next != &"" and not seen.has(str(c.next)):
				seen[str(c.next)] = true
				stack.append(str(c.next))
	for node_id: String in by_id:
		assert_true(seen.has(node_id), "nœud %s atteignable depuis le départ" % node_id)


func test_every_key_token_names_an_input_action_and_is_replaced() -> void:
	var tokens := 0
	for did: String in _dialogues():
		var d: DialogueDef = _dialogues()[did]
		for n: DialogueNode in d.nodes:
			var texts: Array[String] = [n.text]
			for c: DialogueChoice in n.choices:
				texts.append(c.text)
			for t: String in texts:
				for action: StringName in Settings.key_token_actions(t):
					tokens += 1
					assert_true(InputMap.has_action(action), "%s/%s : action %s" % [did, n.id, action])
				assert_false(Settings.format_keys(t).contains("{key:"), "%s/%s : jeton remplacé" % [did, n.id])
	assert_true(tokens >= 10, "le tuteur nomme les touches par jetons (%d)" % tokens)
