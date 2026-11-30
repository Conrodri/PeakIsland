# Rôle : tests des lieux (T14) — chaque scène de site se charge ; traçabilité de CARDS §5 (PNJ, stations,
# points de récolte, monstres, zones) ; villes complètes (taverne, cimetière, feux follets, décalages de
# réapparition dégagés, hôtel de Blémont) ; tout est posé sur la zone aplanie ; noms uniques ; disposition d'island.tres ;
# routes (villes reliées par les camps, tout lieu road_access desservi, réseau d'un seul tenant) ; Anse aux Crabes au
# bord de la mer ; lac creusé de Port-Goujon cohérent avec sa scène (plan d'eau, ponton sur pilotis, pêche atteignable depuis le ponton).
# Exécution : lanceur de tests headless, sur le contenu réel (island.tres, data/) : c'est l'objet de la traçabilité.
extends TestCase

const Catalog := preload("res://tests/content_catalog.gd")

const CRAFT_STATIONS: Array[StringName] = [&"baker_bench", &"kitchen", &"forge", &"stonecutter", &"fusion_altar"]
const SHOP_STATIONS: Array[StringName] = [&"shop_marche", &"shop_forge", &"shop_port", &"shop_taverne", &"shop_hotel",
		&"shop_contrebandier"]
const KINDS: Array[StringName] = [&"wheat", &"pebbles", &"tall_grass", &"goujon", &"carpe_doree", &"iron_vein",
		&"moon_mushroom"]
const AREAS: Array[StringName] = [&"cimetiere_blemont", &"cimetiere_port_goujon", &"cimetiere_rocaille", &"vieux_chene"]
const TOWNS: Array[StringName] = [&"blemont", &"port_goujon", &"rocaille"]
## Lieux du catalogue qui doivent rester (un lieu ajouté n'a pas à y figurer : les tests de scène les parcourent tous).
const SITES: Array[StringName] = [&"blemont", &"port_goujon", &"rocaille", &"bois_central", &"camp_ouest", &"camp_est",
		&"carriere", &"antre_cyclope", &"planque_furet", &"cercle_de_pierres", &"vieux_chene", &"anse_aux_crabes"]

## Assez de points pour plusieurs joueurs.
const MIN_NODES := {&"wheat": 12, &"goujon": 6, &"iron_vein": 6, &"pebbles": 8, &"moon_mushroom": 8}
## CARDS §5.4 : [outil équipé, durée (s), réapparition (s), de nuit seulement]
const GATHER_RULES := {
	&"wheat": [&"", 0.0, 60.0, false],
	&"pebbles": [&"", 0.0, 45.0, false],
	&"tall_grass": [&"scythe", 0.0, 60.0, false],
	&"goujon": [&"fishing_rod", 4.0, 0.0, false],
	&"carpe_doree": [&"fishing_rod_v2", 8.0, 120.0, false],
	&"iron_vein": [&"pickaxe", 3.0, 120.0, false],
	&"moon_mushroom": [&"", 0.0, 180.0, true],
}
## CARDS §5.1 / §5.3 : où chaque monstre du catalogue doit être posé. Un monstre ajouté dans data/monsters/ doit seulement être posé quelque part.
const MONSTER_SITES := {&"monstre_arbre": [&"bois_central"], &"loup": [&"bois_central", &"camp_ouest"],
		&"golem_de_pierre": [&"carriere"], &"cyclope": [&"antre_cyclope"],
		&"feu_follet": [&"blemont", &"port_goujon", &"rocaille"], &"pantin": [&"blemont"], &"crabe": [&"anse_aux_crabes"]}
const TAVERN_SCENE := "res://visuals/buildings/tavern.tscn"
const HOTEL_SCENE := "res://visuals/buildings/hotel.tscn"
const CLEARANCE := 0.6           # marge (m) autour d'un corps statique pour un point de réapparition
const OFFSET_EDGE_MARGIN := 2.0  # un point de réapparition reste à cette distance du bord de la zone aplanie
const SPAWN_VIEW_RADIUS := 1.5   # colonne libre autour du point d'apparition : joueur + décalage d'épaule de la caméra
const SPAWN_VIEW_FLOOR := 0.2    # au-dessus des dalles posées au sol
const SPAWN_VIEW_HEIGHT := 3.5   # jusqu'au-dessus de la caméra

var _instances: Array[Node] = []


func after_each() -> void:
	for n in _instances:
		if is_instance_valid(n):
			n.free()
	_instances.clear()


