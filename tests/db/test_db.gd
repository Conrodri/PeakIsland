# Rôle : tests de l'autoload Db (T4) : chargement disque, index, accesseurs, validate().
# Exécution : lanceur de tests headless. Chaque test travaille sur une instance neuve de db.gd hors arbre,
# chargée depuis tests/db/fixtures/ : l'autoload Db réel n'est pas touché.
extends TestCase

const MinimalWorld := preload("res://tests/minimal_world.gd")

const VALID_ROOT := "res://tests/db/fixtures/valid"
const FAULTY_ROOT := "res://tests/db/fixtures/faulty"
const BROKEN_ROOT := "user://t4_db_broken"

var db: Node


func before_each() -> void:
	db = _new_db(VALID_ROOT)


func after_each() -> void:
	db.free()


func _new_db(root: String) -> Node:
	var inst: Node = (load("res://core/autoload/db.gd") as GDScript).new()
	inst.call("_reload_from", root)
	return inst


func _validate() -> Array[String]:
	var out: Array[String] = []
	out.assign(db.call("validate"))
	return out


func _with(msgs: Array[String], fragment: String) -> Array[String]:
	var out: Array[String] = []
	for m: String in msgs:
		if m.contains(fragment):
			out.append(m)
	return out


func _card(id: StringName) -> CardDef:
	var c := CardDef.new()
	c.id = id
	c.category = &"material"
	return c


func _register(def: Resource) -> void:
	db.call("register_test_def", def)


# --- Chargement et accesseurs --------------------------------------------------------------------

func test_valid_fixtures_load_and_validate_clean() -> void:
	assert_not_null(db.call("card", &"fx_coin"))
	assert_not_null(db.call("npc", &"fx_npc"))
	assert_not_null(db.call("dialogue", &"fx_talk"))
	assert_not_null(db.call("quest", &"fx_quest"))
	assert_not_null(db.call("recipe", &"fx_recipe"))
	assert_not_null(db.call("monster", &"fx_monster"))
	assert_not_null(db.call("world"))
	assert_eq(_validate(), [] as Array[String], "contenu d'essai valide")


func test_unknown_id_returns_null_and_names_type_and_id() -> void:
	begin_expect_errors()
	assert_null(db.call("card", &"ghost"))
	assert_null(db.call("monster", &"ghost_m"))
	assert_eq(end_expect_errors(2), 2)


func test_numbered_cards_sorted_by_number() -> void:
	var ids: Array[StringName] = []
	for c: CardDef in (db.call("numbered_cards") as Array[CardDef]):
		ids.append(c.id)
	assert_eq(ids, [&"fx_axe", &"fx_trophy", &"fx_amulet"] as Array[StringName])
	assert_eq((db.call("all_cards") as Array[CardDef]).size(), 5)


func test_recipes_and_quests_accessors() -> void:
	assert_eq((db.call("recipes_for", &"fx_station") as Array[RecipeDef]).size(), 1)
	assert_eq((db.call("recipes_for", &"autre") as Array[RecipeDef]).size(), 0)
	assert_eq((db.call("all_quests") as Array[QuestDef]).size(), 1)


func test_missing_root_loads_nothing_without_error() -> void:
	var empty := _new_db("res://tests/db/fixtures/inexistant")
	assert_eq((empty.call("all_cards") as Array[CardDef]).size(), 0)
	empty.free()


func test_remap_suffix_stripped() -> void:
	assert_eq(db.call("_resource_path_of", "res://data/cards", "x.tres.remap"), "res://data/cards/x.tres")
	assert_eq(db.call("_resource_path_of", "res://data/cards", "x.tres"), "res://data/cards/x.tres")
	assert_eq(db.call("_resource_path_of", "res://data/cards", "x.png.import"), "")
	assert_eq(db.call("_resource_path_of", "res://data/cards", "x.uid"), "")


func test_test_overlay_wins_over_disk() -> void:
	var c := _card(&"fx_coin")
	c.display_name = "remplacée"
	_register(c)
	assert_eq((db.call("card", &"fx_coin") as CardDef).display_name, "remplacée")


