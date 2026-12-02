# Rôle : tests de WorldState, Interactable/Interactor (validation serveur), NPC, dialogue (serveur et interface) — T8.
# Exécution : lanceur de tests headless (pair hors-ligne, id 1 = serveur). Données construites en code.
extends TestCase

const PLAYER_SCENE := "res://systems/player/player.tscn"
const NPC_SCENE := "res://systems/npc/npc.tscn"
const DIALOGUE_UI_SCENE := "res://ui/dialogue/dialogue_ui.tscn"
const VISUAL_SCENE := "res://visuals/characters/npc_villager.tscn"


class _Counting:
	extends Interactable
	var server_calls: int = 0
	var local_calls: int = 0
	var enabled_for_test: bool = true
	func can_interact(_player: Player) -> bool:
		return enabled_for_test
	func interact_server(_player: Player) -> void:
		server_calls += 1
	func interact_local(_player: Player) -> void:
		local_calls += 1


class _AlwaysFalse:
	extends Condition
	func _is_met(_player: Player) -> bool:
		return false


class _Mark:
	extends Action
	var hits: Array[int] = []
	func execute(_player: Player) -> bool:
		hits.append(1)
		return true


var _player: Player


func before_each() -> void:
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	_player.name = "1"
	add_child(_player)
	_player.peer_id = 1
	_player.global_position = Vector3.ZERO


func _make_counting(net: StringName, pos: Vector3) -> _Counting:
	var c := _Counting.new()
	c.name = String(net)
	c.net_id = net
	add_child(c)
	c.global_position = pos
	return c


# --- WorldState ----------------------------------------------------------------------------------

func test_id_for_same_path_same_id() -> void:
	var ids: Array[StringName] = []
	for i in range(2):
		var root := Node3D.new()
		root.name = "World"
		var a := Node3D.new()
		a.name = "Sites"
		var b := Node3D.new()
		b.name = "Door"
		root.add_child(a)
		a.add_child(b)
		ids.append(WorldState.id_for(b))
		root.free()
	assert_eq(ids[0], ids[1])
	assert_eq(ids[0], &"Sites/Door")


func test_id_for_relative_to_world_node() -> void:
	var world := World.new()
	world.name = "World"
	var site := Node3D.new()
	site.name = "Town"
	var door := Node3D.new()
	door.name = "Door"
	world.add_child(site)
	site.add_child(door)
	# World nu, sans ChunkStreamer/Chunks/Sites : World._ready le signale (attendu), seul id_for est testé ici.
	begin_expect_errors()
	add_child(world)
	end_expect_errors()
	assert_eq(WorldState.id_for(door), &"Town/Door")


func test_register_find_unregister() -> void:
	var n := Node.new()
	WorldState.register(&"t8_test_node", n)
	assert_eq(WorldState.find(&"t8_test_node"), n)
	WorldState.unregister(&"t8_test_node")
	assert_null(WorldState.find(&"t8_test_node"))
	n.free()


func test_set_state_emits_and_reads_back() -> void:
	var got: Array = []
	var cb := func(id: StringName, value: Variant) -> void:
		got.append([id, value])
	WorldState.state_changed.connect(cb)
	WorldState.set_state(&"t8_wheat", true)
	WorldState.state_changed.disconnect(cb)
	assert_eq(got.size(), 1)
	assert_eq(got[0][0], &"t8_wheat")
	assert_eq(got[0][1], true)
	assert_eq(WorldState.get_state(&"t8_wheat"), true)
	assert_eq(WorldState.get_state(&"t8_absent", 42), 42)
	WorldState.from_dict({})


func test_to_dict_from_dict_roundtrip() -> void:
	WorldState.set_state(&"t8_a", 3)
	WorldState.set_state(&"t8_b", "x")
	var d := WorldState.to_dict()
	WorldState.from_dict({})
	assert_null(WorldState.get_state(&"t8_a"))
	WorldState.from_dict(d)
	assert_eq(WorldState.get_state(&"t8_a"), 3)
	assert_eq(WorldState.get_state(&"t8_b"), "x")
	WorldState.from_dict({})


