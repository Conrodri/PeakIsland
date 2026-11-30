# Rôle : tests de T26 — lecteur d'animation du joueur, arme en main, objet tenu pendant un lancer, repos des PNJ (ARCHI §8.3).
# Exécution : lanceur de tests headless, pair hors-ligne (id 1 = serveur ET propriétaire du joueur "1" ; le joueur "2" est distant).
extends TestCase

const PLAYER_SCENE := preload("res://systems/player/player.tscn")
const NPC_SCENE := preload("res://systems/npc/npc.tscn")
const WEAPON_CARDS: Array[StringName] = [&"hache", &"epee_de_fer", &"faux", &"pioche", &"canne_a_peche", &"canne_a_peche_v2", &"torche"]

var _player: Player


## Visuel d'essai : AnimationPlayer (animations demandées) + hand_r (Node3D). Sans l'un ou l'autre selon les options.
func _make_visual(anims: Array[StringName], with_ap: bool = true, with_hand: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "TestVisual"
	if with_ap:
		var ap := AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		var lib := AnimationLibrary.new()
		for a: StringName in anims:
			var anim := Animation.new()
			anim.length = 0.5
			lib.add_animation(a, anim)
		ap.add_animation_library(&"", lib)
		root.add_child(ap)
	if with_hand:
		var hand := Node3D.new()
		hand.name = "hand_r"
		root.add_child(hand)
	return root


func _full_anims() -> Array[StringName]:
	return [&"idle", &"walk", &"sprint", &"cast", &"attack", &"jump", &"death"]


func _new_player(id: String, visual: Node3D) -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.name = id
	var slot := p.get_node("Visual") as Node3D
	for c: Node in slot.get_children():
		slot.remove_child(c)
		c.free()
	if visual != null:
		slot.add_child(visual)
	add_child(p)
	return p


func _ap(p: Player) -> AnimationPlayer:
	return p.get_node("Visual").find_child("AnimationPlayer", true, false) as AnimationPlayer


func _held_scene(label: String) -> PackedScene:
	var n := Node3D.new()
	n.name = label
	var ps := PackedScene.new()
	ps.pack(n)
	n.free()
	return ps


func _card(id: StringName, held: PackedScene, equip: bool = false) -> CardDef:
	var c := CardDef.new()
	c.id = id
	c.display_name = String(id)
	c.held_visual = held
	if equip:
		c.use_mode = CardDef.UseMode.EQUIP
		c.equip_slot = CardDef.Slot.WEAPON
	Db.register_test_def(c)
	return c


func _anchor_names(p: Player) -> Array[String]:
	var out: Array[String] = []
	for c: Node in p.get_node("HandAnchor").get_children():
		if not c.is_queued_for_deletion():
			out.append(String(c.name))
	return out


func before_each() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	cs.shape = box
	cs.position = Vector3(0, -1, 0)
	floor_body.add_child(cs)
	add_child(floor_body)
	_player = _new_player("1", _make_visual(_full_anims()))
	await wait_physics_frames(3)


# --- anim_state ----------------------------------------------------------------------------------

func test_anim_state_plays_on_remote_player() -> void:
	var remote := _new_player("2", _make_visual(_full_anims()))
	await wait_frames(2)
	assert_false(remote.is_local())
	remote.anim_state = &"sprint"
	assert_eq(_ap(remote).current_animation, "sprint")
	assert_eq(_ap(remote).get_animation(&"sprint").loop_mode, Animation.LOOP_LINEAR)
	remote.anim_state = &"walk"
	assert_eq(_ap(remote).current_animation, "walk")
	remote.anim_state = &"idle"
	assert_eq(_ap(remote).get_animation(&"idle").loop_mode, Animation.LOOP_LINEAR)


func test_jump_missing_falls_back_to_idle() -> void:
	var a: Array[StringName] = [&"idle", &"walk", &"sprint", &"cast", &"attack"]
	var p := _new_player("2", _make_visual(a))
	await wait_frames(2)
	p.anim_state = &"jump"
	assert_eq(_ap(p).current_animation, "idle")


func test_death_missing_tilts_visual() -> void:
	var a: Array[StringName] = [&"idle", &"walk", &"sprint", &"cast", &"attack"]
	var p := _new_player("2", _make_visual(a))
	await wait_frames(2)
	p.anim_state = &"death"
	await wait_seconds(0.8)
	assert_true(absf((p.get_node("Visual") as Node3D).rotation.x) > 1.0, "visuel basculé")
	p.anim_state = &"idle"
	await wait_seconds(0.8)
	assert_true(absf((p.get_node("Visual") as Node3D).rotation.x) < 0.01, "visuel redressé")


func test_death_animation_played_when_present() -> void:
	var p := _new_player("2", _make_visual(_full_anims()))
	await wait_frames(2)
	p.anim_state = &"death"
	assert_eq(_ap(p).current_animation, "death")


# --- play_action ---------------------------------------------------------------------------------

func test_play_action_holds_then_returns_to_movement() -> void:
	await wait_frames(2)
	_player.play_action(&"attack")
	assert_eq(_player.anim_state, &"attack")
	assert_eq(_ap(_player).current_animation, "attack")
	await wait_seconds(Player.ACTION_HOLD_S * 0.5)
	assert_eq(_player.anim_state, &"attack", "le déplacement n'écrase pas le geste")
	await wait_seconds(Player.ACTION_HOLD_S * 0.5 + 0.2)
	assert_eq(_player.anim_state, &"idle", "retour à l'état de déplacement")


func test_play_action_again_replays() -> void:
	await wait_frames(2)
	_player.play_action(&"attack")
	await wait_seconds(0.25)
	var pos_before := _ap(_player).current_animation_position
	_player.play_action(&"attack")
	assert_true(_ap(_player).current_animation_position < pos_before, "rejoué depuis le début")
	await wait_seconds(0.25)
	assert_eq(_player.anim_state, &"attack", "le délai repart de zéro")
	await wait_seconds(0.4)
	assert_eq(_player.anim_state, &"idle")


func test_cast_sets_and_clears_cast_card_id() -> void:
	await wait_frames(2)
	_player.play_action(&"cast", &"abc")
	assert_eq(_player.anim_state, &"cast")
	assert_eq(_player.cast_card_id, &"abc")
	await wait_seconds(Player.ACTION_HOLD_S + 0.2)
	assert_eq(_player.cast_card_id, &"")
	assert_eq(_player.anim_state, &"idle")


func test_cast_card_id_is_replicated() -> void:
	var os := _player.get_node("OwnerSync") as MultiplayerSynchronizer
	var found := false
	for path: NodePath in os.replication_config.get_properties():
		if String(path) == ":cast_card_id":
			found = true
			assert_eq(os.replication_config.property_get_replication_mode(path), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	assert_true(found, "cast_card_id publié par OwnerSync")


# --- Book.card_used -----------------------------------------------------------------------------

func test_accepted_card_casts() -> void:
	_card(&"t_spell", null)
	await wait_frames(2)
	_player.book._cl_use_result(1, &"t_spell", true, &"")
	assert_eq(_player.anim_state, &"cast")
	assert_eq(_player.cast_card_id, &"t_spell")


func test_refused_card_does_not_cast() -> void:
	_card(&"t_spell", null)
	await wait_frames(2)
	_player.book._cl_use_result(1, &"t_spell", false, &"cooldown")
	assert_eq(_player.anim_state, &"idle")
	assert_eq(_player.cast_card_id, &"")


func test_equipment_card_does_not_cast() -> void:
	_card(&"t_sword", null, true)
	await wait_frames(2)
	_player.book._cl_use_result(1, &"t_sword", true, &"")
	assert_eq(_player.anim_state, &"idle")
	assert_eq(_player.cast_card_id, &"")


# --- MeleeAttack ---------------------------------------------------------------------------------

func test_request_attack_plays_attack() -> void:
	await wait_frames(2)
	var card := CardDef.new()
	card.id = &"t_arme_attaque"
	card.weapon = WeaponDef.new()
	Db.register_test_def(card)
	_player.book.add_card(card.id, 1)
	_player.equipment._slots[int(CardDef.Slot.WEAPON)] = _player.book.uid_for_card(card.id)
	_player.melee.request_attack(Vector3.FORWARD)
	assert_eq(_player.anim_state, &"attack")


func test_request_attack_without_weapon_plays_nothing() -> void:
	await wait_frames(2)
	_player.melee.request_attack(Vector3.FORWARD)
	assert_eq(_player.anim_state, &"idle", "pas d'animation d'attaque sans arme")


# --- Mort ----------------------------------------------------------------------------------------

func test_death_then_respawn() -> void:
	await wait_frames(2)
	_player._cl_death({"tavern": "", "cemetery": "x", "timeout_s": 15.0})
	await wait_physics_frames(3)
	assert_eq(_player.anim_state, &"death", "le déplacement n'écrase pas la mort")
	_player._cl_respawn(Vector3(0, 1, 0))
	assert_eq(_player.anim_state, &"idle")


# --- Arme en main -------------------------------------------------------------------------------

func test_weapon_instance_follows_weapon_card_id() -> void:
	_card(&"t_axe", _held_scene("HeldAxe"), true)
	_card(&"t_blade", _held_scene("HeldBlade"), true)
	_card(&"t_bare", null, true)
	await wait_frames(2)
	assert_eq(_anchor_names(_player).size(), 0, "rien d'équipé, rien en main")
	_player.equipment.weapon_card_id = &"t_axe"
	await wait_frames(2)
	assert_eq(_anchor_names(_player), ["HeldAxe"] as Array[String])
	_player.equipment.weapon_card_id = &"t_blade"
	await wait_frames(2)
	assert_eq(_anchor_names(_player), ["HeldBlade"] as Array[String])
	_player.equipment.weapon_card_id = &"t_bare"
	await wait_frames(2)
	assert_eq(_anchor_names(_player).size(), 0, "champ held_visual vide : rien")
	_player.equipment.weapon_card_id = &"t_axe"
	await wait_frames(2)
	_player.equipment.weapon_card_id = &""
	await wait_frames(2)
	assert_eq(_anchor_names(_player).size(), 0, "arme retirée")


func test_hand_anchor_follows_hand_r() -> void:
	var hand := _player.get_node("Visual").find_child("hand_r", true, false) as Node3D
	hand.position = Vector3(1.0, 2.0, 3.0)
	await wait_frames(2)
	var anchor := _player.get_node("HandAnchor") as Marker3D
	assert_true(anchor.global_position.distance_to(hand.global_position) < 0.001)
	hand.position = Vector3(-4.0, 0.5, 2.0)
	await wait_frames(2)
	assert_true(anchor.global_position.distance_to(hand.global_position) < 0.001)


func test_cast_held_object_replaces_weapon_then_returns() -> void:
	_card(&"t_axe", _held_scene("HeldAxe"), true)
	_card(&"t_sling", _held_scene("HeldSling"))
	_card(&"t_plain", null)
	await wait_frames(2)
	_player.equipment.weapon_card_id = &"t_axe"
	await wait_frames(2)
	_player.play_action(&"cast", &"t_sling")
	await wait_frames(2)
	assert_eq(_anchor_names(_player), ["HeldSling"] as Array[String])
	await wait_seconds(Player.ACTION_HOLD_S + 0.2)
	assert_eq(_anchor_names(_player), ["HeldAxe"] as Array[String], "l'arme revient")
	_player.play_action(&"cast", &"t_plain")
	await wait_frames(2)
	assert_eq(_anchor_names(_player), ["HeldAxe"] as Array[String], "sans held_visual : l'arme reste")
	await wait_seconds(Player.ACTION_HOLD_S + 0.2)


func test_cast_held_object_on_remote_player() -> void:
	_card(&"t_axe", _held_scene("HeldAxe"), true)
	_card(&"t_sling", _held_scene("HeldSling"))
	var remote := _new_player("2", _make_visual(_full_anims()))
	await wait_frames(2)
	remote.equipment.weapon_card_id = &"t_axe"
	await wait_frames(2)
	remote.cast_card_id = &"t_sling"
	await wait_frames(2)
	assert_eq(_anchor_names(remote), ["HeldSling"] as Array[String])
	remote.cast_card_id = &""
	await wait_frames(2)
	assert_eq(_anchor_names(remote), ["HeldAxe"] as Array[String])
	remote.cast_card_id = &"inconnue"
	await wait_frames(2)
	assert_eq(_anchor_names(remote), ["HeldAxe"] as Array[String], "carte inconnue : l'arme reste")


# --- Visuels incomplets --------------------------------------------------------------------------

func test_visual_without_animation_player_warns_once() -> void:
	var p := _new_player("2", _make_visual([], false, true))
	await wait_frames(2)
	p.anim_state = &"walk"
	p.anim_state = &"idle"
	await wait_frames(3)
	assert_eq(p._warning_count, 1, "un seul avertissement")


func test_visual_without_hand_warns_once() -> void:
	var p := _new_player("2", _make_visual(_full_anims(), true, false))
	await wait_frames(4)
	assert_eq(p._warning_count, 1, "un seul avertissement")
	p.anim_state = &"walk"
	assert_eq(_ap(p).current_animation, "walk", "l'animation marche quand même")


func test_visual_without_required_animation_warns_once() -> void:
	var a: Array[StringName] = [&"idle", &"walk", &"sprint"]
	var p := _new_player("2", _make_visual(a))
	await wait_frames(3)
	p.anim_state = &"cast"
	p.anim_state = &"idle"
	assert_eq(p._warning_count, 1)


# --- Données -------------------------------------------------------------------------------------

func test_weapon_cards_have_loadable_held_visual() -> void:
	for id: StringName in WEAPON_CARDS:
		var def := Db.card(id)
		assert_not_null(def, "carte %s" % id)
		if def == null:
			continue
		assert_not_null(def.held_visual, "held_visual de %s" % id)
		if def.held_visual != null:
			var inst := def.held_visual.instantiate()
			assert_not_null(inst, "instanciation de %s" % id)
			if inst != null:
				inst.free()


# --- PNJ -----------------------------------------------------------------------------------------

func _npc_with(visual: Node3D) -> NPC:
	var ps := PackedScene.new()
	for c: Node in visual.get_children():
		c.owner = visual
	ps.pack(visual)
	visual.free()
	var def := NPCDef.new()
	def.id = &"t_npc"
	def.display_name = "Essai"
	def.visual = ps
	Db.register_test_def(def)
	var npc := NPC_SCENE.instantiate() as NPC
	npc.npc_id = &"t_npc"
	add_child(npc)
	return npc


func test_npc_with_idle_plays_looped() -> void:
	var npc := _npc_with(_make_visual([&"idle"]))
	await wait_frames(2)
	var ap := npc.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_not_null(ap)
	assert_eq(ap.current_animation, "idle")
	assert_true(ap.is_playing())
	assert_eq(ap.get_animation(&"idle").loop_mode, Animation.LOOP_LINEAR)


func test_npc_without_animation_stays_still() -> void:
	var npc := _npc_with(_make_visual([], false, false))
	await wait_frames(2)
	assert_null(npc.find_child("AnimationPlayer", true, false))
	var a: Array[StringName] = [&"walk"]
	var npc2 := _npc_with(_make_visual(a))
	await wait_frames(2)
	var ap := npc2.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_false(ap.is_playing(), "AnimationPlayer sans idle : rien")
