# Rôle : tests du moteur de quêtes (ARCHI §6) — quêtes construites en code, joueur d'essai et contexte doublés.
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1).
extends TestCase

const Doubles := preload("res://tests/quests/quest_doubles.gd")
const PEER := 1

var _player: Player
var _ctx: Dictionary = {"night": false, "site": &"", "area": &""}


func before_each() -> void:
	Quests.forget(PEER)
	_player = Doubles.make_player(PEER)
	Quests._player_source = func(id: int) -> Player: return _player if id == PEER else null
	Quests._context_source = func(_id: int) -> Dictionary: return _ctx


func after_each() -> void:
	Quests._player_source = Callable()
	Quests._context_source = Callable()
	Quests.forget(PEER)
	_player.free()


# --- Aides ---------------------------------------------------------------------------------------

func _obj(event: StringName, filters: Dictionary = {}, count: int = 1, conditions: Array[Condition] = []) -> QuestObjective:
	var o := QuestObjective.new()
	o.text = "objectif %s" % event
	o.event = event
	o.filters = filters
	o.count = count
	o.conditions = conditions
	return o


func _quest(id: StringName, objectives: Array[QuestObjective], rewards: Array[Action] = [],
		hidden: bool = false, auto_start: bool = false, repeatable: bool = false) -> QuestDef:
	var q := QuestDef.new()
	q.id = id
	q.title = "Titre %s" % id
	q.description = "Description %s" % id
	q.hidden = hidden
	q.auto_start = auto_start
	q.repeatable = repeatable
	q.objectives = objectives
	q.rewards = rewards
	Db.register_test_def(q)
	return q


func _give(card_id: StringName, count: int = 1) -> GiveCardAction:
	var a := GiveCardAction.new()
	a.card_id = card_id
	a.count = count
	return a


func _emit(event: StringName, payload: Dictionary = {}) -> void:
	Events.emit_game(event, PEER, payload)


func _book() -> Doubles.FakeBook:
	return _player.book as Doubles.FakeBook


func _log_entry(quest_id: StringName) -> Dictionary:
	for e: Dictionary in Quests.get_local_log():
		if String(e["id"]) == String(quest_id):
			return e
	return {}


# --- Tests ---------------------------------------------------------------------------------------

func test_hidden_repeatable_three_events_three_rewards() -> void:
	_quest(&"test_q_wheat", [_obj(&"gathered", {"kind": &"test_wheat"})], [_give(&"test_ble")], true, true, true)
	var completed: Array[StringName] = []
	var cb := func(_p: int, qid: StringName) -> void: completed.append(qid)
	Quests.quest_completed.connect(cb)
	for i in range(3):
		_emit(&"gathered", {"kind": &"test_wheat", "node_id": &"n", "tool_card": &"", "tags": []})
	_emit(&"gathered", {"kind": &"test_goujon"})
	Quests.quest_completed.disconnect(cb)
	assert_eq(_book().count_of(&"test_ble"), 3, "3 événements → 3 récompenses")
	assert_eq(completed.size(), 3)
	assert_eq(Quests.get_state(PEER, &"test_q_wheat"), &"active", "répétable : reste active")
	assert_eq(Quests.get_progress(PEER, &"test_q_wheat"), [0] as Array[int], "répétable : compteur remis à zéro")


func test_filter_simple_value() -> void:
	_quest(&"test_q_card", [_obj(&"card_obtained", {"card_id": &"test_card"})])
	assert_true(Quests.start_quest(PEER, &"test_q_card"))
	_emit(&"card_obtained", {"card_id": &"test_other", "count": 1, "source": &""})
	assert_eq(Quests.get_state(PEER, &"test_q_card"), &"active", "autre carte : pas de progression")
	_emit(&"card_obtained", {"card_id": "test_card", "count": 1, "source": &""})   # String contre StringName
	assert_eq(Quests.get_state(PEER, &"test_q_card"), &"done")


func test_filter_array_contains() -> void:
	_quest(&"test_q_axe", [_obj(&"card_used", {"tags": &"test_axe"})])
	Quests.start_quest(PEER, &"test_q_axe")
	_emit(&"card_used", {"card_id": &"c", "tags": [&"test_sword"]})
	assert_eq(Quests.get_progress(PEER, &"test_q_axe"), [0] as Array[int], "tableau sans la valeur")
	_emit(&"card_used", {"card_id": &"c", "tags": [&"test_sword", &"test_axe"]})
	assert_eq(Quests.get_state(PEER, &"test_q_axe"), &"done", "tableau contenant la valeur")