# --- Interactable / Interactor -------------------------------------------------------------------

func test_interactable_registers_itself() -> void:
	var c := _make_counting(&"t8_reg", Vector3.ZERO)
	assert_eq(WorldState.find(&"t8_reg"), c)
	assert_eq(c.collision_layer, Layers.INTERACTABLE)
	c.free()
	assert_null(WorldState.find(&"t8_reg"))


func test_interaction_out_of_range_refused() -> void:
	var c := _make_counting(&"t8_far", Vector3(c_far(), 0, 0))
	assert_false(_player.interactor._server_interact(&"t8_far"))
	assert_eq(c.server_calls, 0)


func c_far() -> float:
	return 3.0 + Interactor.SERVER_DISTANCE_MARGIN + 0.5


func test_interaction_in_range_calls_server_once() -> void:
	var c := _make_counting(&"t8_near", Vector3(2.0, 0, 0))
	assert_true(_player.interactor._server_interact(&"t8_near"))
	assert_eq(c.server_calls, 1)


func test_interaction_refused_when_can_interact_false() -> void:
	var c := _make_counting(&"t8_closed", Vector3(1.0, 0, 0))
	c.enabled_for_test = false
	assert_false(_player.interactor._server_interact(&"t8_closed"))
	assert_eq(c.server_calls, 0)


func test_interaction_unknown_target_refused() -> void:
	assert_false(_player.interactor._server_interact(&"t8_nobody"))


func test_request_interact_goes_through_server_once() -> void:
	var c := _make_counting(&"t8_e", Vector3(1.0, 0, 0))
	_player.interactor._target = c
	_player.interactor.request_interact()
	assert_eq(c.local_calls, 1)
	assert_eq(c.server_calls, 1)


## interact_local ouvre une interface bloquante (dialogue) : la cible courante est vidée pendant l'appel, la demande
## serveur doit quand même partir (régression G2 : « Invalid access to property 'net_id' on Nil », dialogue mort).
func test_request_interact_survives_ui_opening_during_interact_local() -> void:
	var c := _BlockingOnLocal.new()
	c.name = "t8_blocking"
	c.net_id = &"t8_blocking"
	add_child(c)
	c.global_position = Vector3(1.0, 0, 0)
	_player.interactor._target = c
	_player.interactor.request_interact()
	Events.set_ui_blocking(&"t8_test", false)
	assert_eq(c.local_calls, 1)
	assert_eq(c.server_calls, 1, "la demande serveur part même si l'interface ouverte a vidé la cible")


class _BlockingOnLocal:
	extends Interactable
	var server_calls: int = 0
	var local_calls: int = 0
	func can_interact(_player: Player) -> bool:
		return true
	func interact_server(_player: Player) -> void:
		server_calls += 1
	func interact_local(_player: Player) -> void:
		local_calls += 1
		Events.set_ui_blocking(&"t8_test", true)


# --- PNJ et dialogue (serveur) -------------------------------------------------------------------

func _setup_npc(choices: Array[DialogueChoice]) -> NPC:
	return _setup_npc_nodes([_dnode(&"start", "Bonjour", choices)] as Array[DialogueNode])


func _dnode(id: StringName, text: String, choices: Array[DialogueChoice]) -> DialogueNode:
	var node := DialogueNode.new()
	node.id = id
	node.text = text
	node.choices = choices
	return node


## Le premier nœud est le départ du dialogue.
func _setup_npc_nodes(nodes: Array[DialogueNode]) -> NPC:
	var dlg := DialogueDef.new()
	dlg.id = &"t8_dlg"
	dlg.start = nodes[0].id
	dlg.nodes = nodes
	var def := NPCDef.new()
	def.id = &"t8_npc"
	def.display_name = "Testeur"
	def.dialogue_id = &"t8_dlg"
	def.visual = load(VISUAL_SCENE) as PackedScene
	def.tint = Color(1, 0.5, 0.5)
	Db.register_test_def(dlg)
	Db.register_test_def(def)
	var npc := (load(NPC_SCENE) as PackedScene).instantiate() as NPC
	npc.npc_id = &"t8_npc"
	npc.net_id = &"t8_npc_node"
	add_child(npc)
	npc.global_position = Vector3(1.0, 0, 0)
	return npc


