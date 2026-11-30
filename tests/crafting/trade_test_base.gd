# Rôle : base commune des tests de récolte, d'artisanat et d'interface de commerce (T13) — joueur d'essai réel,
# capture des événements, fabriques de points de récolte, d'établis et de PNJ de magasin, heure du jour.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur). Contenu réel de data/.
extends TestCase

const PLAYER_SCENE := preload("res://systems/player/player.tscn")
const GATHER_SCENE := preload("res://systems/gathering/gather_node.tscn")
const STATION_SCENE := preload("res://systems/crafting/craft_station.tscn")
const NPC_SCENE := preload("res://systems/npc/npc.tscn")
const PEER := 1
const DAY := 0.2
const NIGHT := 0.85

var player: Player
var events: Array[Dictionary] = []      # {"event", "peer", "payload"}
var results: Array[Dictionary] = []     # {"recipe", "ok", "reason"}


func before_each() -> void:
	Quests.forget(PEER)
	events.clear()
	results.clear()
	player = PLAYER_SCENE.instantiate() as Player
	player.name = str(PEER)
	add_child(player)
	player.peer_id = PEER
	player.global_position = Vector3.ZERO
	Quests._player_source = func(id: int) -> Player: return player if id == PEER else null
	Events.game_event.connect(_on_game_event)
	player.crafter.craft_result.connect(_on_craft_result)
	set_night(false)


func after_each() -> void:
	if Events.game_event.is_connected(_on_game_event):
		Events.game_event.disconnect(_on_game_event)
	Quests._player_source = Callable()
	Quests.forget(PEER)
	Game._world_def = null
	Game.set_time_of_day(0.0)
	Events.clear_ui_blocking()


func _on_game_event(event: StringName, peer_id: int, payload: Dictionary) -> void:
	events.append({"event": event, "peer": peer_id, "payload": payload})


func _on_craft_result(recipe_id: StringName, ok: bool, reason: StringName) -> void:
	results.append({"recipe": recipe_id, "ok": ok, "reason": reason})


func events_of(name: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if e["event"] == name:
			out.append(e["payload"])
	return out


## Jour ou nuit pour Game.is_night (monde doublure : seule la définition du monde et l'horloge comptent).
func set_night(night: bool) -> void:
	var def := WorldDef.new()
	def.day_length_s = 100.0
	def.night_fraction = 0.3
	Game._world_def = def
	Game.set_time_of_day(NIGHT if night else DAY)


func give(card_id: StringName, count: int = 1) -> void:
	assert_eq(player.book.add_card(card_id, count), count, "don de %d %s" % [count, card_id])


## Équipe la carte (premier exemplaire) ; la carte doit être dans le livre.
func equip(card_id: StringName) -> void:
	var uid := player.book.uid_for_card(card_id)
	assert_true(uid >= 0, "carte %s dans le livre" % card_id)
	assert_true(player.equipment.toggle(uid), "équipement de %s" % card_id)


func make_gather(net: StringName, kind: StringName, pos: Vector3 = Vector3(1, 0, 0), tool_tag: StringName = &"",
		conds: Array[Condition] = [], duration: float = 0.0, respawn: float = 60.0) -> GatherNode:
	var g := GATHER_SCENE.instantiate() as GatherNode
	g.net_id = net
	g.kind = kind
	g.required_tool_tag = tool_tag
	g.conditions = conds
	g.duration_s = duration
	g.respawn_s = respawn
	add_child(g)
	g.global_position = pos
	return g


func make_station(net: StringName, station: StringName, pos: Vector3 = Vector3(1, 0, 0)) -> CraftStation:
	var s := STATION_SCENE.instantiate() as CraftStation
	s.net_id = net
	s.station = station
	add_child(s)
	s.global_position = pos
	return s


## PNJ de magasin réel ; quand in_dialogue, le joueur est en dialogue avec lui et son magasin est ouvert.
func make_npc(net: StringName, npc_id: StringName, in_dialogue: bool = true, pos: Vector3 = Vector3(1, 0, 0)) -> NPC:
	var n := NPC_SCENE.instantiate() as NPC
	n.net_id = net
	n.npc_id = npc_id
	add_child(n)
	n.global_position = pos
	if in_dialogue:
		var dialogue := Db.dialogue(n.get_def().dialogue_id)
		player.interactor.begin_dialogue(net, dialogue.start)
		player.interactor.set_trade_station(shop_of(n))
	return n


## Magasin ouvert par le premier choix du dialogue du PNJ qui porte une OpenTradeAction ; &"" si aucun.
func shop_of(npc: NPC) -> StringName:
	var dialogue := Db.dialogue(npc.get_def().dialogue_id)
	for node: DialogueNode in dialogue.nodes:
		for c: DialogueChoice in node.choices:
			for a: Action in c.actions:
				if a is OpenTradeAction:
					return (a as OpenTradeAction).station_id
	return &""


## Remplit les emplacements libres avec des cartes d'essai non empilables (le livre devient plein).
func fill_book() -> void:
	var i := 0
	while player.book.free_slots_left() > 0:
		var c := CardDef.new()
		c.id = StringName("t13_filler_%d" % i)
		c.display_name = "Remplissage %d" % i
		c.stack_max = 1
		Db.register_test_def(c)
		assert_eq(player.book.add_card(c.id), 1)
		i += 1


func night_condition() -> ContextCondition:
	var c := ContextCondition.new()
	c.time = ContextCondition.TimeOfDay.NIGHT
	return c
