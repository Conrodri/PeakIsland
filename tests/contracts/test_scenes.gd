# Rôle : test des scènes squelettes figées par T0 (player.tscn §8, world.tscn §15, hud.tscn §9.2, scènes vides,
# visuels de PLAN T11) et des réglages du projet (entrées §8.1, couches §11, Jolt, scène principale).
# Exécution : lanceur de tests headless.
extends TestCase

const VISUALS: Array[String] = [
	"characters/player", "characters/npc_tavernkeeper", "characters/npc_villager", "characters/npc_adventurer",
	"characters/npc_smuggler", "characters/npc_cook", "characters/npc_vendor",
	"monsters/tree_monster", "monsters/cyclops", "monsters/wolf", "monsters/stone_golem", "monsters/wisp",
	"items/book", "items/pebble", "items/boulder", "items/net", "items/axe", "items/fishing_rod", "items/scythe",
	"items/pickaxe", "items/sword", "items/torch", "items/fireball",
	"props/tree", "props/old_oak", "props/rock", "props/wheat", "props/tall_grass", "props/pebble_pile",
	"props/iron_vein", "props/moon_mushroom", "props/fishing_spot", "props/baker_bench", "props/kitchen",
	"props/forge", "props/stonecutter_bench", "props/fusion_altar", "props/market_stall", "props/grave",
	"props/signpost", "props/camp_tent",
	"buildings/house", "buildings/tavern", "buildings/hotel", "buildings/bakery", "buildings/smithy", "buildings/dock",
]


func _instance(path: String) -> Node:
	var ps := load(path) as PackedScene
	assert_not_null(ps, "scène chargeable : " + path)
	if ps == null:
		return null
	return ps.instantiate()


## Vérifie qu'un nœud existe à rel_path sous root et satisfait le test de classe.
func _has(root: Node, rel_path: String, ok: bool, what: String) -> void:
	var n := root.get_node_or_null(rel_path)
	assert_not_null(n, "%s : nœud %s présent" % [root.name, rel_path])
	if n != null:
		assert_true(ok, "%s/%s est %s" % [root.name, rel_path, what])


