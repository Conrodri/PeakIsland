# Rôle : comportement du code déjà réel livré par T0 : pair hors-ligne (solo), Net.is_server/local_id/sender_id,
# Events.emit_game, surcouche de tests de Db, Condition.check/all_met, Book.is_open, CardStack et DamageInfo
# (to_dict / from_dict), DialogueDef.get_node_by_id, lanceur (erreurs attendues).
# Exécution : lanceur de tests headless.
extends TestCase


class _AlwaysFalse:
	extends Condition
	func _is_met(_player: Player) -> bool:
		return false


func test_offline_peer_is_server_id_1() -> void:
	assert_true(multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "pair hors-ligne par défaut")
	assert_true(multiplayer.is_server(), "pair hors-ligne = serveur")
	assert_eq(multiplayer.get_unique_id(), 1)
	assert_true(Net.is_server())
	assert_eq(Net.local_id(), 1)
	assert_eq(Net.sender_id(), 1, "appel local : sender_id = local_id")


func test_emit_game_emits() -> void:
	var got: Array = []
	var cb := func(event: StringName, peer_id: int, payload: Dictionary) -> void:
		got.append([event, peer_id, payload])
	Events.game_event.connect(cb)
	Events.emit_game(&"card_obtained", 1, {"card_id": &"x", "count": 2, "source": &""})
	Events.game_event.disconnect(cb)
	assert_eq(got.size(), 1)
	assert_eq(got[0][0], &"card_obtained")
	assert_eq(got[0][1], 1)
	assert_eq((got[0][2] as Dictionary)["count"], 2)


func test_db_test_overlay() -> void:
	var c := CardDef.new()
	c.id = &"carte_essai"
	c.number = 0
	Db.register_test_def(c)
	assert_eq(Db.card(&"carte_essai"), c)
	assert_true(Db.numbered_cards().has(c), "la carte de test numérotée figure dans numbered_cards()")
	var r := RecipeDef.new()
	r.id = &"recette_essai"
	r.station = &"etabli_essai"
	Db.register_test_def(r)
	assert_eq(Db.recipes_for(&"etabli_essai").size(), 1)
	var w := WorldDef.new()
	Db.register_test_def(w)
	assert_eq(Db.world(), w)
	var s := CardStack.new()
	s.card_id = &"carte_essai"
	assert_eq(s.def(), c, "CardStack.def passe par Db")
	Db.clear_test_defs()
	begin_expect_errors()
	assert_null(Db.card(&"carte_essai"), "surcouche vidée")
	end_expect_errors(1)


func test_condition_negate_and_all_met() -> void:
	var yes := Condition.new()
	var no := _AlwaysFalse.new()
	assert_true(yes.check(null))
	assert_false(no.check(null))
	no.negate = true
	assert_true(no.check(null), "negate inverse le résultat")
	var list: Array[Condition] = [yes, no]
	assert_true(Condition.all_met(list, null))
	no.negate = false
	assert_false(Condition.all_met(list, null))
	var empty: Array[Condition] = []
	assert_true(Condition.all_met(empty, null), "liste vide = vrai")


func test_book_is_open_setter_emits() -> void:
	var b := Book.new()
	var seen: Array[bool] = []
	b.open_changed.connect(func(open: bool) -> void: seen.append(open))
	b.is_open = true
	b.is_open = true
	b.is_open = false
	assert_eq(seen, [true, false] as Array[bool], "open_changed émis à chaque changement réel")
	b.free()


func test_card_stack_round_trip() -> void:
	var s := CardStack.new()
	s.uid = 7
	s.card_id = &"caillou"
	s.count = 3
	s.charges_left = 2
	s.expires_at = 1234.5
	s.in_page = true
	var d := JSON.parse_string(JSON.stringify(s.to_dict())) as Dictionary  # passe par JSON comme la sauvegarde
	var s2 := CardStack.from_dict(d)
	assert_not_null(s2)
	assert_eq(s2.uid, 7)
	assert_eq(s2.card_id, &"caillou")
	assert_true(typeof(s2.card_id) == TYPE_STRING_NAME, "card_id redevient StringName")
	assert_eq(s2.count, 3)
	assert_eq(s2.charges_left, 2)
	assert_eq(s2.expires_at, 1234.5)
	assert_true(s2.in_page)
	begin_expect_errors()
	assert_null(CardStack.from_dict({"count": 1}), "card_id manquant → null")
	end_expect_errors(1)


func test_damage_info_round_trip() -> void:
	var i := DamageInfo.new()
	i.amount = 12.5
	i.tags = [&"projectile", &"axe"]
	i.zone = &"eye"
	i.source_peer = 3
	i.source_card = &"caillou"
	i.position = Vector3(1, 2, 3)
	var i2 := DamageInfo.from_dict(i.to_dict())
	assert_not_null(i2)
	assert_eq(i2.amount, 12.5)
	assert_eq(i2.tags, [&"projectile", &"axe"] as Array[StringName])
	assert_eq(i2.zone, &"eye")
	assert_eq(i2.source_peer, 3)
	assert_eq(i2.source_card, &"caillou")
	assert_eq(i2.position, Vector3(1, 2, 3))


func test_dialogue_get_node_by_id() -> void:
	var d := DialogueDef.new()
	d.id = &"dlg"
	var n := DialogueNode.new()
	n.id = &"debut"
	d.nodes = [n] as Array[DialogueNode]
	assert_eq(d.get_node_by_id(&"debut"), n)
	begin_expect_errors()
	assert_null(d.get_node_by_id(&"absent"))
	end_expect_errors(1)


func test_await_supported() -> void:
	var before := Engine.get_process_frames()
	await wait_frames(2)
	assert_true(Engine.get_process_frames() >= before + 2, "await dans un test")