# --- Fautes de chargement ------------------------------------------------------------------------

func test_load_faults_duplicate_wrong_type_empty_id() -> void:
	begin_expect_errors()
	db.call("_reload_from", FAULTY_ROOT)
	end_expect_errors(3)
	var msgs := _validate()
	assert_eq(_with(msgs, "en double").size(), 1, "doublon d'id")
	assert_eq(_with(msgs, "fx_dup").size() >= 1, true)
	assert_eq(_with(msgs, "mauvais type").size(), 1, "mauvais type")
	assert_eq(_with(msgs, "id vide").size(), 1, "id vide")
	assert_not_null(db.call("card", &"fx_dup"), "la première définition reste indexée")


func test_unreadable_file_reported() -> void:
	DirAccess.make_dir_recursive_absolute(BROKEN_ROOT + "/cards")
	var f := FileAccess.open(BROKEN_ROOT + "/cards/bad.tres", FileAccess.WRITE)
	f.store_string("ceci n'est pas une ressource")
	f.close()
	begin_expect_errors()
	db.call("_reload_from", BROKEN_ROOT)
	end_expect_errors(1)
	var msgs := _validate()
	DirAccess.remove_absolute(BROKEN_ROOT + "/cards/bad.tres")
	DirAccess.remove_absolute(BROKEN_ROOT + "/cards")
	DirAccess.remove_absolute(BROKEN_ROOT)
	assert_eq(_with(msgs, "illisible").size(), 1, "fichier illisible")


# --- validate() : une faute, un message ----------------------------------------------------------

func test_dead_card_ref_in_recipe_one_message() -> void:
	var r := RecipeDef.new()
	r.id = &"fx_bad_recipe"
	var a := CardAmount.new()
	a.card_id = &"ghost"
	r.inputs = [a]
	var ok := CardAmount.new()
	ok.card_id = &"fx_amulet"
	r.outputs = [ok]
	_register(r)
	var msgs := _validate()
	assert_eq(msgs.size(), 1, str(msgs))
	assert_true(msgs[0].contains("ghost") and msgs[0].contains("fx_bad_recipe"), str(msgs))


func test_dead_refs_loot_reward_condition_dialogue_next_quest_scene() -> void:
	var m := MonsterDef.new()
	m.id = &"fx_bad_monster"
	m.scene_path = "res://nulle_part.tscn"
	var loot := LootRule.new()
	loot.card_id = &"ghost_loot"
	m.loot = [loot]
	_register(m)

	var q := QuestDef.new()
	q.id = &"fx_bad_quest"
	var give := GiveCardAction.new()
	give.card_id = &"ghost_reward"
	q.rewards = [give]
	var obj := QuestObjective.new()
	obj.event = &"evenement_inconnu"
	q.objectives = [obj]
	var prereq := HasCardCondition.new()
	prereq.card_id = &"ghost_cond"
	q.prerequisites = [prereq]
	_register(q)

	var d := DialogueDef.new()
	d.id = &"fx_bad_dialogue"
	d.start = &"a"
	var n := DialogueNode.new()
	n.id = &"a"
	var ch := DialogueChoice.new()
	ch.text = "go"
	ch.next = &"ghost_node"
	var sq := StartQuestAction.new()
	sq.quest_id = &"ghost_quest"
	ch.actions = [sq]
	n.choices = [ch]
	d.nodes = [n]
	_register(d)

	var npc := NPCDef.new()
	npc.id = &"fx_bad_npc"
	npc.dialogue_id = &"ghost_dialogue"
	_register(npc)

	var msgs := _validate()
	for fragment: String in ["ghost_loot", "ghost_reward", "ghost_cond", "ghost_node", "ghost_quest",
			"ghost_dialogue", "nulle_part", "evenement_inconnu"]:
		assert_eq(_with(msgs, fragment).size(), 1, "%s : %s" % [fragment, msgs])
	assert_eq(msgs.size(), 8, str(msgs))