func test_filter_on_context_night_area() -> void:
	_quest(&"test_q_oak", [_obj(&"card_used", {"card_id": &"test_map", "night": true, "area": &"test_oak"})])
	Quests.start_quest(PEER, &"test_q_oak")
	var used := {"card_id": &"test_map", "tags": [], "target_kind": &"", "target_id": &"", "zone": &""}
	_ctx = {"night": false, "site": &"", "area": &"test_oak"}
	_emit(&"card_used", used)
	assert_eq(Quests.get_progress(PEER, &"test_q_oak"), [0] as Array[int], "de jour : refusé")
	_ctx = {"night": true, "site": &"", "area": &"test_elsewhere"}
	_emit(&"card_used", used)
	assert_eq(Quests.get_progress(PEER, &"test_q_oak"), [0] as Array[int], "mauvaise zone : refusé")
	_ctx = {"night": true, "site": &"", "area": &"test_oak"}
	var overriding := used.duplicate()
	overriding["area"] = &"test_elsewhere"
	_emit(&"card_used", overriding)
	assert_eq(Quests.get_progress(PEER, &"test_q_oak"), [0] as Array[int], "la clé du payload prime sur le contexte")
	_emit(&"card_used", used)
	assert_eq(Quests.get_state(PEER, &"test_q_oak"), &"done", "de nuit, au bon endroit")


func test_objective_condition_not_met_no_progress() -> void:
	var has_key := HasCardCondition.new()
	has_key.card_id = &"test_key"
	_quest(&"test_q_cond", [_obj(&"test_ping", {}, 2, [has_key] as Array[Condition])])
	Quests.start_quest(PEER, &"test_q_cond")
	_emit(&"test_ping")
	assert_eq(Quests.get_progress(PEER, &"test_q_cond"), [0] as Array[int], "condition non remplie")
	_book().add_card(&"test_key")
	_emit(&"test_ping")
	assert_eq(Quests.get_progress(PEER, &"test_q_cond"), [1] as Array[int], "condition remplie")


func test_three_distinct_npc_talked_objectives() -> void:
	var count_action := Doubles.CountAction.new()
	_quest(&"test_q_talk", [
		_obj(&"npc_talked", {"npc_id": &"test_npc_a"}),
		_obj(&"npc_talked", {"npc_id": &"test_npc_b"}),
		_obj(&"npc_talked", {"npc_id": &"test_npc_c"})], [count_action])
	Quests.start_quest(PEER, &"test_q_talk")
	_emit(&"npc_talked", {"npc_id": &"test_npc_a"})
	_emit(&"npc_talked", {"npc_id": &"test_npc_a"})
	_emit(&"npc_talked", {"npc_id": &"test_npc_b"})
	assert_eq(Quests.get_progress(PEER, &"test_q_talk"), [1, 1, 0] as Array[int], "un objectif par PNJ, plafonné")
	assert_eq(Quests.get_state(PEER, &"test_q_talk"), &"active")
	_emit(&"npc_talked", {"npc_id": &"test_npc_c"})
	assert_eq(Quests.get_state(PEER, &"test_q_talk"), &"done")
	assert_eq(count_action.runs, 1)


func test_visible_counter_five_done_single_reward() -> void:
	var count_action := Doubles.CountAction.new()
	_quest(&"test_q_five", [_obj(&"gathered", {"kind": &"test_goujon"}, 5)], [count_action])
	var completed: Array[StringName] = []
	var events: Array[StringName] = []
	var on_completed := func(_p: int, qid: StringName) -> void: completed.append(qid)
	var on_event := func(event: StringName, _p: int, payload: Dictionary) -> void:
		if event == &"quest_completed":
			events.append(StringName(str(payload.get("quest_id", ""))))
	Quests.quest_completed.connect(on_completed)
	Events.game_event.connect(on_event)
	assert_true(Quests.start_quest(PEER, &"test_q_five"))
	for i in range(4):
		_emit(&"gathered", {"kind": &"test_goujon"})
	assert_eq(Quests.get_progress(PEER, &"test_q_five"), [4] as Array[int])
	assert_eq(count_action.runs, 0)
	assert_eq(_log_entry(&"test_q_five").get("objectives", [{}])[0].get("value", -1), 4, "journal à jour")
	for i in range(3):
		_emit(&"gathered", {"kind": &"test_goujon"})   # 5e, puis deux de trop dans la même image
	Quests.quest_completed.disconnect(on_completed)
	Events.game_event.disconnect(on_event)
	assert_eq(Quests.get_state(PEER, &"test_q_five"), &"done")
	assert_eq(count_action.runs, 1, "récompense unique")
	assert_eq(completed, [&"test_q_five"] as Array[StringName], "quest_completed émis une fois")
	assert_eq(events, [&"test_q_five"] as Array[StringName], "événement quest_completed sur le bus")
	var entry := _log_entry(&"test_q_five")
	assert_eq(entry.get("state", &""), &"done")
	assert_eq(entry["objectives"][0]["value"], 5)
	assert_eq(entry["objectives"][0]["count"], 5)
	assert_false(Quests.start_quest(PEER, &"test_q_five"), "terminée : ne redémarre pas")


