# Rôle : test de contrats — chaque classe, autoload, méthode, signal et champ public d'ARCHI §4 à §15 existe
# avec la bonne arité et la bonne classe de base. Possédé par T0 puis par l'orchestrateur.
# Exécution : lanceur de tests headless.
extends TestCase

const Check := preload("res://tests/contracts/contract_check.gd")


func _expect_api(obj: Object, label: String, methods: Array, signals: Array, props: Array) -> void:
	for e: String in Check.api(obj, label, methods, signals, props):
		fail(e)


var _made: Array[Node] = []


## Instancie un composant hors de l'arbre (pas de _ready) ; libéré dans after_each.
func _node(script: GDScript) -> Node:
	var n: Node = script.new()
	_made.append(n)
	return n


func after_each() -> void:
	for n in _made:
		n.free()
	_made.clear()


# --- Autoloads (§4) -----------------------------------------------------------------------------

func test_autoload_order() -> void:
	var expected: Array[String] = ["Events", "Db", "Net", "Game", "WorldState", "Quests", "Save", "Settings"]
	var names: Array[String] = []
	for c in get_tree().root.get_children():
		names.append(String(c.name))
	assert_eq(names.slice(0, 8), expected, "autoloads dans l'ordre d'ARCHI §4")


func test_events() -> void:
	_expect_api(Events, "Events", ["emit_game:3", "set_ui_blocking:2", "is_ui_blocking:0", "clear_ui_blocking:0"], [
		"game_event:3", "toast:1", "interact_target_changed:1", "dialogue_open_requested:2", "dialogue_closed:0",
		"trade_open_requested:2", "ui_blocking_changed:1", "card_obtained_local:2", "quest_log_changed:0",
		"death_screen_requested:1", "death_screen_closed:0", "respawn_refused:1", "book_completed_local:0", "target_changed:1",
		"ui_close_requested:0", "options_open_requested:0"], [])


func test_db() -> void:
	_expect_api(Db, "Db", [
		"card:1", "npc:1", "dialogue:1", "quest:1", "recipe:1", "monster:1", "world:0", "all_cards:0",
		"numbered_cards:0", "all_quests:0", "recipes_for:1", "validate:0",
		"register_test_def:1", "clear_test_defs:0"], [], [])


func test_net() -> void:
	_expect_api(Net, "Net", [
		"start_solo:0", "host:1", "join:2", "leave:0", "is_active:0", "is_server:0", "is_dedicated:0",
		"local_id:0", "sender_id:0", "get_peer_info:1", "get_player_name:0", "set_player_name:1"],
		["session_started:1", "session_ended:1", "peer_joined:2", "peer_left:1"], [])
	assert_eq(Net.DEFAULT_PORT, 24565)
	assert_eq(Net.MAX_PLAYERS, 16)


func test_game() -> void:
	_expect_api(Game, "Game", [
		"get_world:0", "get_player:1", "get_players:0", "get_local_player:0", "server_time:0", "time_of_day:0",
		"is_night:0", "weather_state:0", "get_context:1", "set_time_of_day:1", "spawn_entity:3", "get_entity:1", "net_id_of:1", "despawn_entity:1", "notify:2", "open_trade:3"],
		["player_spawned:1", "player_despawned:1", "local_player_ready:1"], [])


func test_settings() -> void:
	_expect_api(Settings, "Settings", [
		"get_remappable_actions:0", "get_action_label:1", "get_binding_text:1", "rebind:2", "reset_defaults:0"],
		["bindings_changed:0"], [])


func test_world_state() -> void:
	_expect_api(WorldState, "WorldState", [
		"id_for:1", "register:2", "unregister:1", "find:1", "get_state:2", "set_state:2", "to_dict:0", "from_dict:1"],
		["state_changed:2"], [])


func test_quests() -> void:
	_expect_api(Quests, "Quests", [
		"start_quest:2", "get_state:2", "get_progress:2", "to_dict:1", "from_dict:2", "forget:1", "get_local_log:0"],
		["quest_started:2", "quest_progressed:4", "quest_completed:2"], [])


func test_save() -> void:
	_expect_api(Save, "Save", ["load_world:0", "load_player:1", "save_player:1", "save_all:0"], [], [])
	assert_eq(Save.VERSION, 1)


# --- Resources (§5) -----------------------------------------------------------------------------