func test_card_incoherences() -> void:
	var stack := _card(&"fx_bad_stack")
	stack.stack_max = 5
	stack.charges = 3
	var life := _card(&"fx_bad_life")
	life.stack_max = 5
	life.lifetime_s = 30.0
	var paged := _card(&"fx_bad_paged")
	paged.number = 3
	paged.lifetime_s = 10.0
	var equip := _card(&"fx_bad_equip")
	equip.use_mode = CardDef.UseMode.EQUIP
	var weapon := _card(&"fx_bad_weapon")
	weapon.equip_slot = CardDef.Slot.WEAPON
	var cat := _card(&"fx_bad_cat")
	cat.category = &"inconnue"
	var boom := _card(&"fx_bad_boom")
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://main.tscn"
	fx.explosion_radius = 3.0
	boom.effects = [fx]
	for c: CardDef in [stack, life, paged, equip, weapon, cat, boom]:
		_register(c)
	var msgs := _validate()
	assert_eq(_with(msgs, "fx_bad_stack").filter(func(s: String) -> bool: return s.contains("charges")).size(), 1, str(msgs))
	assert_eq(_with(msgs, "fx_bad_life").filter(func(s: String) -> bool: return s.contains("lifetime_s")).size(), 1, str(msgs))
	assert_eq(_with(msgs, "fx_bad_paged").filter(func(s: String) -> bool: return s.contains("numérotée")).size(), 1, str(msgs))
	assert_eq(_with(msgs, "carte EQUIP sans emplacement").size(), 1, str(msgs))
	assert_eq(_with(msgs, "arme sans WeaponDef").size(), 1, str(msgs))
	assert_eq(_with(msgs, "category").size(), 1, str(msgs))
	assert_eq(_with(msgs, "explosion_damage").size(), 1, str(msgs))


func test_lifetime_while_equipped_needs_equippable_timed_card() -> void:
	var food := _card(&"fx_bad_burn_food")      # pas équipable
	food.lifetime_s = 60.0
	food.lifetime_while_equipped = true
	var nolife := _card(&"fx_bad_burn_nolife")  # équipable, mais sans durée
	nolife.use_mode = CardDef.UseMode.EQUIP
	nolife.equip_slot = CardDef.Slot.AMULET
	nolife.lifetime_while_equipped = true
	var ok := _card(&"fx_ok_burn")
	ok.use_mode = CardDef.UseMode.EQUIP
	ok.equip_slot = CardDef.Slot.AMULET
	ok.lifetime_s = 60.0
	ok.lifetime_while_equipped = true
	for c: CardDef in [food, nolife, ok]:
		_register(c)
	var msgs := _validate()
	assert_eq(_with(msgs, "lifetime_while_equipped").size(), 2, str(msgs))
	assert_eq(_with(_with(msgs, "fx_ok_burn"), "lifetime_while_equipped").size(), 0, str(msgs))


func test_homing_needs_instant_aim_card() -> void:
	var self_card := _card(&"fx_bad_homing_self")   # INSTANT sur soi
	self_card.use_mode = CardDef.UseMode.INSTANT
	self_card.targeting = CardDef.Targeting.SELF
	self_card.homing = true
	var ok := _card(&"fx_ok_homing")
	ok.use_mode = CardDef.UseMode.INSTANT
	ok.targeting = CardDef.Targeting.AIM
	ok.homing = true
	for c: CardDef in [self_card, ok]:
		_register(c)
	var msgs := _validate()
	assert_eq(_with(_with(msgs, "fx_bad_homing_self"), "homing (autoguidé)").size(), 1, str(msgs))
	assert_eq(_with(_with(msgs, "fx_ok_homing"), "homing (autoguidé)").size(), 0, str(msgs))


func test_page_numbers_duplicate_and_gap() -> void:
	var dup := _card(&"fx_page_dup")
	dup.number = 1
	_register(dup)
	var far := _card(&"fx_page_far")
	far.number = 7
	_register(far)
	var msgs := _validate()
	assert_eq(_with(msgs, "en double").size(), 1, str(msgs))
	var gap := _with(msgs, "non contigus")
	assert_eq(gap.size(), 1, str(msgs))
	assert_true(gap[0].contains("3") and gap[0].contains("6"), gap[0])