func test_hidden_quest_absent_from_local_log() -> void:
	_quest(&"test_q_hidden", [_obj(&"test_ping")], [], true, true, true)
	_quest(&"test_q_visible", [_obj(&"test_ping", {}, 3)])
	var changes: Array[int] = [0]
	var cb := func() -> void: changes[0] += 1
	Events.quest_log_changed.connect(cb)
	Quests.start_quest(PEER, &"test_q_visible")
	_emit(&"test_ping")
	Events.quest_log_changed.disconnect(cb)
	assert_eq(Quests.get_state(PEER, &"test_q_hidden"), &"active", "cachée active côté serveur")
	assert_true(changes[0] > 0, "Events.quest_log_changed émis")
	var entry := _log_entry(&"test_q_visible")
	assert_eq(entry.get("title", ""), "Titre test_q_visible")
	assert_eq(entry.get("description", ""), "Description test_q_visible")
	assert_eq(entry.get("state", &""), &"active")
	assert_eq(entry["objectives"], [{"text": "objectif test_ping", "value": 1, "count": 3}])
	assert_true(_log_entry(&"test_q_hidden").is_empty(), "quête cachée absente du journal")


func test_to_dict_from_dict_round_trip() -> void:
	_quest(&"test_q_a", [_obj(&"test_ping", {}, 3), _obj(&"test_pong", {}, 2)])
	_quest(&"test_q_b", [_obj(&"test_pong")])
	_quest(&"test_q_c", [_obj(&"test_ping", {}, 4)], [], true, true, true)
	Quests.start_quest(PEER, &"test_q_a")
	Quests.start_quest(PEER, &"test_q_b")
	_emit(&"test_ping")
	_emit(&"test_ping")
	_emit(&"test_pong")   # a : [2, 1] ; b : terminée ; c (cachée, auto) : [2]
	var saved := Quests.to_dict(PEER)
	var json: Dictionary = JSON.parse_string(JSON.stringify(saved))   # comme une sauvegarde disque : nombres en float
	(json["quests"] as Dictionary)["test_q_ghost"] = {"state": "active", "progress": [1]}
	Quests.forget(PEER)
	Quests.from_dict(PEER, json)   # quête inconnue : push_warning, écartée
	assert_eq(Quests.get_state(PEER, &"test_q_a"), &"active")
	assert_eq(Quests.get_progress(PEER, &"test_q_a"), [2, 1] as Array[int])
	assert_eq(Quests.get_state(PEER, &"test_q_b"), &"done")
	assert_eq(Quests.get_state(PEER, &"test_q_c"), &"active")
	assert_eq(Quests.get_progress(PEER, &"test_q_c"), [2] as Array[int])
	assert_eq(Quests.get_state(PEER, &"test_q_ghost"), &"none")
	assert_false((Quests.to_dict(PEER)["quests"] as Dictionary).has("test_q_ghost"))
	assert_eq(Quests.to_dict(PEER), saved, "aller-retour identique")


func test_reward_emitting_same_event_rewards_once() -> void:
	var count_action := Doubles.CountAction.new()
	var echo := EmitEventAction.new()
	echo.event = &"test_ping"
	_quest(&"test_q_echo", [_obj(&"test_ping")], [echo, count_action], true, true, true)
	_emit(&"test_ping")
	assert_eq(count_action.runs, 1, "l'événement émis par la récompense ne la redéclenche pas")
	_emit(&"test_ping")
	assert_eq(count_action.runs, 2)