func test_card_defs() -> void:
	_expect_api(CardDef.new(), "CardDef", [], [], [
		"id", "number", "display_name", "description", "rank", "category", "icon", "tags", "stack_max", "use_mode", "targeting",
		"homing", "range_m", "cooldown_s", "charges", "lifetime_s", "lifetime_while_equipped", "use_conditions", "effects", "equip_slot", "weapon",
		"stat_mods", "held_visual"])
	assert_eq(CardDef.new().number, -1, "carte libre par défaut")
	assert_eq(CardDef.new().category, &"special")
	assert_eq(CardDef.UseMode.EQUIP, 2)
	assert_eq(CardDef.Targeting.AIM, 2)
	assert_false(CardDef.new().homing, "visée libre par défaut (§11.1)")
	assert_eq(CardDef.Slot.GLOVES, 7)
	assert_eq(CardDef.Slot.size(), 8)
	_expect_api(WeaponDef.new(), "WeaponDef", [], [], ["damage", "reach_m", "swing_s"])
	_expect_api(CardAmount.new(), "CardAmount", [], [], ["card_id", "count"])
	_expect_api(CardEffect.new(), "CardEffect", ["apply:1", "can_apply:1"], [], [])


func test_effects() -> void:
	var specs: Array = [
		[SpawnProjectileEffect, ["scene_path", "speed", "damage", "gravity", "extra_tags", "explosion_radius", "explosion_damage"]],
		[SpawnAtTargetEffect, ["scene_path", "offset", "params"]],
		[HealEffect, ["amount"]],
		[BuffEffect, ["stat", "amount", "duration_s"]],
		[GiveCardEffect, ["card_id", "count"]],
		[ReturnEffect, []],
	]
	for spec: Array in specs:
		var fx: Resource = (spec[0] as GDScript).new()
		assert_true(fx is CardEffect, "%s hérite de CardEffect" % [fx.get_script().resource_path])
		_expect_api(fx, fx.get_script().resource_path.get_file(), ["apply:1"], [], spec[1])


func test_conditions_and_actions() -> void:
	_expect_api(Condition.new(), "Condition", ["_is_met:1", "check:1", "all_met:2"], [], ["negate"])
	_expect_api(Action.new(), "Action", ["execute:1", "can_execute:1"], [], [])
	var conds: Array = [
		[HasCardCondition, ["card_id", "count"]],
		[EquippedTagCondition, ["tag"]],
		[QuestStateCondition, ["quest_id", "state"]],
		[ContextCondition, ["time", "site", "area", "weather"]],
	]
	for spec: Array in conds:
		var c: Resource = (spec[0] as GDScript).new()
		assert_true(c is Condition, "%s hérite de Condition" % [c.get_script().resource_path])
		_expect_api(c, c.get_script().resource_path.get_file(), ["_is_met:1", "check:1"], [], spec[1])
	assert_eq(ContextCondition.TimeOfDay.NIGHT, 2)
	var actions: Array = [
		[GiveCardAction, ["card_id", "count"]],
		[TakeCardAction, ["card_id", "count"]],
		[StartQuestAction, ["quest_id"]],
		[OpenTradeAction, ["station_id"]],
		[RestAction, []],
		[EmitEventAction, ["event", "payload"]],
		[ToastAction, ["text"]],
	]
	for spec: Array in actions:
		var a: Resource = (spec[0] as GDScript).new()
		assert_true(a is Action, "%s hérite de Action" % [a.get_script().resource_path])
		_expect_api(a, a.get_script().resource_path.get_file(), ["execute:1"], [], spec[1])


func test_npc_dialogue_quest_recipe_defs() -> void:
	_expect_api(NPCDef.new(), "NPCDef", [], [], ["id", "display_name", "role", "dialogue_id", "visual", "tint"])
	_expect_api(DialogueDef.new(), "DialogueDef", ["get_node_by_id:1"], [], ["id", "start", "nodes"])
	_expect_api(DialogueNode.new(), "DialogueNode", [], [], ["id", "text", "choices"])
	_expect_api(DialogueChoice.new(), "DialogueChoice", [], [], ["text", "next", "conditions", "actions"])
	_expect_api(QuestDef.new(), "QuestDef", [], [], [
		"id", "title", "description", "hidden", "auto_start", "repeatable", "prerequisites", "objectives", "rewards"])
	_expect_api(QuestObjective.new(), "QuestObjective", [], [], ["text", "event", "filters", "conditions", "count"])
	_expect_api(RecipeDef.new(), "RecipeDef", [], [], [
		"id", "display_name", "station", "inputs", "tool_tags", "conditions", "outputs", "hidden"])