func _choice(text: String, conds: Array[Condition], actions: Array[Action], next: StringName = &"") -> DialogueChoice:
	var c := DialogueChoice.new()
	c.text = text
	c.conditions = conds
	c.actions = actions
	c.next = next
	return c


func test_npc_builds_from_def() -> void:
	var npc := _setup_npc([] as Array[DialogueChoice])
	assert_eq(npc.get_def().display_name, "Testeur")
	assert_eq(npc.get_node("NameLabel").text, "Testeur")
	assert_eq(npc.get_node("Visual").get_child_count(), 1)
	assert_eq(npc.collision_layer, Layers.INTERACTABLE)
	assert_eq((npc.get_node("Body") as StaticBody3D).collision_layer, Layers.NPC)


func test_npc_interact_emits_npc_talked() -> void:
	var npc := _setup_npc([] as Array[DialogueChoice])
	var got: Array = []
	var cb := func(event: StringName, peer_id: int, payload: Dictionary) -> void:
		got.append([event, peer_id, payload])
	Events.game_event.connect(cb)
	var ok: bool = _player.interactor._server_interact(npc.net_id)
	Events.game_event.disconnect(cb)
	assert_true(ok)
	assert_eq(got.size(), 1)
	assert_eq(got[0][0], &"npc_talked")
	assert_eq((got[0][2] as Dictionary)["npc_id"], &"t8_npc")


func test_dialogue_choice_false_condition_runs_no_action() -> void:
	var mark := _Mark.new()
	var no := _AlwaysFalse.new()
	var npc := _setup_npc([_choice("Non", [no] as Array[Condition], [mark] as Array[Action])] as Array[DialogueChoice])
	_player.interactor._server_interact(npc.net_id)
	var got: Array = []
	var cb := func(event: StringName, _peer_id: int, _payload: Dictionary) -> void:
		got.append(event)
	Events.game_event.connect(cb)
	var ok: bool = _player.interactor._server_dialogue_choice(npc.net_id, &"start", 0)
	Events.game_event.disconnect(cb)
	assert_false(ok)
	assert_eq(mark.hits.size(), 0)
	assert_false(&"dialogue_choice" in got)


func test_dialogue_choice_valid_runs_actions_and_emits() -> void:
	var mark := _Mark.new()
	var npc := _setup_npc([_choice("Oui", [] as Array[Condition], [mark] as Array[Action])] as Array[DialogueChoice])
	_player.interactor._server_interact(npc.net_id)
	var got: Array = []
	var cb := func(event: StringName, _peer_id: int, payload: Dictionary) -> void:
		got.append([event, payload])
	Events.game_event.connect(cb)
	var ok: bool = _player.interactor._server_dialogue_choice(npc.net_id, &"start", 0)
	Events.game_event.disconnect(cb)
	assert_true(ok)
	assert_eq(mark.hits.size(), 1)
	assert_eq(got.size(), 1)
	assert_eq(got[0][0], &"dialogue_choice")
	assert_eq((got[0][1] as Dictionary)["choice"], 0)
	assert_eq((got[0][1] as Dictionary)["node_id"], &"start")


func test_dialogue_choice_out_of_range_refused() -> void:
	var mark := _Mark.new()
	var npc := _setup_npc([_choice("Oui", [] as Array[Condition], [mark] as Array[Action])] as Array[DialogueChoice])
	_player.interactor._server_interact(npc.net_id)
	_player.global_position = Vector3(50, 0, 0)
	assert_false(_player.interactor._server_dialogue_choice(npc.net_id, &"start", 0))
	assert_eq(mark.hits.size(), 0)


func test_dialogue_choice_without_session_refused() -> void:
	var mark := _Mark.new()
	var npc := _setup_npc([_choice("Oui", [] as Array[Condition], [mark] as Array[Action])] as Array[DialogueChoice])
	assert_false(_player.interactor._server_dialogue_choice(npc.net_id, &"start", 0))
	assert_eq(mark.hits.size(), 0)