## R2 S4 : livre plein → aucune récompense, la quête n'est pas DONE (récompense en attente, joueur prévenu une
## fois) ; réessayée au prochain événement du joueur une fois la place faite, et remise une seule fois.
func test_reward_pending_while_book_full_then_delivered_once() -> void:
	var count_action := Doubles.CountAction.new()
	_quest(&"test_q_full", [_obj(&"test_ping")], [count_action, _give(&"test_tarte", 2)])
	assert_true(Quests.start_quest(PEER, &"test_q_full"))
	var toasts: Array[String] = []
	var cb := func(text: String) -> void: toasts.append(text)
	Events.toast.connect(cb)
	_book().room = 1
	_emit(&"test_ping")
	assert_eq(Quests.get_state(PEER, &"test_q_full"), &"active", "récompense impossible : pas DONE")
	assert_eq(Quests.get_progress(PEER, &"test_q_full"), [1] as Array[int], "objectif atteint conservé")
	assert_eq(_book().count_of(&"test_tarte"), 0, "aucune récompense partielle")
	assert_eq(count_action.runs, 0, "aucune action de la liste exécutée")
	_emit(&"test_other")
	assert_eq(Quests.get_state(PEER, &"test_q_full"), &"active", "toujours en attente")
	assert_eq(toasts.size(), 1, "joueur prévenu une seule fois")
	_book().room = 10
	_emit(&"test_other")
	Events.toast.disconnect(cb)
	assert_eq(Quests.get_state(PEER, &"test_q_full"), &"done", "place faite : récompense remise au prochain événement")
	assert_eq(_book().count_of(&"test_tarte"), 2)
	assert_eq(count_action.runs, 1)
	_emit(&"test_ping")
	_emit(&"test_other")
	assert_eq(count_action.runs, 1, "remise une seule fois")


## Une récompense qui échoue malgré sa pré-vérification : la quête ne passe pas DONE, pas de quest_completed.
func test_reward_failing_after_precheck_keeps_quest_active() -> void:
	_quest(&"test_q_failreward", [_obj(&"test_ping")], [Doubles.FailAction.new()])
	assert_true(Quests.start_quest(PEER, &"test_q_failreward"))
	var done: Array[StringName] = []
	var cb := func(_peer: int, qid: StringName) -> void: done.append(qid)
	Quests.quest_completed.connect(cb)
	begin_expect_errors()
	_emit(&"test_ping")
	end_expect_errors(2)
	Quests.quest_completed.disconnect(cb)
	assert_eq(Quests.get_state(PEER, &"test_q_failreward"), &"active", "récompense non remise : pas DONE")
	assert_eq(done.size(), 0, "pas de quest_completed")


## Sauvegarde rechargée avec une récompense en attente (objectifs atteints, quête active) : remise à l'apparition.
func test_reward_pending_in_save_delivered_on_spawn() -> void:
	_quest(&"test_q_saved", [_obj(&"test_ping", {}, 2)], [_give(&"test_tarte")])
	Quests.from_dict(PEER, {"quests": {"test_q_saved": {"state": "active", "progress": [2]}}})
	assert_eq(Quests.get_state(PEER, &"test_q_saved"), &"active")
	Quests._on_player_spawned(_player)
	assert_eq(Quests.get_state(PEER, &"test_q_saved"), &"done")
	assert_eq(_book().count_of(&"test_tarte"), 1)


func test_prerequisites() -> void:
	var after_first := QuestStateCondition.new()
	after_first.quest_id = &"test_q_first"
	_quest(&"test_q_first", [_obj(&"test_pong")])
	var second := _quest(&"test_q_second", [_obj(&"test_ping")])
	second.prerequisites = [after_first] as Array[Condition]
	var auto := _quest(&"test_q_auto", [_obj(&"test_ping")], [], true, true, false)
	auto.prerequisites = [after_first] as Array[Condition]
	assert_false(Quests.start_quest(PEER, &"test_q_second"), "prérequis non rempli")
	_emit(&"test_ping")
	assert_eq(Quests.get_state(PEER, &"test_q_auto"), &"none", "auto_start attend ses prérequis")
	assert_true(Quests.start_quest(PEER, &"test_q_first"))
	assert_false(Quests.start_quest(PEER, &"test_q_first"), "déjà active")
	_emit(&"test_pong")
	assert_true(Quests.start_quest(PEER, &"test_q_second"), "prérequis rempli")
	_emit(&"test_ping")
	assert_eq(Quests.get_state(PEER, &"test_q_second"), &"done")
	assert_eq(Quests.get_state(PEER, &"test_q_auto"), &"done", "auto_start activée puis terminée")


func test_auto_start_active_on_arrival_and_forget() -> void:
	_quest(&"test_q_arrival", [_obj(&"test_ping")], [], true, true, true)
	assert_eq(Quests.get_state(PEER, &"test_q_arrival"), &"active", "auto_start active dès l'arrivée")
	Quests.forget(PEER)
	assert_eq(Quests.to_dict(PEER), {"quests": {}}, "état oublié")
	assert_eq(Quests.get_state(PEER, &"test_q_unknown_but_quiet"), &"none")


func test_unknown_player_ignored() -> void:
	_quest(&"test_q_ghost_player", [_obj(&"test_ping")], [], true, true, true)
	Events.emit_game(&"test_ping", 7, {})   # pas de joueur 7 : push_warning, aucune progression
	assert_eq(Quests.get_progress(7, &"test_q_ghost_player"), [0] as Array[int])
	Quests.forget(7)