func test_card_without_source_nor_usage() -> void:
	_register(_card(&"fx_orphan"))
	var msgs := _validate()
	assert_eq(_with(msgs, "aucune source").size(), 1, str(msgs))
	assert_eq(_with(msgs, "aucun usage").size(), 1, str(msgs))
	assert_eq(msgs.size(), 2, str(msgs))


func test_missing_world_reported() -> void:
	var no_world := _new_db("res://tests/db/fixtures/inexistant")
	var out: Array[String] = []
	out.assign(no_world.call("validate"))
	no_world.free()
	assert_eq(_with(out, "monde").size(), 1, str(out))


func test_key_tokens_of_dialogues_must_name_input_actions() -> void:
	var d := DialogueDef.new()
	d.id = &"fx_tokens"
	d.start = &"a"
	var n := DialogueNode.new()
	n.id = &"a"
	n.text = "Ouvre le livre avec {key:book_toggle}, puis {key:touche_fantome}."
	var ch := DialogueChoice.new()
	ch.text = "Et {key:choix_fantome} ?"
	n.choices = [ch]
	d.nodes = [n]
	_register(d)
	var msgs := _validate()
	assert_eq(_with(msgs, "touche_fantome").size(), 1, "jeton inconnu dans un texte de nœud : %s" % [msgs])
	assert_eq(_with(msgs, "choix_fantome").size(), 1, "jeton inconnu dans un texte de choix : %s" % [msgs])
	assert_eq(_with(msgs, "book_toggle").size(), 0, "action existante acceptée")
	assert_eq(msgs.size(), 2, str(msgs))


func test_monster_floor_and_heal_delay_checked() -> void:
	var base := db.call("monster", &"fx_monster") as MonsterDef
	var bad := MonsterDef.new()
	bad.id = &"fx_bad_floor"
	bad.scene_path = base.scene_path
	bad.max_hp = 10.0
	bad.min_hp = 10.0            # plancher ≥ PV max : jamais touchable
	bad.heal_after_s = -1.0
	_register(bad)
	var ok := MonsterDef.new()
	ok.id = &"fx_ok_floor"
	ok.scene_path = base.scene_path
	ok.max_hp = 10.0
	ok.min_hp = 1.0
	ok.heal_after_s = 5.0
	_register(ok)
	var msgs := _validate()
	assert_eq(_with(msgs, "fx_bad_floor").filter(func(s: String) -> bool: return s.contains("min_hp")).size(), 1, str(msgs))
	assert_eq(_with(msgs, "fx_bad_floor").filter(func(s: String) -> bool: return s.contains("heal_after_s")).size(), 1, str(msgs))
	assert_eq(_with(msgs, "fx_ok_floor").size(), 0, str(msgs))
	assert_eq(msgs.size(), 2, str(msgs))


# --- T20 : validation étendue (R1 M6, R1 B1, R1 B5, R2 M3, R2 F2) -------------------------------

func _world_with(currency: StringName, spawn: StringName) -> WorldDef:
	return MinimalWorld.make(currency, spawn)


func test_world_currency_default_is_empty_and_required() -> void:
	assert_eq(WorldDef.new().currency_card, &"", "défaut vide (ARCHI §5.7)")
	_register(_world_with(&"", &"fx_town"))
	assert_eq(_with(_validate(), "currency_card").size(), 1)
	_register(_world_with(&"ghost_money", &"fx_town"))
	assert_eq(_with(_validate(), "ghost_money").size(), 1)
	_register(_world_with(&"fx_coin", &"fx_town"))
	assert_eq(_validate(), [] as Array[String])


func test_world_spawn_site_must_exist() -> void:
	_register(_world_with(&"fx_coin", &""))
	assert_eq(_with(_validate(), "spawn_site vide").size(), 1)
	_register(_world_with(&"fx_coin", &"ghost_site"))
	assert_eq(_with(_validate(), "ghost_site").size(), 1)