func test_monster_defs() -> void:
	_expect_api(MonsterDef.new(), "MonsterDef", [], [], [
		"id", "display_name", "scene_path", "max_hp", "behavior", "move_speed", "aggro_range", "attack_range",
		"attack_damage", "attack_cooldown_s", "default_multiplier", "damage_rules", "loot", "leash_range", "pack_radius",
		"hp_per_extra_player", "loot_share_threshold", "attack_windup_s", "active_range_m", "despawn_delay_s",
		"wander_radius_m", "wander_speed_factor", "rest_min_s", "rest_max_s"])
	assert_eq(MonsterDef.new().attack_windup_s, 0.4)
	var md := MonsterDef.new()
	assert_eq([md.leash_range, md.pack_radius, md.hp_per_extra_player, md.loot_share_threshold], [40.0, 0.0, 0.5, 0.2])
	assert_eq(MonsterDef.Behavior.AGGRESSIVE, 2)
	_expect_api(DamageRule.new(), "DamageRule", [], [], ["zone", "required_tags", "multiplier", "instakill"])
	_expect_api(LootRule.new(), "LootRule", [], [], [
		"card_id", "count_min", "count_max", "chance", "required_tags", "required_zone"])


## Météo (ARCHI §15.1) : schémas, échantillon partagé avec WeatherFx (champs exacts), calcul pur, effets.
func test_weather_contracts() -> void:
	_expect_api(WeatherDef.new(), "WeatherDef", ["states:0"], [], [
		"change_period_s", "blend", "flash_slot_s", "flash_duration_s", "wind_direction", "wind_veer_deg",
		"sunny", "cloudy", "rain", "storm"])
	_expect_api(WeatherStateDef.new(), "WeatherStateDef", [], [], [
		"chance", "cloud_cover", "rain", "storm", "sun_energy", "shadow_opacity", "ambient_energy", "ambient_grey",
		"fog_distance", "wind_strength", "lightning_per_min"])
	var s := WeatherSample.new()
	_expect_api(s, "WeatherSample", [], [], ["state", "cloud_cover", "rain", "storm", "flash", "flash_dir", "wind", "day_amount"])
	assert_eq([s.state, s.cloud_cover, s.rain, s.storm, s.flash, s.flash_dir, s.wind, s.day_amount],
			[&"sunny", 0.0, 0.0, 0.0, 0.0, Vector3.UP, Vector2(1, 0.35), 1.0], "défauts de WeatherSample")
	assert_eq(Weather.STATES, [&"sunny", &"cloudy", &"rain", &"storm"] as Array[StringName])
	var weather_methods: Array[String] = []
	for m: Dictionary in (Weather as GDScript).get_script_method_list():
		weather_methods.append(String(m["name"]))
	for m: String in ["sample_at", "state_at", "mix_at", "intensity_at", "state_for", "current_state"]:
		assert_true(m in weather_methods, "Weather.%s" % m)
	var fx := (load("res://systems/weather/fx/weather_fx.tscn") as PackedScene).instantiate()
	assert_true(fx is WeatherFx and fx is Node3D, "racine de weather_fx.tscn : WeatherFx (Node3D)")
	_expect_api(fx, "WeatherFx", ["setup:2", "apply:2"], [], [])
	fx.free()


func test_world_defs() -> void:
	_expect_api(WorldDef.new(), "WorldDef", ["find_site:1"], [], [
		"seed", "chunk_size", "sea_level", "biomes", "starting_cards", "currency_card", "spawn_site", "day_length_s", "night_fraction", "weather",
		"respawn_timeout_s", "tavern_hp_ratio", "cemetery_hp_ratio"])
	var wd := WorldDef.new()
	assert_eq([wd.respawn_timeout_s, wd.tavern_hp_ratio, wd.cemetery_hp_ratio], [15.0, 1.0, 0.5], "réapparition §8.2")
	_expect_api(BiomeDef.new(), "BiomeDef", [], [], [
		"id", "chunk_rect", "base_height", "height_scale", "noise_frequency", "ground_color", "sites", "roads", "scatter"])
	_expect_api(SiteDef.new(), "SiteDef", [], [], [
		"id", "display_name", "scene_path", "position", "flatten_radius", "load_radius", "is_town", "tavern_offset",
		"cemetery_offset"])
	_expect_api(RoadDef.new(), "RoadDef", [], [], ["points", "width"])
	_expect_api(ScatterRule.new(), "ScatterRule", [], [], [
		"scene_path", "per_chunk", "min_road_distance", "min_site_distance", "salt"])