# --- Interface de dialogue -----------------------------------------------------------------------

func test_dialogue_ui_filters_choices_and_sends_choice() -> void:
	var mark := _Mark.new()
	var no := _AlwaysFalse.new()
	var npc := _setup_npc([
		_choice("Caché", [no] as Array[Condition], [] as Array[Action]),
		_choice("Visible", [] as Array[Condition], [mark] as Array[Action]),
	] as Array[DialogueChoice])
	var ui := (load(DIALOGUE_UI_SCENE) as PackedScene).instantiate()
	add_child(ui)
	var blocking: Array[bool] = []
	var cb := func(b: bool) -> void:
		blocking.append(b)
	Events.ui_blocking_changed.connect(cb)
	var closed: Array[int] = []
	var cb2 := func() -> void:
		closed.append(1)
	Events.dialogue_closed.connect(cb2)
	_player.interactor._server_interact(npc.net_id)
	ui.open(npc, Db.dialogue(&"t8_dlg"), _player)
	assert_true(ui.is_open())
	var box := ui.find_children("*", "VBoxContainer", true, false).back() as VBoxContainer
	assert_eq(box.get_child_count(), 1, "un seul choix visible")
	# l'indice envoyé est celui du choix d'origine (1), pas de la liste filtrée
	(box.get_child(0) as Button).pressed.emit()
	assert_eq(mark.hits.size(), 1, "action exécutée par le serveur via la demande")
	assert_false(ui.is_open(), "next vide : le dialogue se ferme")
	assert_eq(blocking, [true, false] as Array[bool])
	assert_eq(closed.size(), 1)
	Events.ui_blocking_changed.disconnect(cb)
	Events.dialogue_closed.disconnect(cb2)


func _quest_cond(quest_id: StringName, hidden: bool, state: StringName) -> QuestStateCondition:
	var q := QuestDef.new()
	q.id = quest_id
	q.title = "Quête de test"
	q.hidden = hidden
	Db.register_test_def(q)
	var c := QuestStateCondition.new()
	c.quest_id = quest_id
	c.state = state
	return c


func _open_ui(npc: NPC) -> Control:
	var ui := (load(DIALOGUE_UI_SCENE) as PackedScene).instantiate() as Control
	add_child(ui)
	_player.interactor._server_interact(npc.net_id)
	ui.call(&"open", npc, Db.dialogue(&"t8_dlg"), _player)
	return ui


func _choice_buttons(ui: Control) -> Array[Button]:
	var box := ui.find_children("*", "VBoxContainer", true, false).back() as VBoxContainer
	var result: Array[Button] = []
	for c: Node in box.get_children():
		if not c.is_queued_for_deletion():
			result.append(c as Button)
	return result


func _shown_text(ui: Control) -> String:
	for l: Node in ui.find_children("*", "Label", true, false):
		var label := l as Label
		if label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART:
			return label.text
	fail("libellé du texte de dialogue introuvable")
	return ""


func _status_shown(ui: Control) -> bool:
	for l: Node in ui.find_children("*", "Label", true, false):
		var label := l as Label
		if label.visible and label.text == "Choix indisponible.":
			return true
	return false


func test_dialogue_choice_notifies_owner_with_server_node() -> void:
	var no := _AlwaysFalse.new()
	var npc := _setup_npc_nodes([
		_dnode(&"start", "Bonjour", [
			_choice("Non", [no] as Array[Condition], [] as Array[Action], &"second"),
			_choice("Oui", [] as Array[Condition], [] as Array[Action], &"second"),
		] as Array[DialogueChoice]),
		_dnode(&"second", "Suite", [_choice("Fin", [] as Array[Condition], [] as Array[Action])] as Array[DialogueChoice]),
	] as Array[DialogueNode])
	_player.interactor._server_interact(npc.net_id)
	var got: Array = []
	var cb := func(npc_net_id: StringName, node_id: StringName, accepted: bool) -> void:
		got.append([npc_net_id, node_id, accepted])
	_player.interactor.dialogue_synced.connect(cb)
	_player.interactor._server_dialogue_choice(npc.net_id, &"start", 0)
	_player.interactor._server_dialogue_choice(npc.net_id, &"start", 1)
	_player.interactor._server_dialogue_choice(npc.net_id, &"second", 0)
	_player.interactor.dialogue_synced.disconnect(cb)
	assert_eq(got.size(), 3)
	assert_eq(got[0], [npc.net_id, &"start", false], "refus : nœud inchangé")
	assert_eq(got[1], [npc.net_id, &"second", true], "accepté : next")
	assert_eq(got[2], [npc.net_id, &"", true], "next vide : fin")