func test_player_scene() -> void:
	var p := _instance("res://systems/player/player.tscn")
	if p == null:
		return
	assert_true(p is Player, "racine Player")
	var body := p as CharacterBody3D
	assert_eq(body.collision_layer, Layers.PLAYER)
	assert_eq(body.collision_mask, Layers.WORLD | Layers.MONSTER, "le joueur est bloqué par les monstres")
	var shape := (p.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	assert_not_null(shape, "capsule de collision")
	if shape != null:
		assert_eq(shape.radius, 0.35)
		assert_eq(shape.height, 1.8)
	_has(p, "Visual", p.get_node("Visual").scene_file_path == "res://visuals/characters/player.tscn", "le visuel du joueur")
	_has(p, "Hurtbox", p.get_node("Hurtbox") is Hurtbox, "une Hurtbox")
	assert_eq((p.get_node("Hurtbox") as Hurtbox).zone, &"body")
	assert_eq((p.get_node("Hurtbox") as Area3D).collision_layer, Layers.HURTBOX)
	_has(p, "Health", p.get_node("Health") is Health, "un Health")
	_has(p, "Book", p.get_node("Book") is Book, "un Book")
	_has(p, "Equipment", p.get_node("Equipment") is Equipment, "un Equipment")
	_has(p, "Crafter", p.get_node("Crafter") is Crafter, "un Crafter")
	_has(p, "Interactor", p.get_node("Interactor") is Interactor, "un Interactor")
	_has(p, "MeleeAttack", p.get_node("MeleeAttack") is MeleeAttack, "un MeleeAttack")
	_has(p, "TargetSelector", p.get_node("TargetSelector") is TargetSelector, "un TargetSelector")
	_has(p, "BookAnchor", p.get_node("BookAnchor") is Marker3D, "un Marker3D")
	assert_true((p.get_node("BookAnchor") as Node3D).position.is_equal_approx(Vector3(0, 1.25, -0.55)), "BookAnchor en (0, 1.25, -0.55)")
	_has(p, "BookAnchor/BookVisual", p.get_node("BookAnchor/BookVisual") is BookVisual, "un BookVisual")
	_has(p, "HandAnchor", p.get_node("HandAnchor") is Marker3D, "un Marker3D")
	_has(p, "CameraRig", p.get_node("CameraRig") is CameraRig, "un CameraRig")
	_has(p, "CameraRig/SpringArm3D", p.get_node("CameraRig/SpringArm3D") is SpringArm3D, "un SpringArm3D")
	_has(p, "CameraRig/SpringArm3D/Camera3D", p.get_node("CameraRig/SpringArm3D/Camera3D") is Camera3D, "une Camera3D")
	_has(p, "OwnerSync", p.get_node("OwnerSync") is MultiplayerSynchronizer, "un MultiplayerSynchronizer")
	_has(p, "ServerSync", p.get_node("ServerSync") is MultiplayerSynchronizer, "un MultiplayerSynchronizer")
	# Les @onready du contrat se résolvent une fois dans l'arbre.
	p.name = "1"
	add_child(p)
	var pl := p as Player
	assert_not_null(pl.health, "Player.health")
	assert_not_null(pl.book, "Player.book")
	assert_not_null(pl.equipment, "Player.equipment")
	assert_not_null(pl.crafter, "Player.crafter")
	assert_not_null(pl.interactor, "Player.interactor")
	assert_not_null(pl.melee, "Player.melee")
	assert_not_null(pl.camera_rig, "Player.camera_rig")
	assert_not_null(pl.target_selector, "Player.target_selector")


func test_world_scene() -> void:
	var w := _instance("res://systems/world/world.tscn")
	if w == null:
		return
	assert_true(w is World, "racine World")
	_has(w, "Environment", w.get_node("Environment") is WorldEnvironment, "un WorldEnvironment")
	_has(w, "Sun", w.get_node("Sun") is DirectionalLight3D, "une DirectionalLight3D")
	for n: String in ["Chunks", "Sites", "Players", "Entities"]:
		_has(w, n, w.get_node(n) is Node3D, "un Node3D")
	for n: String in ["Players/Spawner", "Entities/Spawner"]:
		_has(w, n, w.get_node(n) is MultiplayerSpawner, "un MultiplayerSpawner")
		assert_eq((w.get_node(n) as MultiplayerSpawner).spawn_path, NodePath(".."), n + " fait apparaître dans son parent")
	_has(w, "ChunkStreamer", w.get_node("ChunkStreamer") is ChunkStreamer, "un ChunkStreamer")
	w.free()


func test_hud_scene() -> void:
	var h := _instance("res://ui/hud/hud.tscn")
	if h == null:
		return
	assert_true(h is CanvasLayer, "racine CanvasLayer")
	var expected := {
		"QuickBar": "res://ui/hud/quick_bar.tscn",
		"TargetFrame": "res://ui/hud/target_frame.tscn",
		"OptionsMenu": "res://ui/options/options_menu.tscn",
		"BookUI": "res://ui/book/book_ui.tscn",
		"DialogueUI": "res://ui/dialogue/dialogue_ui.tscn",
		"TradeUI": "res://ui/trade/trade_ui.tscn",
		"QuestLog": "res://ui/quest_log/quest_log.tscn",
		"InteractPrompt": "res://ui/hud/interact_prompt.tscn",
		"Toast": "res://ui/hud/toast.tscn",
		"DeathScreen": "res://ui/hud/death_screen.tscn",
	}
	for n: String in expected:
		_has(h, n, h.get_node(n).scene_file_path == expected[n], "une instance de " + String(expected[n]))
	h.free()


func test_skeleton_scenes() -> void:
	var scenes := {
		"res://main.tscn": Node,
		"res://systems/npc/npc.tscn": NPC,
		"res://systems/gathering/gather_node.tscn": GatherNode,
		"res://systems/crafting/craft_station.tscn": CraftStation,
		"res://systems/monsters/monster_base.tscn": Monster,
		"res://systems/combat/projectiles/pebble.tscn": Projectile,
		"res://systems/combat/projectiles/boulder.tscn": FallingHazard,
		"res://systems/combat/projectiles/fireball.tscn": Projectile,
		"res://ui/hud/quick_bar.tscn": Control,
		"res://ui/hud/target_frame.tscn": Control,
		"res://ui/options/options_menu.tscn": Control,
		"res://systems/book/book_visual.tscn": BookVisual,
	}
	for path: String in scenes:
		var n := _instance(path)
		if n != null:
			assert_true(is_instance_of(n, scenes[path]), path + " : classe de la racine")
			n.free()
	var mb := _instance("res://systems/monsters/monster_base.tscn")
	if mb != null:
		assert_true(mb.get_node_or_null("Health") is Health, "monster_base.tscn contient Health")
		var body := mb.get_node_or_null("Body") as Hurtbox
		assert_not_null(body, "monster_base.tscn contient Body (Hurtbox)")
		if body != null:
			assert_eq(body.zone, &"body")
			assert_eq(body.health_path, NodePath("../Health"))
			assert_eq(body.collision_layer, Layers.HURTBOX)
			assert_eq(body.get_child_count(), 0, "Body sans forme : chaque monstre hérité fournit la sienne")
		mb.free()


func test_visual_scenes() -> void:
	assert_eq(VISUALS.size(), 47)
	for v in VISUALS:
		var n := _instance("res://visuals/%s.tscn" % v)
		if n != null:
			assert_true(n is Node3D, v + " : racine Node3D")
			n.free()


func test_island_minimal() -> void:
	var w := load("res://data/world/island.tres") as WorldDef
	assert_not_null(w, "island.tres est un WorldDef")
	if w == null:
		return
	assert_eq(w.biomes.size(), 2)
	assert_eq(w.biomes[0].id, &"prairie")
	assert_eq(w.biomes[1].id, &"lande")


func test_project_settings() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://main.tscn")
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")
	var layer_names: Array[String] = ["WORLD", "PLAYER", "MONSTER", "HURTBOX", "INTERACTABLE", "PROJECTILE", "NPC"]
	for i in range(layer_names.size()):
		assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % (i + 1)), layer_names[i])
	assert_not_null(load(ProjectSettings.get_setting("gui/theme/custom")) as Theme, "ui/theme.tres")


