# Rôle : tests des conditions et actions concrètes (ARCHI §5.2) avec un joueur d'essai et des doublures.
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1).
extends TestCase

const Doubles := preload("res://tests/quests/quest_doubles.gd")
const PEER := 1

var _player: Player


class _CtxCondition:
	extends ContextCondition
	var ctx: Dictionary = {}
	func _context_for(_p: Player) -> Dictionary:
		return ctx


class _RestHere:
	extends RestAction
	var site: StringName = &""
	func _site_for(_p: Player) -> StringName:
		return site


func before_each() -> void:
	Quests.forget(PEER)
	_player = Doubles.make_player(PEER)
	Quests._player_source = func(id: int) -> Player: return _player if id == PEER else null


func after_each() -> void:
	Quests._player_source = Callable()
	Quests.forget(PEER)
	_player.free()


func _book() -> Doubles.FakeBook:
	return _player.book as Doubles.FakeBook


func _simple_quest(id: StringName) -> QuestDef:
	var o := QuestObjective.new()
	o.event = &"test_ping"
	var q := QuestDef.new()
	q.id = id
	q.objectives = [o] as Array[QuestObjective]
	Db.register_test_def(q)
	return q


# --- Conditions ----------------------------------------------------------------------------------

func test_has_card_condition() -> void:
	var c := HasCardCondition.new()
	c.card_id = &"test_jenny"
	c.count = 3
	assert_false(c.check(_player))
	_book().add_card(&"test_jenny", 3)
	assert_true(c.check(_player))
	c.negate = true
	assert_false(c.check(_player), "negate")


func test_equipped_tag_condition() -> void:
	var c := EquippedTagCondition.new()
	c.tag = &"test_axe"
	assert_false(c.check(_player))
	(_player.equipment as Doubles.FakeEquipment).tags = [&"test_rod", &"test_axe"] as Array[StringName]
	assert_true(c.check(_player))


func test_quest_state_condition() -> void:
	_simple_quest(&"test_q_state")
	var c := QuestStateCondition.new()
	c.quest_id = &"test_q_state"
	assert_eq(c.state, &"done", "valeur par défaut")
	assert_false(c.check(_player))
	c.state = &"none"
	assert_true(c.check(_player))
	Quests.start_quest(PEER, &"test_q_state")
	c.state = &"active"
	assert_true(c.check(_player))
	Events.emit_game(&"test_ping", PEER, {})
	c.state = &"done"
	assert_true(c.check(_player))


func test_context_condition() -> void:
	var c := _CtxCondition.new()
	c.ctx = {"night": false, "site": &"test_town", "area": &""}
	assert_true(c.check(_player), "tout indifférent")
	c.time = ContextCondition.TimeOfDay.NIGHT
	assert_false(c.check(_player), "de jour")
	c.ctx["night"] = true
	assert_true(c.check(_player), "de nuit")
	c.time = ContextCondition.TimeOfDay.DAY
	assert_false(c.check(_player))
	c.time = ContextCondition.TimeOfDay.ANY
	c.site = &"test_town"
	assert_true(c.check(_player), "bon site")
	c.site = &"test_other_town"
	assert_false(c.check(_player), "mauvais site")
	c.site = &""
	c.area = &"test_graveyard"
	assert_false(c.check(_player), "hors zone")
	c.ctx["area"] = "test_graveyard"
	assert_true(c.check(_player), "dans la zone (String contre StringName)")


func test_null_player_condition_is_error() -> void:
	var c := HasCardCondition.new()
	c.card_id = &"test_x"
	begin_expect_errors()
	var met := c.check(null)
	end_expect_errors(1)
	assert_false(met)


# --- Actions -------------------------------------------------------------------------------------

func test_give_and_take_card_actions() -> void:
	var give := GiveCardAction.new()
	give.card_id = &"test_jenny"
	give.count = 5
	assert_true(give.execute(_player))
	assert_eq(_book().count_of(&"test_jenny"), 5)
	var take := TakeCardAction.new()
	take.card_id = &"test_jenny"
	take.count = 2
	assert_true(take.execute(_player))
	assert_eq(_book().count_of(&"test_jenny"), 3)
	take.count = 10
	assert_false(take.can_execute(_player), "insuffisant : refusée d'avance")
	assert_false(take.execute(_player))   # push_warning, rien n'est retiré
	assert_eq(_book().count_of(&"test_jenny"), 3)


func test_give_card_action_refused_when_book_full() -> void:
	var give := GiveCardAction.new()
	give.card_id = &"test_jenny"
	give.count = 3
	_book().room = 2
	assert_false(give.can_execute(_player), "place pour 2 sur 3 : refusée")
	assert_false(give.execute(_player))
	assert_eq(_book().count_of(&"test_jenny"), 0, "rien d'ajouté, pas d'ajout partiel")


