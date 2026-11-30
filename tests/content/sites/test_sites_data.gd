# Rôle : T20 (R1 M6) — le contenu posé dans les scènes de world/sites/** (y compris les sous-scènes) renvoie à des
# données qui existent : NPC.npc_id, MonsterSpawner.monster_id, CraftStation.station, GatherNode.kind, AreaTag.area_id.
# Exécution : lanceur de tests headless. Les scènes sont instanciées hors arbre (aucun _ready) : seuls les champs exportés sont lus.
extends TestCase

const SITES_DIR := "res://world/sites"

var _scenes: Array[String] = []
var _roots: Array[Node] = []
var _gather_kinds: Dictionary = {}
var _areas: Dictionary = {}


func before_each() -> void:
	_scenes.clear()
	_gather_kinds.clear()
	_areas.clear()
	_collect_scenes(SITES_DIR)
	for path: String in _scenes:
		var packed := load(path) as PackedScene
		assert_not_null(packed, "scène chargeable : %s" % path)
		if packed != null:
			var root := packed.instantiate()
			_roots.append(root)


func after_each() -> void:
	for r: Node in _roots:
		r.free()
	_roots.clear()


func _collect_scenes(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect_scenes(dir_path.path_join(sub))
	for f: String in dir.get_files():
		var name := f.trim_suffix(".remap")
		if name.ends_with(".tscn"):
			_scenes.append(dir_path.path_join(name))


func _walk(node: Node, visit: Callable) -> void:
	visit.call(node)
	for c: Node in node.get_children():
		_walk(c, visit)


func test_sites_directory_has_scenes_and_every_world_site_scene_is_listed() -> void:
	assert_true(_scenes.size() >= 11, "11 scènes de sites au moins (%d)" % _scenes.size())
	for biome: BiomeDef in Db.world().biomes:
		for s: SiteDef in biome.sites:
			assert_true(s.scene_path in _scenes, "scène du site '%s' sous %s : %s" % [s.id, SITES_DIR, s.scene_path])


func test_npcs_monsters_stations_in_site_scenes_exist() -> void:
	var seen := {"npc": 0, "spawner": 0, "station": 0}
	for i in _roots.size():
		var where := _scenes[i]
		_walk(_roots[i], func(n: Node) -> void:
			if n is NPC:
				seen["npc"] += 1
				var id := (n as NPC).npc_id
				assert_true(id != &"", "%s : NPC '%s' sans npc_id" % [where, n.name])
				if id != &"":
					assert_not_null(Db.npc(id), "%s : NPC '%s' : PNJ inconnu '%s'" % [where, n.name, id])
			elif n is MonsterSpawner:
				seen["spawner"] += 1
				var mid := (n as MonsterSpawner).monster_id
				assert_true(mid != &"", "%s : MonsterSpawner '%s' sans monster_id" % [where, n.name])
				if mid != &"":
					assert_not_null(Db.monster(mid), "%s : MonsterSpawner '%s' : monstre inconnu '%s'" % [where, n.name, mid])
			elif n is CraftStation:
				seen["station"] += 1
				var st := (n as CraftStation).station
				assert_true(st != &"", "%s : CraftStation '%s' sans station" % [where, n.name])
				if st != &"":
					assert_true(not Db.recipes_for(st).is_empty(), "%s : CraftStation '%s' : station '%s' sans recette" % [where, n.name, st]))
	assert_true(seen["npc"] > 0 and seen["spawner"] > 0 and seen["station"] > 0, "le parcours a vu du contenu : %s" % [seen])


func test_gather_nodes_and_area_tags_in_site_scenes_are_valid() -> void:
	var tool_tags: Dictionary = {}
	for c: CardDef in Db.all_cards():
		for t: StringName in c.tags:
			tool_tags[t] = true
	for i in _roots.size():
		var where := _scenes[i]
		_walk(_roots[i], func(n: Node) -> void:
			if n is GatherNode:
				var g := n as GatherNode
				assert_true(g.kind != &"", "%s : GatherNode '%s' sans kind" % [where, n.name])
				_gather_kinds[g.kind] = true
				if g.required_tool_tag != &"":
					assert_true(tool_tags.has(g.required_tool_tag), "%s : GatherNode '%s' : aucun carte ne porte le tag outil '%s'" % [where, n.name, g.required_tool_tag])
			elif n is AreaTag:
				var a := (n as AreaTag).area_id
				assert_true(a != &"", "%s : AreaTag '%s' sans area_id" % [where, n.name])
				_areas[a] = true)
	assert_true(not _gather_kinds.is_empty() and not _areas.is_empty(), "le parcours a vu des GatherNode et des AreaTag")


func test_quest_gather_filters_and_context_areas_match_scene_content() -> void:
	# Remplit _gather_kinds / _areas.
	test_gather_nodes_and_area_tags_in_site_scenes_are_valid()
	for q: QuestDef in Db.all_quests():
		for o: QuestObjective in q.objectives:
			if o.event == &"gathered" and o.filters.has("kind"):
				assert_true(_gather_kinds.has(StringName(str(o.filters["kind"]))),
						"quête '%s' : aucun GatherNode de kind '%s'" % [q.id, o.filters["kind"]])
	for c: CardDef in Db.all_cards():
		for cond: Condition in c.use_conditions:
			if cond is ContextCondition and (cond as ContextCondition).area != &"":
				assert_true(_areas.has((cond as ContextCondition).area), "carte '%s' : zone '%s' absente des scènes" % [c.id, (cond as ContextCondition).area])