func test_input_actions() -> void:
	var keys := {
		"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
		"jump": KEY_SPACE, "sprint": KEY_SHIFT, "interact": KEY_E, "book_browse": KEY_B, "target_next": KEY_TAB,
	}
	for i in range(1, 10):
		keys["card_slot_%d" % i] = KEY_0 + i
	for action: String in keys:
		assert_true(InputMap.has_action(action), "action " + action)
		if not InputMap.has_action(action):
			continue
		var found := false
		for ev in InputMap.action_get_events(action):
			var k := ev as InputEventKey
			if k != null and k.physical_keycode == keys[action] and k.keycode == KEY_NONE:
				found = true
		assert_true(found, "%s sur touche PHYSIQUE %s" % [action, OS.get_keycode_string(keys[action])])
	var buttons := {
		"card_use": MOUSE_BUTTON_LEFT, "attack": MOUSE_BUTTON_LEFT,
		"card_next": MOUSE_BUTTON_WHEEL_DOWN, "card_prev": MOUSE_BUTTON_WHEEL_UP,
		"book_toggle": MOUSE_BUTTON_RIGHT, "target_pick": MOUSE_BUTTON_MIDDLE,
	}
	for action: String in buttons:
		assert_true(InputMap.has_action(action), "action " + action)
		if not InputMap.has_action(action):
			continue
		var found := false
		for ev in InputMap.action_get_events(action):
			var mb := ev as InputEventMouseButton
			if mb != null and mb.button_index == buttons[action]:
				found = true
		assert_true(found, "%s sur bouton de souris %d" % [action, buttons[action]])
	_check_target_prev()
	assert_true(InputMap.has_action("ui_cancel"), "action ui_cancel (Échap)")


## target_prev : Maj + Tab, touche physique Tab avec shift_pressed.
func _check_target_prev() -> void:
	assert_true(InputMap.has_action("target_prev"), "action target_prev")
	if not InputMap.has_action("target_prev"):
		return
	var found := false
	for ev in InputMap.action_get_events("target_prev"):
		var k := ev as InputEventKey
		if k != null and k.physical_keycode == KEY_TAB and k.shift_pressed and k.keycode == KEY_NONE:
			found = true
	assert_true(found, "target_prev sur Maj + Tab physique")
