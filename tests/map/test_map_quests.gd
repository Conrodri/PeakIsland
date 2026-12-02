# Rôle : tests des repères de quêtes de la carte — points lus dans les vraies scènes de sites (MapPoints : PNJ,
# spawners, points de récolte, sous-scènes de parts/), zones et PNJ de quête (QuestZones) pour les vraies quêtes,
# aucune quête cachée exposée, mini-carte (mise à jour sur quest_log_changed sans redessin superflu, flèche de bord),
# grande carte (noms des PNJ), journal des quêtes (« voir la carte »).
# Exécution : lanceur de tests headless.
extends TestCase

const MinimapScript := preload("res://ui/map/minimap.gd")
const MapUIScript := preload("res://ui/map/map_ui.gd")
const QuestZones := preload("res://ui/map/quest_zones.gd")
const QuestLogScene := preload("res://ui/quest_log/quest_log.tscn")
const QuestLogScript := preload("res://ui/quest_log/quest_log.gd")

static var _real_points: MapPoints   # lecture des scènes de sites faite une seule fois pour tout le fichier

var _nodes: Array[Node] = []


func before_each() -> void:
	Quests._cl_log([])


func after_each() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	Quests._cl_log([])


func _points() -> MapPoints:
	if _real_points == null:
		_real_points = MapPoints.scan(Db.world())
	return _real_points


func _keep(n: Node) -> Node:
	_nodes.append(n)
	add_child(n)
	return n


## Entrée de journal (format de Quests._build_log) pour une vraie quête, objectifs à value.
func _entry(quest_id: StringName, value: int = 0, state: StringName = &"active") -> Dictionary:
	var q := Db.quest(quest_id)
	var objectives: Array[Dictionary] = []
	for o: QuestObjective in q.objectives:
		objectives.append({"text": o.text, "value": value, "count": o.count})
	return {"id": q.id, "title": q.title, "description": q.description, "state": state, "objectives": objectives}


## Position monde (x, z) du nœud at_path de la scène du site, instanciée HORS de l'arbre et posée comme le fait
## ChunkStreamer (transformations locales composées jusqu'à la racine).
func _instanced_pos(site_id: StringName, at_path: String) -> Vector2:
	var site := Db.world().find_site(site_id)
	var root := (load(site.scene_path) as PackedScene).instantiate() as Node3D
	root.position = Vector3(site.position.x, 0.0, site.position.y)
	var n := root.get_node(at_path) as Node3D
	var xform := n.transform
	var p := n.get_parent() as Node3D
	while p != null:
		xform = p.transform * xform
		p = p.get_parent() as Node3D
	root.free()
	return Vector2(xform.origin.x, xform.origin.z)


func _zone_contains(z: Dictionary, p: Vector2) -> bool:
	return (z["pos"] as Vector2).distance_to(p) <= float(z["radius"]) + 0.01