## B13 / S4 : une liste d'actions s'exécute entièrement ou pas du tout.
func test_execute_all_runs_nothing_when_one_action_cannot() -> void:
	var give := GiveCardAction.new()
	give.card_id = &"test_tarte"
	var take := TakeCardAction.new()
	take.card_id = &"test_absente"
	var count := Doubles.CountAction.new()
	var list: Array[Action] = [give, take, count]
	assert_false(Action.all_can_execute(list, _player, "test"))
	assert_false(Action.execute_all(list, _player, "test"))
	assert_eq(_book().count_of(&"test_tarte"), 0, "l'action précédant l'échec n'a pas eu lieu")
	assert_eq(count.runs, 0, "l'action suivant l'échec n'a pas eu lieu")
	_book().counts[&"test_absente"] = 1
	assert_true(Action.execute_all(list, _player, "test"))
	assert_eq(_book().count_of(&"test_tarte"), 1)
	assert_eq(_book().count_of(&"test_absente"), 0)
	assert_eq(count.runs, 1)


func test_execute_all_null_action_is_error() -> void:
	var count := Doubles.CountAction.new()
	var list: Array[Action] = [count, null]
	begin_expect_errors()
	assert_false(Action.execute_all(list, _player, "test"))
	end_expect_errors(1)
	assert_eq(count.runs, 0)


func test_start_quest_action() -> void:
	_simple_quest(&"test_q_start")
	var a := StartQuestAction.new()
	a.quest_id = &"test_q_start"
	a.execute(_player)
	assert_eq(Quests.get_state(PEER, &"test_q_start"), &"active")


func test_rest_action_heals_and_sets_rest_site() -> void:
	_player.health.hp = 30.0
	var a := _RestHere.new()
	a.site = &"test_town"
	a.execute(_player)
	assert_eq(_player.health.hp, 100.0, "soin complet")
	assert_eq(_player.rest_site, &"test_town")
	_player.health.hp = 10.0
	a.site = &""
	a.execute(_player)   # hors site : soigne, point de réapparition inchangé (push_warning)
	assert_eq(_player.health.hp, 100.0)
	assert_eq(_player.rest_site, &"test_town")


func test_emit_event_action() -> void:
	var a := EmitEventAction.new()
	a.event = &"delivered"
	a.payload = {"card_id": &"test_pie", "npc_id": &"test_npc"}
	var got: Array = []
	var cb := func(event: StringName, peer_id: int, payload: Dictionary) -> void:
		got.append([event, peer_id, payload])
	Events.game_event.connect(cb)
	a.execute(_player)
	Events.game_event.disconnect(cb)
	assert_eq(got.size(), 1)
	assert_eq(got[0][0], &"delivered")
	assert_eq(got[0][1], PEER)
	assert_eq((got[0][2] as Dictionary)["npc_id"], &"test_npc")
	(got[0][2] as Dictionary)["npc_id"] = &"changed"
	assert_eq(a.payload["npc_id"], &"test_npc", "le payload de la donnée n'est pas partagé")


func test_toast_and_open_trade_actions_run() -> void:
	var toast := ToastAction.new()
	toast.text = "Bonjour"
	toast.execute(_player)
	var interactor := Interactor.new()
	interactor.name = "Interactor"
	_player.add_child(interactor)
	_player.interactor = interactor
	interactor.begin_dialogue(&"Sites/test/Vendeur", &"start")
	var trades: Array = []
	var cb := func(station: StringName, station_net_id: StringName) -> void: trades.append([station, station_net_id])
	Events.trade_open_requested.connect(cb)
	var trade := OpenTradeAction.new()
	trade.station_id = &"test_shop"
	assert_true(trade.execute(_player))
	assert_eq(trades, [[&"test_shop", &"Sites/test/Vendeur"]], "station_net_id = PNJ du dialogue en cours")
	assert_eq(interactor.get_trade_station(), &"test_shop", "R1 M1 : magasin enregistré dans la session")
	# R1 M2 : hors dialogue (récompense de quête), aucun magasin ne s'ouvre.
	interactor.end_dialogue()
	assert_eq(interactor.get_trade_station(), &"", "fin de session : magasin oublié")
	begin_expect_errors()
	assert_false(trade.can_execute(_player))
	assert_false(trade.execute(_player))
	end_expect_errors(1)
	Events.trade_open_requested.disconnect(cb)
	assert_eq(trades.size(), 1, "hors dialogue : rien d'ouvert")
	assert_eq(interactor.get_trade_station(), &"")


## R1 M2 : OpenTradeAction n'existe que dans un choix de dialogue ; aucune quête du contenu ne l'a en récompense.
func test_no_quest_reward_opens_a_shop() -> void:
	for q: QuestDef in Db.all_quests():
		for a: Action in q.rewards:
			assert_false(a is OpenTradeAction, "quête '%s' : OpenTradeAction en récompense (§5.2)" % q.id)


func test_start_quest_action_unknown_quest_fails() -> void:
	var a := StartQuestAction.new()
	a.quest_id = &"test_q_inexistante"
	begin_expect_errors()
	assert_false(a.execute(_player))
	end_expect_errors(1)


func test_actions_with_null_player_are_errors() -> void:
	var actions: Array[Action] = [GiveCardAction.new(), TakeCardAction.new(), StartQuestAction.new(),
		OpenTradeAction.new(), RestAction.new(), EmitEventAction.new(), ToastAction.new()]
	begin_expect_errors()
	for a: Action in actions:
		assert_false(a.execute(null))
	end_expect_errors(actions.size())