func test_world_duplicate_site_id() -> void:
	var w := _world_with(&"fx_coin", &"fx_town")
	var twin := SiteDef.new()
	twin.id = &"fx_town"
	w.biomes[0].sites.append(twin)
	_register(w)
	assert_eq(_with(_validate(), "en double").size(), 1)


## T22 : SiteDef.road_access exige une route dans la zone aplanie du lieu, de n'importe quel biome ;
## un lieu qui n'est pas une ville peut en avoir une.
func test_world_road_access_needs_a_road_in_flattened_zone() -> void:
	var w := _world_with(&"fx_coin", &"fx_town")
	var cove := SiteDef.new()
	cove.id = &"fx_cove"
	cove.position = Vector2(300, 300)
	cove.flatten_radius = 20.0
	cove.road_access = true
	var other := BiomeDef.new()
	other.id = &"fx_other"
	other.sites = [cove] as Array[SiteDef]
	w.biomes.append(other)
	_register(w)
	assert_eq(_with(_validate(), "fx_cove").size(), 1, "pas de route : signalé")
	var road := RoadDef.new()
	road.points = PackedVector2Array([Vector2(0, 0), Vector2(300, 285)])   # s'arrête à 15 m du centre, dans la zone
	w.biomes[0].roads = [road] as Array[RoadDef]                         # route déclarée dans un autre biome
	_register(w)
	assert_eq(_validate(), [] as Array[String], "route vers un lieu qui n'est pas une ville : acceptée")
	road.points = PackedVector2Array([Vector2(0, 0), Vector2(300, 270)])   # 30 m : hors de la zone aplanie
	_register(w)
	assert_eq(_with(_validate(), "fx_cove").size(), 1, "route qui n'atteint pas la zone : signalé")


func _recipe_with_condition(cond: Condition) -> RecipeDef:
	var r := RecipeDef.new()
	r.id = &"fx_cond_recipe"
	var o := CardAmount.new()
	o.card_id = &"fx_amulet"
	r.outputs = [o] as Array[CardAmount]
	r.conditions = [cond] as Array[Condition]
	return r


func test_context_condition_site_and_area_must_exist() -> void:
	var c := ContextCondition.new()
	c.site = &"ghost_site"
	c.area = &"ghost_area"
	_register(_recipe_with_condition(c))
	var msgs := _validate()
	assert_eq(_with(msgs, "site inconnu 'ghost_site'").size(), 1, str(msgs))
	assert_eq(_with(msgs, "zone inconnue 'ghost_area'").size(), 1, str(msgs))
	var ok := ContextCondition.new()
	ok.site = &"fx_town"
	_register(_recipe_with_condition(ok))
	assert_eq(_with(_validate(), "fx_cond_recipe").size(), 0)


func test_real_areas_are_read_from_site_scenes() -> void:
	# Db réel : les zones sont déclarées par les AreaTag des scènes de sites (lues sans les instancier).
	var real_db: Node = (load("res://core/autoload/db.gd") as GDScript).new()
	real_db.call("_reload_from", Db.DATA_ROOT)
	var areas: Dictionary = real_db.call("_known_areas")
	real_db.free()
	assert_true(areas.has(&"vieux_chene"), str(areas.keys()))
	assert_true(areas.has(&"cimetiere_blemont"), str(areas.keys()))


func test_quest_state_condition_state_must_be_known() -> void:
	var c := QuestStateCondition.new()
	c.quest_id = &"fx_quest"
	c.state = &"finished"
	_register(_recipe_with_condition(c))
	assert_eq(_with(_validate(), "état 'finished'").size(), 1)


func test_stat_mods_buff_stat_and_rank() -> void:
	var c := _card(&"fx_bad_stat")
	c.stat_mods = {&"speed_of_light": 3.0, &"armor": "beaucoup"}
	c.rank = &"Z"
	var buff := BuffEffect.new()
	buff.stat = &"charisme"
	buff.duration_s = 0.0
	c.effects = [buff] as Array[CardEffect]
	_register(c)
	var msgs := _with(_validate(), "fx_bad_stat")
	assert_eq(_with(msgs, "speed_of_light").size(), 1, str(msgs))
	assert_eq(_with(msgs, "non numérique").size(), 1, str(msgs))
	assert_eq(_with(msgs, "rang 'Z'").size(), 1, str(msgs))
	assert_eq(_with(msgs, "'charisme'").size(), 1, str(msgs))
	assert_eq(_with(msgs, "duration_s").size(), 1, str(msgs))