func _zones_of(result: Dictionary, group: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: Dictionary in result["zones"]:
		if z["group"] == group:
			out.append(z)
	return out


# --- MapPoints : vraies scènes de sites ----------------------------------------------------------

func test_points_from_real_sites() -> void:
	var pts := _points()
	var gaspard := pts.find_npc(&"gaspard")
	assert_false(gaspard.is_empty(), "Gaspard (Blémont) lu dans la scène")
	assert_eq(gaspard["site_id"], &"blemont")
	assert_true((gaspard["pos"] as Vector2).is_equal_approx(_instanced_pos(&"blemont", "Gaspard")),
		"Gaspard à sa position monde (scène instanciée pour comparer) : %s" % gaspard["pos"])
	var anselme := pts.find_npc(&"anselme")
	assert_true((anselme["pos"] as Vector2).is_equal_approx(_instanced_pos(&"blemont", "TutorielBlemont/Anselme")),
		"PNJ d'une sous-scène de parts/ : transformations composées")
	var wolves := pts.spawners.filter(func(s: Dictionary) -> bool: return s["monster_id"] == &"loup")
	assert_true(wolves.size() >= 1, "au moins un spawner de loups")
	assert_true(float(wolves[0]["radius"]) > 0.0, "rayon du spawner lu")
	var wheat := pts.gathers.filter(func(g: Dictionary) -> bool: return g["kind"] == &"wheat")
	assert_true(wheat.size() >= 1, "points de récolte de blé")
	var blemont := Db.world().find_site(&"blemont")
	assert_true((wheat[0]["pos"] as Vector2).distance_to(blemont.position) < blemont.flatten_radius,
		"le blé est dans Blémont")
	var pantins := pts.spawners.filter(func(s: Dictionary) -> bool: return s["monster_id"] == &"pantin")
	assert_eq(pantins.size(), 1, "spawner du pantin (sous-scène du tutoriel)")
	for g: Dictionary in pts.gathers:
		assert_true(g["kind"] != &"", "kind toujours renseigné")


func test_every_world_npc_and_hidden_gather_kind_is_found() -> void:
	var pts := _points()
	for site in Db.world().all_sites():
		var packed := load(site.scene_path) as PackedScene
		assert_not_null(packed)
	var kinds: Dictionary = {}
	for g: Dictionary in pts.gathers:
		kinds[g["kind"]] = true
	for q: QuestDef in Db.all_quests():
		if q == null or not q.hidden:
			continue
		for o: QuestObjective in q.objectives:
			if o != null and o.event == &"gathered" and o.filters.has("kind"):
				assert_true(kinds.has(StringName(str(o.filters["kind"]))),
					"au moins un point de récolte pour le kind « %s » de %s" % [o.filters["kind"], q.id])


# --- QuestZones : règles objectif → repère --------------------------------------------------------

func test_wolf_quest_circles_wolf_spawners() -> void:
	var result := QuestZones.compute(_points(), [_entry(&"q_loups")])
	var zones := _zones_of(result, "q_loups:0")
	assert_true(zones.size() >= 1, "au moins une zone de chasse")
	for z in zones:
		assert_eq(z["kind"], QuestZones.KIND_MONSTER)
		assert_eq(z["label"], "Loup")
	for s: Dictionary in _points().spawners:
		if s["monster_id"] == &"loup":
			assert_true(zones.any(func(z: Dictionary) -> bool: return _zone_contains(z, s["pos"])),
				"chaque spawner de loups est dans une zone")
	assert_true(result["objectives"].has("q_loups:0"))


func test_fishing_quest_circles_goujon_nodes() -> void:
	var result := QuestZones.compute(_points(), [_entry(&"q_goujons")])
	var zones := _zones_of(result, "q_goujons:0")
	assert_true(zones.size() >= 1, "au moins une zone de récolte")
	for z in zones:
		assert_eq(z["kind"], QuestZones.KIND_RESOURCE)
		assert_eq(z["label"], Db.card(&"goujon").display_name, "nom de la carte que donne la pêche")
	for g: Dictionary in _points().gathers:
		if g["kind"] == &"goujon":
			assert_true(zones.any(func(z: Dictionary) -> bool: return _zone_contains(z, g["pos"])),
				"chaque point de pêche au goujon est dans une zone")


func test_delivery_quests_show_sources_and_target_npc() -> void:
	var meule := QuestZones.compute(_points(), [_entry(&"q_meule")])
	var wheat := _zones_of(meule, "q_meule:0")
	assert_true(wheat.size() >= 1 and wheat.all(func(z: Dictionary) -> bool: return z["kind"] == QuestZones.KIND_RESOURCE),
		"blé à remettre : zones de récolte du blé (quête cachée de récolte qui le donne)")
	assert_eq(meule["npcs"].get(&"lucette"), QuestZones.NPC_TARGET, "Lucette : à qui remettre")
	var pinces := QuestZones.compute(_points(), [_entry(&"q_pinces")])
	var crabs := _zones_of(pinces, "q_pinces:0")
	assert_true(crabs.size() >= 1 and crabs[0]["kind"] == QuestZones.KIND_MONSTER and crabs[0]["label"] == Db.monster(&"crabe").display_name,
		"pinces : zone des crabes (butin)")
	assert_eq(pinces["npcs"].get(&"noe"), QuestZones.NPC_TARGET)


func test_card_sold_by_merchant_highlights_merchant() -> void:
	var q := QuestDef.new()
	q.id = &"test_q_caillou"
	q.title = "Cailloux"
	var o := QuestObjective.new()
	o.text = "Posséder des cailloux"
	o.event = &"card_obtained"
	o.filters = {"card_id": &"caillou"}
	q.objectives.append(o)
	Db.register_test_def(q)
	var result := QuestZones.compute(_points(), [_entry(&"test_q_caillou")])
	Db.clear_test_defs()
	assert_eq(result["npcs"].get(&"basile"), QuestZones.NPC_TARGET, "Basile vend des cailloux (shop_marche)")
	assert_true(_zones_of(result, "test_q_caillou:0").size() >= 1, "et les tas de cailloux sont entourés")


func test_objective_without_zone_gives_nothing() -> void:
	var courrier := QuestZones.compute(_points(), [_entry(&"q_courrier")])
	assert_eq(_zones_of(courrier, "q_courrier:0").size(), 0, "lettre reçue de Gaspard : aucune zone")
	assert_eq(courrier["npcs"].get(&"orso"), QuestZones.NPC_TARGET, "mais Orso est désigné")
	var q := QuestDef.new()
	q.id = &"test_q_lieu"
	q.title = "Lieu"
	var o := QuestObjective.new()
	o.text = "Aller voir"
	o.event = &"site_entered"
	o.filters = {"site_id": &"blemont"}
	q.objectives.append(o)
	Db.register_test_def(q)
	var result := QuestZones.compute(_points(), [_entry(&"test_q_lieu")])
	Db.clear_test_defs()
	assert_eq(_zones_of(result, "test_q_lieu:0").size(), 0, "objectif sans zone : rien")
	assert_false(result["objectives"].has("test_q_lieu:0"))
	assert_true(QuestZones.compute(null, [_entry(&"q_loups")])["zones"].is_empty(), "sans points : rien")


func test_reached_or_finished_objectives_give_nothing() -> void:
	var reached := QuestZones.compute(_points(), [_entry(&"q_loups", 3)])
	assert_eq(_zones_of(reached, "q_loups:0").size(), 0, "objectif atteint : plus de zone")
	var done := QuestZones.compute(_points(), [_entry(&"q_loups", 3, &"done")])
	assert_true(done["zones"].is_empty(), "quête terminée : plus de zone")


func test_hidden_quests_never_exposed() -> void:
	var empty := QuestZones.compute(_points(), [])
	assert_true(empty["zones"].is_empty(), "journal vide (les quêtes cachées restent sur le serveur) : aucune zone")
	for npc_id: StringName in empty["npcs"]:
		assert_eq(empty["npcs"][npc_id], QuestZones.NPC_OFFER, "seulement des quêtes visibles à prendre")
	var forged := QuestZones.compute(_points(), [_entry(&"qh_ble"), _entry(&"qh_chope")])
	assert_true(forged["zones"].is_empty(), "une quête cachée (même glissée dans le journal) ne donne aucune zone")
	assert_false(forged["npcs"].get(&"gaspard", &"") == QuestZones.NPC_TARGET, "ni de PNJ cible")


func test_offers_follow_the_local_log() -> void:
	var before := QuestZones.compute(_points(), [])
	assert_eq(before["npcs"].get(&"rolan"), QuestZones.NPC_OFFER, "Rolan propose les loups")
	assert_eq(before["npcs"].get(&"marius"), QuestZones.NPC_OFFER, "Marius propose les goujons")
	assert_false(before["npcs"].has(&"basile"), "Basile ne propose rien")
	var after := QuestZones.compute(_points(), [_entry(&"q_loups")])
	assert_false(after["npcs"].get(&"rolan", &"") == QuestZones.NPC_OFFER, "quête prise : plus de « ! »")


func test_merge_circles() -> void:
	var merged := QuestZones.merge_circles([{"pos": Vector2(0, 0), "radius": 5.0}, {"pos": Vector2(10, 0), "radius": 5.0},
		{"pos": Vector2(500, 0), "radius": 5.0}])
	assert_eq(merged.size(), 2, "voisins fondus, lointain à part")
	assert_true(_zone_contains(merged[0], Vector2(-5, 0)) and _zone_contains(merged[0], Vector2(15, 0)), "englobant")


# --- Mini-carte, grande carte, journal -----------------------------------------------------------

## Carte d'essai : petit monde, points faits main (Rolan au centre, Marius très loin à l'est, un spawner de loups).
func _test_map() -> MapData:
	var def := WorldDef.new()
	var biome := BiomeDef.new()
	biome.chunk_rect = Rect2i(0, 0, 4, 4)
	biome.base_height = 6.0
	biome.height_scale = 0.0
	def.biomes.append(biome)
	var data := MapData.build(def, 8.0)
	var pts := MapPoints.new()
	pts.npcs.append({"npc_id": &"rolan", "pos": Vector2(128, 128), "site_id": &"t"})
	pts.npcs.append({"npc_id": &"lucette", "pos": Vector2(900, 128), "site_id": &"t"})
	pts.spawners.append({"monster_id": &"loup", "pos": Vector2(150, 140), "radius": 6.0, "only_night": false, "site_id": &"t"})
	pts.gathers.append({"kind": &"wheat", "pos": Vector2(128, 900), "site_id": &"t"})
	data.points = pts
	return data


func test_minimap_follows_quest_log_without_extra_redraws() -> void:
	var mini: MinimapScript = _keep(MinimapScript.new())
	mini.set_map_data(_test_map())
	var player := _keep(Node3D.new()) as Node3D
	player.global_position = Vector3(128, 6, 128)
	mini.track(player, func() -> float: return 0.0)
	assert_eq(mini.get_zone_marks().size(), 0, "aucune quête : aucune zone")
	var npcs := mini.get_npc_marks()
	assert_eq(npcs.size(), 1, "Rolan dans le cadre, Lucette hors cadre")
	assert_eq(npcs[0]["quest"], QuestZones.NPC_OFFER, "Rolan propose une quête")
	var base := mini.get_redraw_requests()
	Quests._cl_log([_entry(&"q_loups"), _entry(&"q_meule")])
	assert_eq(mini.get_redraw_requests(), base + 1, "quest_log_changed : un seul dessin")
	for i in 5:
		mini._process(0.016)
	assert_eq(mini.get_redraw_requests(), base + 1, "puis plus rien tant que rien ne bouge")
	var zones := mini.get_zone_marks()
	assert_eq(zones.size(), 1, "zone des loups dans le cadre")
	assert_eq(zones[0]["kind"], QuestZones.KIND_MONSTER)
	assert_true(mini.get_npc_marks()[0]["quest"] != QuestZones.NPC_OFFER, "quête prise : Rolan n'a plus de « ! »")
	var edges := mini.get_edge_marks()
	var npc_edges := edges.filter(func(e: Dictionary) -> bool: return e["kind"] == &"npc")
	assert_eq(npc_edges.size(), 1, "Lucette (à qui remettre le blé) hors cadre : une flèche de bord")
	var at: Vector2 = npc_edges[0]["pos"]
	assert_true(at.x > MinimapScript.MAP_SIZE - 20.0 and absf(at.y - MinimapScript.MAP_SIZE * 0.5) < 1.0,
		"au bord est, à hauteur du joueur : %s" % at)
	assert_true((npc_edges[0]["dir"] as Vector2).x > 0.0, "pointe vers l'est")
	assert_true(edges.any(func(e: Dictionary) -> bool: return e["kind"] == QuestZones.KIND_RESOURCE),
		"le champ de blé (au sud, hors cadre) a aussi sa flèche de bord")
	player.global_position = Vector3(900, 6, 128)
	mini._process(0.016)
	assert_eq(mini.get_edge_marks().filter(func(e: Dictionary) -> bool: return e["kind"] == &"npc").size(), 0,
		"Lucette dans le cadre : plus de flèche de bord")
	Quests._cl_log([])
	assert_true(mini.get_zone_marks().is_empty() and mini.get_edge_marks().is_empty(), "journal vidé : plus rien")


func test_big_map_npc_names() -> void:
	var big: MapUIScript = _keep(MapUIScript.new())
	big.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	big.size = Vector2(1280, 720)
	big.set_map_data(_test_map())
	big.open()
	Quests._cl_log([_entry(&"q_meule")])
	var by_id := func(id: StringName) -> Dictionary:
		for n: Dictionary in big.get_npc_marks():
			if n["npc_id"] == id:
				return n
		return {}
	assert_true(by_id.call(&"lucette")["show_name"], "PNJ de quête : toujours nommé")
	assert_eq(by_id.call(&"lucette")["name"], Db.npc(&"lucette").display_name)
	assert_true(by_id.call(&"rolan")["show_name"], "Rolan propose une quête : nommé")
	Quests._cl_log([_entry(&"q_meule"), _entry(&"q_loups")])
	assert_false(by_id.call(&"rolan")["show_name"], "PNJ ordinaire en vue d'ensemble : pas de nom")
	big.set_hover(by_id.call(&"rolan")["pos"])
	assert_true(by_id.call(&"rolan")["show_name"], "survol : nommé")
	big.set_hover(Vector2.INF)
	big.zoom_at(Vector2(640, 360), MapUIScript.NPC_NAMES_DETAIL)
	assert_true(by_id.call(&"rolan")["show_name"], "de près : tous nommés")
	assert_true(big.get_zone_marks().size() >= 2, "zones des loups et du blé")
	big.close()


func test_quest_log_points_to_the_map() -> void:
	var ql: QuestLogScript = _keep(QuestLogScene.instantiate())
	Quests._cl_log([_entry(&"q_loups"), _entry(&"q_courrier")])
	assert_false(_log_text(ql).contains("voir la carte"), "carte pas encore prête : pas d'indication")
	ql.set_map_data(_test_map())
	var text := _log_text(ql)
	assert_true(text.contains("Tuer 3 loups  0/3 (voir la carte)"), text)
	assert_false(text.contains("Orso  0/1 (voir la carte)"), "Orso absent des points d'essai : pas d'indication")


func _log_text(ql: Node) -> String:
	var parts: PackedStringArray = []
	for l: Node in ql.find_children("*", "Label", true, false):
		parts.append((l as Label).text)
	return "\n".join(parts)