func test_dialogue_ui_hides_unmet_visible_quest_choice() -> void:
	var cond := _quest_cond(&"t8_q_visible", false, &"done")
	var npc := _setup_npc([
		_choice("Quête finie", [cond] as Array[Condition], [] as Array[Action]),
		_choice("Au revoir", [] as Array[Condition], [] as Array[Action]),
	] as Array[DialogueChoice])
	var ui := _open_ui(npc)
	var buttons := _choice_buttons(ui)
	assert_eq(buttons.size(), 1, "quête visible non terminée : choix masqué côté client")
	assert_true(buttons[0].text.ends_with("Au revoir"))


func test_dialogue_ui_shows_hidden_quest_choice_server_refuses() -> void:
	var mark := _Mark.new()
	var cond := _quest_cond(&"t8_q_hidden", true, &"done")
	var npc := _setup_npc_nodes([
		_dnode(&"start", "Bonjour", [
			_choice("Secret", [cond] as Array[Condition], [mark] as Array[Action], &"second"),
			_choice("Au revoir", [] as Array[Condition], [] as Array[Action]),
		] as Array[DialogueChoice]),
		_dnode(&"second", "Suite secrète", [] as Array[DialogueChoice]),
	] as Array[DialogueNode])
	var ui := _open_ui(npc)
	var buttons := _choice_buttons(ui)
	assert_eq(buttons.size(), 2, "quête cachée : choix affiché, le serveur tranche")
	buttons[0].pressed.emit()
	assert_eq(mark.hits.size(), 0, "refus serveur : aucune action")
	assert_true(ui.call(&"is_open"), "refus : le dialogue reste ouvert")
	assert_eq(_shown_text(ui), "Bonjour", "refus : l'interface reste sur le nœud du serveur")
	assert_true(_status_shown(ui), "refus : message affiché")
	assert_eq(_choice_buttons(ui).size(), 2, "refus : choix du nœud rétablis")
	assert_false(_choice_buttons(ui)[1].disabled, "refus : boutons réactivés")


func test_dialogue_ui_returns_to_server_node_on_refusal() -> void:
	var npc := _setup_npc_nodes([
		_dnode(&"start", "Bonjour", [_choice("Suite", [] as Array[Condition], [] as Array[Action], &"second")] as Array[DialogueChoice]),
		_dnode(&"second", "Le serveur est ici", [_choice("Fin", [] as Array[Condition], [] as Array[Action])] as Array[DialogueChoice]),
	] as Array[DialogueNode])
	var ui := _open_ui(npc)
	_player.interactor.begin_dialogue(npc.net_id, &"second")   # désynchronisation simulée
	_choice_buttons(ui)[0].pressed.emit()
	assert_true(ui.call(&"is_open"))
	assert_eq(_shown_text(ui), "Le serveur est ici", "refus : l'interface revient sur le nœud du serveur")
	assert_true(_status_shown(ui))


func test_dialogue_ui_advances_only_after_server_accepts() -> void:
	var mark := _Mark.new()
	var npc := _setup_npc_nodes([
		_dnode(&"start", "Bonjour", [_choice("Suite", [] as Array[Condition], [mark] as Array[Action], &"second")] as Array[DialogueChoice]),
		_dnode(&"second", "Deuxième", [_choice("Fin", [] as Array[Condition], [] as Array[Action])] as Array[DialogueChoice]),
	] as Array[DialogueNode])
	var ui := _open_ui(npc)
	_choice_buttons(ui)[0].pressed.emit()
	assert_eq(mark.hits.size(), 1)
	assert_eq(_shown_text(ui), "Deuxième", "accepté : nœud suivant")
	assert_false(_status_shown(ui))
	# Réponse non sollicitée (aucun choix en attente) : ignorée.
	_player.interactor._cl_dialogue_synced(npc.net_id, &"start", true)
	assert_eq(_shown_text(ui), "Deuxième")
	_choice_buttons(ui)[0].pressed.emit()
	assert_false(ui.call(&"is_open"), "next vide : fermeture")