# --- Types d'exécution (§5.1, §11) --------------------------------------------------------------

func test_runtime_types() -> void:
	_expect_api(CardStack.new(), "CardStack", ["def:0", "to_dict:0", "from_dict:1", "time_left:1", "is_paused:0"], [], [
		"uid", "card_id", "count", "charges_left", "expires_at", "left_s", "in_page"])
	_expect_api(EffectContext.new(), "EffectContext", [], [], [
		"user", "card", "origin", "aim_dir", "target_pos", "target", "locked"])
	assert_eq(EffectContext.new().locked, false)
	_expect_api(DamageInfo.new(), "DamageInfo", ["to_dict:0", "from_dict:1"], [], [
		"amount", "tags", "zone", "source_peer", "source_card", "position"])
	assert_eq(DamageInfo.new().zone, &"body")
	assert_eq([Layers.WORLD, Layers.PLAYER, Layers.MONSTER, Layers.HURTBOX, Layers.INTERACTABLE, Layers.PROJECTILE,
		Layers.NPC, Layers.CAMERA], [1, 2, 4, 8, 16, 32, 64, 128])


# --- Composants (§8 à §15) ----------------------------------------------------------------------

func test_player() -> void:
	var p := _node(Player)
	assert_true(p is CharacterBody3D)
	_expect_api(p, "Player", [
		"is_local:0", "get_eye_position:0", "get_aim:0", "set_input_blocked:1", "teleport:1", "get_stat:2",
		"request_respawn:1", "to_dict:0", "from_dict:1", "play_action:2"], [], [
		"peer_id", "rest_site", "last_town", "cast_card_id", "hurtbox", "health", "book", "equipment", "crafter", "interactor", "melee",
		"camera_rig", "target_selector"])
	assert_eq(Player.WALK_SPEED, 5.0)
	assert_eq(Player.SPRINT_SPEED, 8.0)
	assert_eq(Player.ACTION_HOLD_S, 0.4)
	assert_eq(p.cast_card_id, &"")


func test_book_and_equipment() -> void:
	var b := _node(Book)
	_expect_api(b, "Book", [
		"get_stacks:0", "get_stack:1", "count_of:1", "has_card:2", "has_tag:1", "cooldown_left:1", "get_page:1",
		"get_free_stacks:0", "get_progress:0", "free_slots_left:0", "add_card:3", "remove_card:2", "remove_stack:1",
		"set_open:1", "to_dict:0", "from_dict:1", "request_set_open:1", "request_use:4", "request_discard:2",
		"select_slot:1", "select_step:1", "get_favorites:0", "uid_for_card:1", "use_slot:1", "request_set_favorite:2",
		"room_for:1", "removed_card_id:1", "notify_full:1", "sync_lifetimes:0"],
		["changed:0", "open_changed:1", "selection_changed:1", "favorites_changed:0", "use_result:3", "card_used:1", "progress_changed:2"],
		["completed", "is_open", "selected_slot"])
	assert_eq(Book.FREE_CAPACITY, 45)
	assert_eq(Book.QUICK_SLOTS, 9)
	assert_eq(Book.SOURCE_START, &"start")
	assert_eq(b.selected_slot, 0)
	assert_false("selected_uid" in b, "selected_uid retirée (remplacée par selected_slot)")
	assert_false(b.has_method("select"), "Book.select retirée (remplacée par select_slot)")
	var e := _node(Equipment)
	_expect_api(e, "Equipment", [
		"get_uid:1", "get_card:1", "get_weapon:0", "is_equipped:1", "get_tags:0", "get_stat:2", "toggle:1",
		"unequip_uid:1", "add_buff:3", "to_dict:0", "from_dict:1"], ["changed:0"], ["weapon_card_id"])
	var v := _node(BookVisual)
	assert_true(v is Node3D, "BookVisual est un Node3D")