func test_effects_validate_and_grant_polymorphically() -> void:
	var heal := HealEffect.new()
	heal.amount = 0.0
	assert_eq(heal.validate().size(), 1)
	var give := GiveCardEffect.new()
	give.card_id = &"fx_aa_given"
	give.count = 0
	assert_eq(give.validate().size(), 1)
	assert_eq(give.granted_cards(), [&"fx_aa_given"] as Array[StringName])
	assert_eq(CardEffect.new().granted_cards().size(), 0)
	give.count = 1
	# Un don par effet est une source, même si la carte donnée est évaluée avant la carte qui la donne.
	var giver := _card(&"fx_zz_giver")
	giver.effects = [give] as Array[CardEffect]
	_register(giver)
	_register(_card(&"fx_aa_given"))
	var msgs := _with(_validate(), "fx_aa_given")
	assert_eq(_with(msgs, "aucune source").size(), 0, str(msgs))
	give.card_id = &"ghost_gift"
	assert_eq(_with(_validate(), "ghost_gift").size(), 1)


func test_open_trade_action_station_needs_recipes_and_dialogue() -> void:
	var trade_none := OpenTradeAction.new()
	trade_none.station_id = &"station_sans_recette"
	var trade_empty := OpenTradeAction.new()
	var trade_ok := OpenTradeAction.new()
	trade_ok.station_id = &"fx_station"
	var ch := DialogueChoice.new()
	ch.text = "acheter"
	ch.actions = [trade_none, trade_empty, trade_ok] as Array[Action]
	var n := DialogueNode.new()
	n.id = &"a"
	n.choices = [ch] as Array[DialogueChoice]
	var d := DialogueDef.new()
	d.id = &"fx_shop_dialogue"
	d.start = &"a"
	d.nodes = [n] as Array[DialogueNode]
	_register(d)
	var msgs := _with(_validate(), "fx_shop_dialogue")
	assert_eq(_with(msgs, "station_sans_recette").size(), 1, str(msgs))
	assert_eq(_with(msgs, "station_id vide").size(), 1, str(msgs))
	assert_eq(msgs.size(), 2, str(msgs))
	# Hors dialogue (récompense de quête) : refusé.
	var q := QuestDef.new()
	q.id = &"fx_trade_reward"
	q.rewards = [trade_ok] as Array[Action]
	_register(q)
	assert_eq(_with(_validate(), "hors dialogue").size(), 1)


func test_objective_filters_are_validated() -> void:
	var o := QuestObjective.new()
	o.event = &"npc_talked"
	o.filters = {"npc_id": &"ghost_npc", "quest_id": &"ghost_q", "monster_id": &"ghost_m", "card_id": &"ghost_c",
			"site_id": &"ghost_s", "area_id": &"ghost_a", "kind": &""}
	var q := QuestDef.new()
	q.id = &"fx_filters"
	q.objectives = [o] as Array[QuestObjective]
	_register(q)
	var msgs := _with(_validate(), "fx_filters")
	for fragment: String in ["ghost_npc", "ghost_q", "ghost_m", "ghost_c", "ghost_s", "ghost_a", "filtre 'kind' vide"]:
		assert_eq(_with(msgs, fragment).size(), 1, "%s : %s" % [fragment, msgs])
	o.count = 0
	assert_eq(_with(_validate(), "count 0").size(), 1)


func test_missing_type_dirs_are_reported() -> void:
	var empty := _new_db("res://tests/db/fixtures/inexistant")
	var out: Array[String] = []
	out.assign(empty.call("validate"))
	empty.free()
	assert_eq(_with(out, "dossier de données absent").size(), 6, str(out))
	assert_eq(_with(_validate(), "dossier de données absent").size(), 0, "contenu d'essai complet")