func test_dialogue_ui_replaces_key_tokens_with_current_bindings() -> void:
	var npc := _setup_npc_nodes([
		_dnode(&"start", "Ouvre ton livre avec {key:book_toggle}.", [
			_choice("Et {key:interact} ?", [] as Array[Condition], [] as Array[Action]),
		] as Array[DialogueChoice]),
	] as Array[DialogueNode])
	var ui := _open_ui(npc)
	assert_eq(_shown_text(ui), "Ouvre ton livre avec %s." % Settings.get_binding_text(&"book_toggle"))
	assert_eq(_shown_text(ui), "Ouvre ton livre avec Clic droit.", "touche par défaut")
	var buttons := _choice_buttons(ui)
	assert_eq(buttons.size(), 1)
	assert_true(buttons[0].text.ends_with("Et %s ?" % Settings.get_binding_text(&"interact")), buttons[0].text)
	assert_false(buttons[0].text.contains("{key:"), "jeton remplacé dans le choix")


func test_dialogue_ui_closes_on_ui_close_requested() -> void:
	var npc := _setup_npc([] as Array[DialogueChoice])
	var ui := (load(DIALOGUE_UI_SCENE) as PackedScene).instantiate()
	add_child(ui)
	ui.open(npc, Db.dialogue(&"t8_dlg"), _player)
	assert_true(ui.is_open())
	Events.ui_close_requested.emit()
	assert_false(ui.is_open())


# --- T20 : couche RPC, atomicité, fin de session -------------------------------------------------

## Capture les push_warning (le lanceur ne compte que les erreurs).
class WarningCatcher extends Logger:
	var _mutex := Mutex.new()
	var _messages: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_messages.append("%s %s" % [code, rationale])
		_mutex.unlock()

	## Vrai si un avertissement contient tous les fragments.
	func has(fragments: Array) -> bool:
		_mutex.lock()
		var msgs := _messages.duplicate()
		_mutex.unlock()
		for m: String in msgs:
			if fragments.all(func(f: String) -> bool: return m.contains(f)):
				return true
		return false


## Dialogue à deux nœuds : start --(0)--> second --(0)--> fin ; mark compte les exécutions du premier choix.
func _two_node_npc(mark: Action) -> NPC:
	return _setup_npc_nodes([
		_dnode(&"start", "Bonjour", [_choice("Suite", [] as Array[Condition], [mark] as Array[Action], &"second")] as Array[DialogueChoice]),
		_dnode(&"second", "Deuxième", [_choice("Fin", [] as Array[Condition], [] as Array[Action])] as Array[DialogueChoice]),
	] as Array[DialogueNode])


## Joueur d'un autre pair (propriétaire 2) : en pair hors-ligne, l'expéditeur de toute RPC est 1.
func _other_player() -> Player:
	var other := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	other.name = "2"
	add_child(other)
	other.peer_id = 2
	other.global_position = Vector3.ZERO
	return other


## R3 A6 : _req_dialogue_choice et _req_end_dialogue d'un non-propriétaire refusés et journalisés.
func test_req_dialogue_rpcs_from_non_owner_refused() -> void:
	var mark := _Mark.new()
	var npc := _two_node_npc(mark)
	var other := _other_player()
	other.interactor.begin_dialogue(npc.net_id, &"start")
	var catcher := WarningCatcher.new()
	OS.add_logger(catcher)
	other.interactor._req_dialogue_choice(npc.net_id, &"start", 0)
	other.interactor._req_end_dialogue()
	OS.remove_logger(catcher)
	assert_eq(mark.hits.size(), 0, "choix d'un tiers : aucune action")
	assert_true(catcher.has(["Interactor._req_dialogue_choice : demande du pair 1 refusée (propriétaire 2)"]))
	assert_true(catcher.has(["Interactor._req_end_dialogue : demande du pair 1 refusée (propriétaire 2)"]))
	assert_eq(other.interactor.get_dialogue_npc_id(), npc.net_id, "fin demandée par un tiers : session conservée")
	other.free()