# --- Outils -----------------------------------------------------------------------------------------------

func _site(id: StringName) -> SiteDef:
	return Db.world().find_site(id)


func _all_sites() -> Array[SiteDef]:
	var out: Array[SiteDef] = []
	for b: BiomeDef in Db.world().biomes:
		for s: SiteDef in b.sites:
			out.append(s)
	return out


func _scene(site: SiteDef) -> Node3D:
	var packed := load(site.scene_path) as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate() as Node3D
	if root != null:
		_instances.append(root)
	return root


func _descendants(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in root.get_children():
		out.append(c)
		out.append_array(_descendants(c))
	return out


## Position relative à la racine du site (la scène n'est pas dans l'arbre).
func _local_xform(root: Node, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _local_pos(root: Node, n: Node3D) -> Vector3:
	return _local_xform(root, n).origin


func _of_type(root: Node, script_class: Variant) -> Array[Node]:
	var out: Array[Node] = []
	for n in _descendants(root):
		if is_instance_of(n, script_class):
			out.append(n)
	return out


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Toutes les zones que le contenu de Db désigne (conditions d'usage des cartes, filtres et conditions des quêtes).
func _areas_known_to_db() -> Dictionary:
	var known := {}
	for c: CardDef in Db.all_cards():
		for cond: Condition in c.use_conditions:
			if cond is ContextCondition and (cond as ContextCondition).area != &"":
				known[(cond as ContextCondition).area] = true
	for q: QuestDef in Db.all_quests():
		for o: QuestObjective in q.objectives:
			if o.filters.has("area"):
				known[StringName(str(o.filters["area"]))] = true
			for cond: Condition in o.conditions:
				if cond is ContextCondition and (cond as ContextCondition).area != &"":
					known[(cond as ContextCondition).area] = true
	return known


func _kinds_known_to_db() -> Dictionary:
	var known := {}
	for q: QuestDef in Db.all_quests():
		for o: QuestObjective in q.objectives:
			if o.event == &"gathered" and o.filters.has("kind"):
				known[StringName(str(o.filters["kind"]))] = true
	return known


func _card_tags() -> Dictionary:
	var tags := {}
	for c: CardDef in Db.all_cards():
		for t: StringName in c.tags:
			tags[t] = true
	return tags


## Stations de magasin ouvertes par les dialogues d'un PNJ (OpenTradeAction).
func _shops_of(npc_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var def := Db.npc(npc_id)
	if def == null:
		return out
	var dlg := Db.dialogue(def.dialogue_id)
	if dlg == null:
		return out
	for node: DialogueNode in dlg.nodes:
		for ch: DialogueChoice in node.choices:
			for a: Action in ch.actions:
				if a is OpenTradeAction:
					out.append((a as OpenTradeAction).station_id)
	return out


func _offers_rest(npc_id: StringName) -> bool:
	var def := Db.npc(npc_id)
	if def == null:
		return false
	var dlg := Db.dialogue(def.dialogue_id)
	if dlg == null:
		return false
	for node: DialogueNode in dlg.nodes:
		for ch: DialogueChoice in node.choices:
			for a: Action in ch.actions:
				if a is RestAction:
					return true
	return false


## Vrai si p (repère du site, y = sol) tombe dans un corps statique du site, marge comprise.
## layers : couches des corps qui comptent (WORLD = ce qui gêne le déplacement ; + CAMERA pour un point où la caméra
## doit aussi être libre).
func _blocked(root: Node3D, p: Vector3, layers: int = Layers.WORLD) -> String:
	for n in _descendants(root):
		var cs := n as CollisionShape3D
		if cs == null or not (cs.get_parent() is StaticBody3D):
			continue
		if ((cs.get_parent() as StaticBody3D).collision_layer & layers) == 0:
			continue
		var inv := _local_xform(root, cs).affine_inverse()
		for h: float in [0.3, 1.0, 1.7]:
			var q := inv * Vector3(p.x, p.y + h, p.z)
			if cs.shape is BoxShape3D:
				var half := (cs.shape as BoxShape3D).size * 0.5 + Vector3.ONE * CLEARANCE
				if absf(q.x) <= half.x and absf(q.y) <= half.y and absf(q.z) <= half.z:
					return cs.name
			elif cs.shape is CylinderShape3D:
				var cyl := cs.shape as CylinderShape3D
				if Vector2(q.x, q.z).length() <= cyl.radius + CLEARANCE and absf(q.y) <= cyl.height * 0.5 + CLEARANCE:
					return cs.name
	return ""


# --- Scènes -----------------------------------------------------------------------------------------------

func test_every_site_has_a_loadable_scene() -> void:
	var ids: Array[StringName] = []
	for site in _all_sites():
		ids.append(site.id)
		assert_true(ResourceLoader.exists(site.scene_path), "%s : scène '%s'" % [site.id, site.scene_path])
		var root := _scene(site)
		assert_not_null(root, "%s : la scène s'instancie avec une racine Node3D" % site.id)
	for id in SITES:
		assert_true(ids.has(id), "site %s présent dans island.tres" % id)


func test_node_names_unique_in_each_site() -> void:
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			fail("%s : scène absente" % site.id)
			continue
		var seen := {String(root.name): true}
		var dups: Array[String] = []
		for n in _descendants(root):
			if n.owner != root:
				continue   # nœuds internes des scènes instanciées (visuels)
			if seen.has(String(n.name)):
				dups.append(String(n.name))
			seen[String(n.name)] = true
		assert_eq(dups.size(), 0, "%s : noms en double %s" % [site.id, dups])


func test_static_bodies_are_world_layer() -> void:
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			continue
		for n in _descendants(root):
			if n is StaticBody3D and n.owner == root:
				var b := n as StaticBody3D
				assert_eq(b.collision_layer, Layers.WORLD, "%s/%s : couche WORLD" % [site.id, b.name])
				assert_eq(b.collision_mask, 0, "%s/%s : aucun masque" % [site.id, b.name])
				assert_true(b.get_child_count() > 0 and b.get_child(0) is CollisionShape3D, "%s/%s : forme" % [site.id, b.name])


# --- Traçabilité CARDS §5 ---------------------------------------------------------------------------------

func test_traceability_everything_required_is_placed() -> void:
	var npcs := {}
	var stations := {}
	var kinds := {}
	var monsters := {}
	var areas := {}
	var monster_sites := {}
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			continue
		for n in _of_type(root, NPC):
			npcs[(n as NPC).npc_id] = true
		for n in _of_type(root, CraftStation):
			stations[(n as CraftStation).station] = true
		for n in _of_type(root, GatherNode):
			kinds[(n as GatherNode).kind] = true
		for n in _of_type(root, MonsterSpawner):
			var m := (n as MonsterSpawner).monster_id
			monsters[m] = true
			if not monster_sites.has(m):
				monster_sites[m] = {}
			(monster_sites[m] as Dictionary)[site.id] = true
		for n in _of_type(root, AreaTag):
			areas[(n as AreaTag).area_id] = true
	var npc_ids := Catalog.npc_ids()
	for id in npc_ids:
		assert_true(npcs.has(id), "PNJ %s (data/npcs/) posé dans un lieu : ajoute un NPC avec ce npc_id dans la scène de son lieu" % id)
	assert_eq(npcs.size(), npc_ids.size(), "autant de PNJ posés que de fiches dans data/npcs/, chacun une seule fois")
	for id in CRAFT_STATIONS:
		assert_true(stations.has(id), "station %s posée" % id)
	for id in KINDS:
		assert_true(kinds.has(id), "point de récolte %s posé" % id)
	for id in Catalog.monster_ids():
		assert_true(monsters.has(id), "monstre %s (data/monsters/) posé dans un lieu : ajoute un MonsterSpawner dans la scène de son lieu" % id)
		for where: StringName in MONSTER_SITES.get(id, []):
			assert_true(monster_sites.has(id) and (monster_sites[id] as Dictionary).has(where), "%s posé à %s" % [id, where])
	for id in AREAS:
		assert_true(areas.has(id), "zone %s posée" % id)


func test_nothing_placed_is_unknown_to_db() -> void:
	var known_kinds := _kinds_known_to_db()
	var known_areas := _areas_known_to_db()
	for town in TOWNS:
		known_areas[StringName("cimetiere_" + String(town))] = true   # cimetières : un par ville (ARCHI §8.2)
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			continue
		for n in _of_type(root, NPC):
			var id := (n as NPC).npc_id
			var def := Db.npc(id)
			assert_not_null(def, "%s : PNJ inconnu de Db '%s'" % [site.id, id])
			if def != null:
				assert_not_null(def.visual, "%s : PNJ '%s' sans visuel" % [site.id, id])
				assert_not_null(Db.dialogue(def.dialogue_id), "%s : PNJ '%s' sans dialogue" % [site.id, id])
		for n in _of_type(root, CraftStation):
			var st := (n as CraftStation).station
			assert_true(Db.recipes_for(st).size() > 0, "%s : station sans recette '%s'" % [site.id, st])
		for n in _of_type(root, GatherNode):
			var k := (n as GatherNode).kind
			assert_true(known_kinds.has(k), "%s : récolte '%s' qu'aucune quête cachée n'écoute" % [site.id, k])
		for n in _of_type(root, MonsterSpawner):
			var m := (n as MonsterSpawner).monster_id
			assert_not_null(Db.monster(m), "%s : monstre inconnu de Db '%s'" % [site.id, m])
		for n in _of_type(root, AreaTag):
			var a := (n as AreaTag).area_id
			assert_true(known_areas.has(a), "%s : zone '%s' inconnue du contenu" % [site.id, a])


func test_every_shop_is_reachable_through_a_placed_npc() -> void:
	var shops := {}
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			continue
		for n in _of_type(root, NPC):
			for st in _shops_of((n as NPC).npc_id):
				shops[st] = true
	for st in SHOP_STATIONS:
		assert_true(shops.has(st), "magasin %s ouvert par un PNJ posé" % st)
		assert_true(Db.recipes_for(st).size() > 0, "magasin %s a des recettes" % st)


func test_gather_nodes_follow_cards_rules() -> void:
	var counts := {}
	var tags := _card_tags()
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			continue
		for n in _of_type(root, GatherNode):
			var g := n as GatherNode
			counts[g.kind] = int(counts.get(g.kind, 0)) + 1
			if not GATHER_RULES.has(g.kind):
				fail("%s/%s : kind inattendu '%s'" % [site.id, g.name, g.kind])
				continue
			var rule: Array = GATHER_RULES[g.kind]
			var ctx := "%s/%s (%s)" % [site.id, g.name, g.kind]
			assert_eq(g.required_tool_tag, rule[0], ctx + " : outil")
			assert_eq(g.duration_s, rule[1], ctx + " : durée")
			assert_eq(g.respawn_s, rule[2], ctx + " : réapparition")
			if g.required_tool_tag != &"":
				assert_true(tags.has(g.required_tool_tag), ctx + " : aucune carte ne porte le tag d'outil")
			var night := false
			for c: Condition in g.conditions:
				if c is ContextCondition and (c as ContextCondition).time == ContextCondition.TimeOfDay.NIGHT:
					night = true
			assert_eq(night, rule[3], ctx + " : de nuit seulement")
			assert_true(g.get_child_count() > 0, ctx + " : visuel")
	for k: StringName in MIN_NODES:
		assert_true(int(counts.get(k, 0)) >= int(MIN_NODES[k]), "%s : %d points (au moins %d)" % [k, int(counts.get(k, 0)), MIN_NODES[k]])


# --- Villes -----------------------------------------------------------------------------------------------

func test_towns_have_tavern_cemetery_wisps_and_clear_respawn_points() -> void:
	for id in TOWNS:
		var site := _site(id)
		assert_not_null(site, "ville %s" % id)
		if site == null:
			continue
		assert_true(site.is_town, "%s : is_town" % id)
		var root := _scene(site)
		if root == null:
			fail("%s : scène absente" % id)
			continue
		# Taverne : bâtiment avec corps statique, tavernier qui offre le repos, décalage taverne devant.
		var tavern: Node3D = null
		for n in _descendants(root):
			if n.owner == root and n.scene_file_path == TAVERN_SCENE:
				tavern = n as Node3D
		assert_not_null(tavern, "%s : bâtiment taverne" % id)
		if tavern != null:
			var has_body := false
			for c in tavern.get_children():
				if c is StaticBody3D:
					has_body = true
			assert_true(has_body, "%s : taverne avec corps statique" % id)
			var d := _flat(_local_pos(root, tavern)).distance_to(_flat(site.tavern_offset))
			assert_true(d < 12.0, "%s : décalage taverne devant la taverne (%.1f m)" % [id, d])
		var keeper := false
		for n in _of_type(root, NPC):
			var npc := n as NPC
			var def := Db.npc(npc.npc_id)
			if def != null and def.role == &"tavernkeeper" and _offers_rest(npc.npc_id):
				if _flat(_local_pos(root, npc)).distance_to(_flat(site.tavern_offset)) < 10.0:
					keeper = true
		assert_true(keeper, "%s : tavernier qui offre le repos, près de la taverne" % id)
		# Cimetière : zone, feux follets de nuit dans la zone, décalage cimetière dans la zone.
		var cem: AreaTag = null
		for n in _of_type(root, AreaTag):
			if (n as AreaTag).area_id == StringName("cimetiere_" + String(id)):
				cem = n as AreaTag
		assert_not_null(cem, "%s : AreaTag cimetiere_%s" % [id, id])
		if cem != null:
			var c := _flat(_local_pos(root, cem))
			assert_true(c.distance_to(_flat(site.cemetery_offset)) <= cem.radius, "%s : décalage cimetière dans la zone" % id)
			var wisps := false
			for n in _of_type(root, MonsterSpawner):
				var sp := n as MonsterSpawner
				if sp.monster_id == &"feu_follet" and sp.only_night and _flat(_local_pos(root, sp)).distance_to(c) <= cem.radius:
					wisps = true
			assert_true(wisps, "%s : spawner de feux follets only_night dans le cimetière" % id)
		# Décalages posés au sol, sur la zone aplanie, sur un emplacement dégagé.
		for kind: String in ["taverne", "cimetière"]:
			var off: Vector3 = site.tavern_offset if kind == "taverne" else site.cemetery_offset
			assert_eq(off.y, 0.0, "%s : décalage %s au niveau du sol" % [id, kind])
			assert_true(_flat(off).length() <= site.flatten_radius - OFFSET_EDGE_MARGIN, "%s : décalage %s sur la zone aplanie" % [id, kind])
			var hit := _blocked(root, off)
			assert_eq(hit, "", "%s : décalage %s dégagé (bloqué par %s)" % [id, kind, hit])


func test_blemont_has_its_hotel() -> void:
	var root := _scene(_site(&"blemont"))
	assert_not_null(root)
	if root == null:
		return
	var hotel := false
	for n in _descendants(root):
		if n.owner == root and n.scene_file_path == HOTEL_SCENE:
			hotel = true
	assert_true(hotel, "Blémont : hôtel")
	var honorine := false
	for n in _of_type(root, NPC):
		if (n as NPC).npc_id == &"honorine":
			honorine = true
	assert_true(honorine, "Blémont : Honorine tient l'hôtel")


func test_spawn_point_of_blemont_is_clear() -> void:
	# Le joueur apparaît au centre du site d'apparition : aucun corps statique (déplacement ou caméra) à cet endroit,
	# et aucun décor visible dans la colonne du joueur et de sa caméra d'épaule. Vu en G2 : le joueur apparaissait
	# dans le mât de mai de Blémont, sans collision, la caméra prise dans le mât et ses rubans.
	var root := _scene(_site(Db.world().spawn_site))
	assert_not_null(root)
	if root == null:
		return
	assert_eq(_blocked(root, Vector3.ZERO, Layers.WORLD | Layers.CAMERA), "", "centre de %s dégagé" % Db.world().spawn_site)
	var column := AABB(Vector3(-SPAWN_VIEW_RADIUS, SPAWN_VIEW_FLOOR, -SPAWN_VIEW_RADIUS),
			Vector3(SPAWN_VIEW_RADIUS * 2.0, SPAWN_VIEW_HEIGHT - SPAWN_VIEW_FLOOR, SPAWN_VIEW_RADIUS * 2.0))
	for n in _descendants(root):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := _local_xform(root, mi) * mi.mesh.get_aabb()
		assert_false(box.intersects(column), "décor « %s » dans la colonne d'apparition (%s)" % [mi.name, box])


func test_market_stall_stops_the_camera_only() -> void:
	# Parasol d'étal : arrête la caméra (couche CAMERA, dans le masque du SpringArm3D) sans gêner le déplacement.
	var stall := (load("res://visuals/props/market_stall.tscn") as PackedScene).instantiate()
	_instances.append(stall)
	var bodies := stall.find_children("*", "StaticBody3D", true, false)
	assert_eq(bodies.size(), 1, "un corps qui arrête la caméra")
	if bodies.size() == 1:
		var body := bodies[0] as StaticBody3D
		assert_eq(body.collision_layer, Layers.CAMERA)
		assert_eq(body.collision_mask, 0)
	var player := (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	_instances.append(player)
	assert_true((player.collision_mask & Layers.CAMERA) == 0, "le joueur traverse la couche CAMERA")
	var arm := player.get_node("CameraRig/SpringArm3D") as SpringArm3D
	assert_eq(arm.collision_mask, Layers.WORLD | Layers.CAMERA, "le SpringArm3D s'arrête sur WORLD et CAMERA")


# --- Sol -----------------------------------------------------------------------------------------------------

func test_gameplay_nodes_stand_on_flattened_ground() -> void:
	var gen := WorldGen.new(Db.world())
	for site in _all_sites():
		var root := _scene(site)
		if root == null:
			continue
		var centre_h := gen.height_at(site.position.x, site.position.y)
		var nodes: Array[Node] = []
		for cls: Variant in [NPC, GatherNode, CraftStation, MonsterSpawner, AreaTag]:
			nodes.append_array(_of_type(root, cls))
		for n in nodes:
			var p := _local_pos(root, n as Node3D)
			var ctx := "%s/%s" % [site.id, n.name]
			assert_true(_flat(p).length() <= site.flatten_radius - 1.0, ctx + " : dans la zone aplanie (%.1f m)" % _flat(p).length())
			var ground := gen.height_at(site.position.x + p.x, site.position.y + p.z)
			assert_true(centre_h + p.y >= ground - 0.05, ctx + " : pas sous le terrain (%.2f < %.2f)" % [centre_h + p.y, ground])
			if n is NPC:
				assert_true(absf(centre_h + p.y - ground) < 0.05, ctx + " : PNJ posé sur le sol")


# --- island.tres ------------------------------------------------------------------------------------------

func test_island_layout() -> void:
	var w := Db.world()
	assert_eq(w.spawn_site, &"blemont")
	var start := {}
	for a: CardAmount in w.starting_cards:
		start[a.card_id] = a.count
	assert_eq(start, {&"caillou": 10, &"rocher": 3, &"jenny": 20}, "cartes de départ")
	# Distances entre villes.
	for i in range(TOWNS.size()):
		for j in range(i + 1, TOWNS.size()):
			var d := _site(TOWNS[i]).position.distance_to(_site(TOWNS[j]).position)
			assert_true(d >= 570.0 and d <= 630.0, "%s – %s : %.1f m" % [TOWNS[i], TOWNS[j], d])
	# Zones aplanies disjointes (raccords compris) : chaque site reste plat.
	var sites := _all_sites()
	for i in range(sites.size()):
		for j in range(i + 1, sites.size()):
			var a := sites[i]
			var b := sites[j]
			var d := a.position.distance_to(b.position)
			assert_true(d >= a.flatten_radius + b.flatten_radius + WorldGen.FLATTEN_BLEND,
					"%s – %s : zones aplanies qui se chevauchent (%.1f m)" % [a.id, b.id, d])
			assert_true(a.load_radius > a.flatten_radius, "%s : load_radius > flatten_radius" % a.id)


func _all_roads() -> Array[RoadDef]:
	var roads: Array[RoadDef] = []
	for b: BiomeDef in Db.world().biomes:
		roads.append_array(b.roads)
	return roads


func _road_dist(p: Vector2, road: RoadDef) -> float:
	var best := INF
	if road.points.size() == 1:
		best = p.distance_to(road.points[0])
	for i in range(road.points.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, road.points[i], road.points[i + 1])))
	return best


## Les trois villes sont reliées deux à deux, par les camps ; d'autres routes (vers un lieu qui n'est pas une ville)
## sont permises (T22).
func test_roads_link_towns_through_camps() -> void:
	var by_ends := {}
	for r in _all_roads():
		var ends: Array[String] = []
		for id in TOWNS:
			var p := _site(id).position
			if r.points[0].distance_to(p) < 0.5 or r.points[r.points.size() - 1].distance_to(p) < 0.5:
				ends.append(String(id))
		ends.sort()   # ordre alphabétique (sur des String : un tri de StringName ne l'est pas)
		if ends.size() == 2:
			by_ends["%s|%s" % ends] = r
	assert_eq(by_ends.size(), 3, "les trois paires de villes sont reliées")
	var expect := {"blemont|rocaille": &"camp_ouest", "port_goujon|rocaille": &"camp_est"}
	for key: String in expect:
		assert_true(by_ends.has(key), "route %s" % key)
		if not by_ends.has(key):
			continue
		var camp := _site(expect[key])
		var best := _road_dist(camp.position, by_ends[key] as RoadDef)
		assert_true(best < 0.5, "la route %s passe par %s (%.1f m)" % [key, camp.id, best])


## T22 : règle générale des routes. Chaque bout de route aboutit dans la zone aplanie d'un lieu (ville ou non) ou sur
## une autre route ; le réseau est d'un seul tenant ; tout lieu road_access est desservi par ce réseau.
func test_roads_reach_sites_that_ask_for_one() -> void:
	var roads := _all_roads()
	var sites := _all_sites()
	assert_true(roads.size() >= 4, "les trois routes entre villes et celle de l'Anse aux Crabes")
	# Graphe : deux routes sont liées si un bout de l'une est sur l'autre.
	var links: Array[Array] = []
	for i in range(roads.size()):
		links.append([])
	for i in range(roads.size()):
		var r := roads[i]
		assert_true(r.points.size() >= 2, "route %d : au moins deux points" % i)
		for end: Vector2 in [r.points[0], r.points[r.points.size() - 1]]:
			var ok := false
			for s in sites:
				ok = ok or end.distance_to(s.position) <= s.flatten_radius
			for j in range(roads.size()):
				if j != i and _road_dist(end, roads[j]) < 0.5:
					ok = true
					links[i].append(j)
					links[j].append(i)
			assert_true(ok, "route %d : le bout %s n'aboutit ni à un lieu ni à une route" % [i, end])
	var seen := {0: true}
	var todo: Array[int] = [0]
	while not todo.is_empty():
		for j: int in links[todo.pop_back()]:
			if not seen.has(j):
				seen[j] = true
				todo.append(j)
	assert_eq(seen.size(), roads.size(), "réseau de routes d'un seul tenant")
	var served := 0
	for s in sites:
		if not s.road_access:
			continue
		served += 1
		var best := INF
		for r in roads:
			best = minf(best, _road_dist(s.position, r))
		assert_true(best <= s.flatten_radius, "%s (road_access) : une route entre dans la zone aplanie (%.1f m)" % [s.id, best])
	assert_true(_site(&"anse_aux_crabes").road_access, "l'Anse aux Crabes, qui n'est pas une ville, a sa route")
	assert_false(_site(&"anse_aux_crabes").is_town)
	assert_eq(served, 6, "trois villes, deux camps, l'Anse aux Crabes")


## T22 : l'Anse aux Crabes est au bord de la mer : sa grève (côté +z de la scène, celui des crabes) donne sur l'eau
## à quelques mètres du bord de la zone aplanie, et sa zone aplanie reste au-dessus de la mer.
func test_anse_aux_crabes_is_by_the_sea() -> void:
	var w := Db.world()
	var gen := WorldGen.new(w)
	var site := _site(&"anse_aux_crabes")
	var c := site.position
	assert_true(gen.height_at(c.x, c.y) > w.sea_level + 2.0, "zone aplanie au-dessus de la mer")
	var sea_at := INF
	for d in range(0, 80):
		if gen.height_at(c.x, c.y + d) < w.sea_level:
			sea_at = d
			break
	assert_true(sea_at <= site.flatten_radius + 25.0, "la mer à %.0f m au sud du centre (zone aplanie : %.0f m)" % [sea_at, site.flatten_radius])


# --- Lac de Port-Goujon -------------------------------------------------------------------------------------

const WATER_NODE := "Lac"
const PLAYER_RADIUS := 0.35   # capsule du joueur : il ne se tient pas au ras du bord du ponton


## Rectangles du dessus des tabliers (corps statiques « Ponton* » à forme de boîte), en repère du site : [x0, x1, z0, z1, y].
func _decks(root: Node3D) -> Array[Array]:
	var out: Array[Array] = []
	for n in _descendants(root):
		var cs := n as CollisionShape3D
		if cs == null or not (cs.get_parent() is StaticBody3D) or not String(cs.get_parent().name).begins_with("Ponton"):
			continue
		if not (cs.shape is BoxShape3D):
			continue
		var xf := _local_xform(root, cs)
		if absf(xf.basis.y.y - 1.0) > 0.001:
			continue   # rampe inclinée : pas un tablier
		var half := (cs.shape as BoxShape3D).size * 0.5
		out.append([xf.origin.x - half.x, xf.origin.x + half.x, xf.origin.z - half.z, xf.origin.z + half.z, xf.origin.y + half.y])
	return out


func test_port_goujon_lake_pier_and_fishing_are_coherent() -> void:
	var site := _site(&"port_goujon")
	assert_eq(site.lakes.size(), 1, "Port-Goujon : un lac (SiteDef.lakes)")
	if site.lakes.size() != 1:
		return
	var lake := site.lakes[0]
	var root := _scene(site)
	assert_not_null(root)
	if root == null:
		return
	var gen := WorldGen.new(Db.world())
	var centre_h := gen.height_at(site.position.x, site.position.y)
	var ground := func(p: Vector3) -> float: return gen.height_at(site.position.x + p.x, site.position.y + p.z) - centre_h
	# Le plan d'eau de la scène recouvre exactement la rive du lac.
	var water := root.get_node_or_null(WATER_NODE) as MeshInstance3D
	assert_not_null(water, "plan d'eau « %s »" % WATER_NODE)
	if water == null:
		return
	var cyl := water.mesh as CylinderMesh
	var wpos := water.position
	assert_true(_flat(wpos).distance_to(lake.offset) < 0.5, "plan d'eau centré sur le lac")
	assert_true(absf(cyl.top_radius * water.scale.x - lake.radii.x) < 0.5 and absf(cyl.top_radius * water.scale.z - lake.radii.y) < 0.5,
			"plan d'eau = rive du lac (%.1f × %.1f)" % [cyl.top_radius * water.scale.x, cyl.top_radius * water.scale.z])
	var surface := wpos.y
	assert_true(surface > 0.0, "surface au-dessus du sol aplani")
	assert_true(surface - float(ground.call(Vector3(lake.offset.x, 0, lake.offset.y))) >= 2.5, "eau profonde au centre (on n'y patauge plus)")
	# Plus de plage plate posée sur le lac (elle masquerait la profondeur) : le sable est peint par le terrain.
	assert_null(root.get_node_or_null("Plage"), "pas de disque de plage par-dessus le lac")
	# Ponton : tabliers au-dessus de l'eau, pilotis jusqu'au fond.
	var decks := _decks(root)
	assert_true(decks.size() >= 2, "tablier et bout du ponton")
	for d: Array in decks:
		assert_true(float(d[4]) > surface + 0.3, "tablier hors de l'eau (%.2f)" % d[4])
	var piles := root.get_node_or_null("PontonPilotis")
	assert_not_null(piles, "pilotis du ponton")
	if piles != null:
		assert_true(piles.get_child_count() >= 8)
		for pile: Node in piles.get_children():
			var mi := pile as MeshInstance3D
			var p := _local_pos(root, mi)
			var half := (mi.mesh as CylinderMesh).height * 0.5
			assert_true(p.y - half <= float(ground.call(p)), "%s : touche le fond (bas %.2f, fond %.2f)" % [mi.name, p.y - half, ground.call(p)])
			var under := false
			for d: Array in decks:
				if p.x >= float(d[0]) and p.x <= float(d[1]) and p.z >= float(d[2]) and p.z <= float(d[3]) and p.y + half >= float(d[4]) - 0.5:
					under = true
			assert_true(under, "%s : sous un tablier" % mi.name)
	# Pêche : chaque point est sur l'eau profonde et atteignable par un joueur debout sur le ponton.
	var fishing := 0
	for n in _of_type(root, GatherNode):
		var g := n as GatherNode
		if g.kind != &"goujon" and g.kind != &"carpe_doree":
			continue
		fishing += 1
		var p := _local_pos(root, g)
		var ctx := "%s (%s)" % [g.name, g.kind]
		assert_not_null(gen.lake_at(site.position.x + p.x, site.position.y + p.z), ctx + " : dans le lac")
		assert_true(absf(p.y - surface) < 0.05, ctx + " : à la surface de l'eau")
		assert_true(surface - float(ground.call(p)) >= 1.0, ctx + " : au-dessus d'au moins 1 m d'eau")
		var best := INF
		for d: Array in decks:
			var stand := Vector3(clampf(p.x, float(d[0]) + PLAYER_RADIUS, float(d[1]) - PLAYER_RADIUS), float(d[4]),
					clampf(p.z, float(d[2]) + PLAYER_RADIUS, float(d[3]) - PLAYER_RADIUS))
			best = minf(best, stand.distance_to(p))
		assert_true(best <= g.max_distance - 0.3, ctx + " : atteignable depuis le ponton (%.2f m, portée %.1f)" % [best, g.max_distance])
	assert_eq(fishing, 10, "8 goujons + 2 carpes au ponton")