func test_combat() -> void:
	var h := _node(Health)
	_expect_api(h, "Health", ["apply_damage:1", "heal:1", "is_dead:0", "revive:1", "set_max_hp:2"],
		["hp_changed:2", "damaged:2", "died:1"], ["max_hp", "hp", "default_multiplier", "rules"])
	var hb := _node(Hurtbox)
	assert_true(hb is Area3D)
	_expect_api(hb, "Hurtbox", ["receive_hit:1", "get_entity:0"], [], ["zone", "health_path"])
	var pr := _node(Projectile)
	assert_true(pr is Node3D)
	_expect_api(pr, "Projectile", ["net_setup:1"], [], [])
	var fh := _node(FallingHazard)
	assert_true(fh is Node3D)
	_expect_api(fh, "FallingHazard", ["net_setup:1"], [], [])
	var rules_methods: Array[String] = []
	for md: Dictionary in (CombatRules as GDScript).get_script_method_list():
		rules_methods.append(String(md["name"]))
	assert_true(rules_methods.has("can_hit") and rules_methods.has("body_hurtboxes"), "CombatRules.can_hit / body_hurtboxes (§11)")
	var m := _node(MeleeAttack)
	assert_true(m is Node3D)
	_expect_api(m, "MeleeAttack", ["request_attack:2"], [], [])


func test_interaction() -> void:
	var interactable_api: Array = ["get_prompt:1", "can_interact:1", "interact_local:1", "interact_server:1"]
	var interactable_props: Array = ["prompt", "net_id", "max_distance"]
	var i := _node(Interactable)
	assert_true(i is Area3D)
	_expect_api(i, "Interactable", interactable_api, [], interactable_props)
	var it := _node(Interactor)
	assert_true(it is Node3D)
	_expect_api(it, "Interactor", ["get_target:0", "request_interact:0", "request_dialogue_choice:3",
		"get_dialogue_npc_id:0", "begin_dialogue:2", "get_hint_target:0", "request_end_dialogue:0", "end_dialogue:0",
		"set_trade_station:1", "get_trade_station:0"], ["dialogue_synced:3"], [])
	var npc := _node(NPC)
	assert_true(npc is Interactable)
	_expect_api(npc, "NPC", interactable_api + ["get_def:0"], [], interactable_props + ["npc_id"])
	var g := _node(GatherNode)
	assert_true(g is Interactable)
	_expect_api(g, "GatherNode", interactable_api, [], interactable_props + [
		"kind", "required_tool_tag", "conditions", "duration_s", "respawn_s"])
	var cs := _node(CraftStation)
	assert_true(cs is Interactable)
	_expect_api(cs, "CraftStation", interactable_api, [], interactable_props + ["station"])
	var cr := _node(Crafter)
	_expect_api(cr, "Crafter", ["can_craft:1", "request_craft:2"], ["craft_result:3"], [])


func test_monsters() -> void:
	var m := _node(Monster)
	assert_true(m is CharacterBody3D)
	_expect_api(m, "Monster", [
		"net_setup:1", "get_aim_point:0", "get_body_hurtbox:0", "add_threat:2", "get_threat:1", "get_engaged_peers:0"], [], [
		"def", "health", "net_id", "target_peer", "anim_state"])
	assert_eq(Monster.ATTACK_IMPACT_T, 0.4)
	assert_eq(m.anim_state, &"idle")
	var ts := _node(TargetSelector)
	_expect_api(ts, "TargetSelector", [
		"get_target:0", "get_target_net_id:0", "select_next:1", "select:1", "pick_under_aim:0", "clear:0"],
		["target_changed:1"], [])
	assert_eq(TargetSelector.RANGE_M, 30.0)
	assert_eq(TargetSelector.FOV_DEG, 120.0)
	var s := _node(MonsterSpawner)
	assert_true(s is Marker3D)
	_expect_api(s, "MonsterSpawner", [], [], ["monster_id", "count", "radius", "respawn_s", "only_night"])


func test_world() -> void:
	var w := _node(World)
	assert_true(w is Node3D)
	_expect_api(w, "World", [
		"height_at:2", "snap_to_ground:1", "get_site_position:1", "get_respawn_position:2", "site_at:1", "area_at:1",
		"is_loaded_at:1"], [], [])
	var a := _node(AreaTag)
	assert_true(a is Marker3D)
	_expect_api(a, "AreaTag", [], [], ["area_id", "radius"])
	var gen := WorldGen.new(WorldDef.new())
	_expect_api(gen, "WorldGen", ["height_at:2", "biome_at:2", "road_distance:2", "build_chunk_heights:3"], [], [])
	assert_true(_node(ChunkStreamer) is Node)
	assert_true(_node(CameraRig) is Node3D)