## R3 A6 : demandes malformées du propriétaire via la vraie RPC — choix négatif, nœud ancien (rejeu), PNJ autre que
## celui de la session ; chacune refusée sans action, le client recalé sur le nœud du serveur.
func test_req_dialogue_choice_owner_malformed_requests_refused() -> void:
	var mark := _Mark.new()
	var npc := _two_node_npc(mark)
	var twin := (load(NPC_SCENE) as PackedScene).instantiate() as NPC
	twin.npc_id = &"t8_npc"
	twin.net_id = &"t8_twin_node"
	add_child(twin)
	twin.global_position = Vector3(-1.0, 0, 0)
	_player.interactor._server_interact(npc.net_id)
	var synced: Array = []
	var cb := func(n: StringName, node_id: StringName, accepted: bool) -> void: synced.append([n, node_id, accepted])
	_player.interactor.dialogue_synced.connect(cb)
	_player.interactor._req_dialogue_choice(npc.net_id, &"start", -1)
	assert_eq(synced[-1], [npc.net_id, &"start", false], "choix négatif refusé")
	_player.interactor._req_dialogue_choice(twin.net_id, &"start", 0)
	assert_eq(synced[-1], [twin.net_id, &"", false], "PNJ hors session refusé")
	assert_eq(mark.hits.size(), 0)
	_player.interactor._req_dialogue_choice(npc.net_id, &"start", 0)
	assert_eq(synced[-1], [npc.net_id, &"second", true], "choix valide")
	assert_eq(mark.hits.size(), 1)
	_player.interactor._req_dialogue_choice(npc.net_id, &"start", 0)
	assert_eq(synced[-1], [npc.net_id, &"second", false], "rejeu d'un nœud ancien refusé")
	assert_eq(mark.hits.size(), 1, "rejeu : action non rejouée")
	_player.interactor.dialogue_synced.disconnect(cb)


## R3 A6 : _req_end_dialogue ferme la session ; hors session, sans effet ni erreur.
func test_req_end_dialogue_in_and_out_of_session() -> void:
	var npc := _two_node_npc(_Mark.new())
	_player.interactor._server_interact(npc.net_id)
	assert_eq(_player.interactor.get_dialogue_npc_id(), npc.net_id)
	_player.interactor._req_end_dialogue()
	assert_eq(_player.interactor.get_dialogue_npc_id(), &"")
	_player.interactor._req_end_dialogue()
	assert_eq(_player.interactor.get_dialogue_npc_id(), &"", "hors session : rien")
	assert_false(_player.interactor._server_dialogue_choice(npc.net_id, &"start", 0), "plus de choix après la fin")


## R1 B13 / R2 S4 : un choix dont une action ne peut pas avoir lieu est refusé en entier — pas de don sans
## paiement (TakeCard échoue → GiveCard suivant non exécuté), session inchangée, pas de dialogue_choice.
func test_dialogue_choice_actions_are_atomic() -> void:
	var take := TakeCardAction.new()
	take.card_id = &"t8_absente"
	var mark := _Mark.new()
	var npc := _setup_npc_nodes([
		_dnode(&"start", "Bonjour", [_choice("Payer", [] as Array[Condition], [mark, take] as Array[Action], &"second")] as Array[DialogueChoice]),
		_dnode(&"second", "Merci", [] as Array[DialogueChoice]),
	] as Array[DialogueNode])
	var c := CardDef.new()
	c.id = &"t8_absente"
	c.display_name = "Absente"
	Db.register_test_def(c)
	_player.interactor._server_interact(npc.net_id)
	var got: Array[StringName] = []
	var cb := func(event: StringName, _peer: int, _payload: Dictionary) -> void: got.append(event)
	Events.game_event.connect(cb)
	assert_false(_player.interactor._server_dialogue_choice(npc.net_id, &"start", 0))
	Events.game_event.disconnect(cb)
	assert_eq(mark.hits.size(), 0, "l'action précédant l'échec n'a pas eu lieu")
	assert_false(&"dialogue_choice" in got)
	assert_true(_player.book.add_card(&"t8_absente") == 1)
	assert_true(_player.interactor._server_dialogue_choice(npc.net_id, &"start", 0), "carte présente : accepté")
	assert_eq(mark.hits.size(), 1)
	assert_eq(_player.book.count_of(&"t8_absente"), 0)


## R2 F5 : PNJ disparu (libéré, tronçon déchargé) → la session serveur est fermée.
func test_session_closed_when_npc_freed() -> void:
	var npc := _two_node_npc(_Mark.new())
	_player.interactor._server_interact(npc.net_id)
	assert_eq(_player.interactor.get_dialogue_npc_id(), npc.net_id)
	npc.free()
	_player.interactor._process(0.0)
	assert_eq(_player.interactor.get_dialogue_npc_id(), &"", "PNJ disparu : session fermée")


## R1 B3 : end_dialogue est réservée au serveur (un client ne ferme pas une session serveur en local).
func test_end_dialogue_refused_off_server() -> void:
	var npc := _two_node_npc(_Mark.new())
	_player.interactor._server_interact(npc.net_id)
	var client := ENetMultiplayerPeer.new()
	assert_eq(client.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = client
	var off_server := not Net.is_server()
	begin_expect_errors()
	_player.interactor.end_dialogue()
	var n := end_expect_errors(0)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	client.close()
	assert_true(off_server, "précondition : hors serveur")
	assert_eq(n, 1, "appel hors serveur journalisé")
	assert_eq(_player.interactor.get_dialogue_npc_id(), npc.net_id, "session intacte")


## R1 B2 : fermer la fenêtre de dialogue (Échap) ferme la session serveur.
func test_dialogue_ui_close_ends_server_session() -> void:
	var npc := _two_node_npc(_Mark.new())
	var ui := _open_ui(npc)
	assert_eq(_player.interactor.get_dialogue_npc_id(), npc.net_id, "session ouverte")
	Events.ui_close_requested.emit()
	assert_false(ui.call(&"is_open"))
	assert_eq(_player.interactor.get_dialogue_npc_id(), &"", "fermeture : session serveur fermée")


## R1 B2 + M1 : un choix qui ouvre un magasin ferme la fenêtre de dialogue SANS fermer la session : le PNJ reste
## le vendeur en cours, avec son magasin.
func test_dialogue_ui_trade_choice_keeps_shop_session() -> void:
	var trade := OpenTradeAction.new()
	trade.station_id = &"t8_shop"
	var npc := _setup_npc([_choice("Acheter", [] as Array[Condition], [trade] as Array[Action])] as Array[DialogueChoice])
	var opened: Array = []
	var cb := func(station: StringName, net: StringName) -> void: opened.append([station, net])
	Events.trade_open_requested.connect(cb)
	var ui := _open_ui(npc)
	_choice_buttons(ui)[0].pressed.emit()
	Events.trade_open_requested.disconnect(cb)
	assert_eq(opened, [[&"t8_shop", npc.net_id]])
	assert_false(ui.call(&"is_open"), "le dialogue laisse la place au magasin")
	assert_eq(_player.interactor.get_dialogue_npc_id(), npc.net_id, "session gardée pour le magasin")
	assert_eq(_player.interactor.get_trade_station(), &"t8_shop")


func test_interact_prompt_text() -> void:
	var c := _make_counting(&"t8_prompt", Vector3.ZERO)
	c.prompt = "Ouvrir"
	var p := (load("res://ui/hud/interact_prompt.tscn") as PackedScene).instantiate()
	add_child(p)
	assert_eq(p.get_text(), "")
	p.show_for(c, _player)
	assert_true(String(p.get_text()).ends_with("— Ouvrir"))
	p.show_for(null, _player)
	assert_eq(p.get_text(), "")
