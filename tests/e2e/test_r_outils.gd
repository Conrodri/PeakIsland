# Rôle : scénario (r) — chaque outil sert à quelque chose sur l'île réelle. Pour chaque point de récolte des vraies scènes
# de lieux (chargées par le vrai ChunkStreamer, joueur téléporté) : sans l'outil le point refuse, outil équipé il donne sa
# carte (quête cachée qh_*), durées et réapparitions réelles. La hache coupe du bois ET achève un monstre-arbre pour une
# rondelle ; la torche brûle le monstre-arbre (feu ×3) ; la meule moud sur le vrai établi de Blémont.
# Garde-fou statique : toute carte portant le tag « tool » est exigée par un point de récolte posé, une recette ou un
# butin, et tout type de récolte posé dans un lieu figure dans TOOLS (un outil ajouté sans usage fait échouer le test).
# Exécution : tests (session solo, vrai monde, vrais sites ; IA des monstres coupée, physique du joueur coupée près d'un point).
extends "res://tests/e2e/e2e_base.gd"

const Catalog := preload("res://tests/content_catalog.gd")
const SCENARIO := "r : outils sur l'île réelle"

## Lieu, type de récolte, carte d'outil à équiper (&"" = mains nues), carte obtenue, nombre, de nuit.
const TOOLS: Array[Array] = [
	[&"blemont", &"wheat", &"", &"ble", 1, false],
	[&"blemont", &"tall_grass", &"faux", &"herbe_medicinale", 1, false],
	[&"blemont", &"wood", &"hache", &"buche", 1, false],
	[&"bois_central", &"wood", &"hache", &"buche", 1, false],
	[&"bois_central", &"tall_grass", &"faux", &"herbe_medicinale", 1, false],
	[&"bois_central", &"moon_mushroom", &"", &"champignon_lunaire", 1, true],
	[&"port_goujon", &"goujon", &"canne_a_peche", &"goujon", 1, false],
	[&"port_goujon", &"carpe_doree", &"canne_a_peche_v2", &"carpe_doree", 1, false],
	[&"port_goujon", &"pebbles", &"", &"caillou", 3, false],
	[&"carriere", &"iron_vein", &"pioche", &"minerai_de_fer", 1, false],
	[&"carriere", &"pebbles", &"", &"caillou", 3, false],
	[&"camp_est", &"pebbles", &"", &"caillou", 3, false],
]


## Récolte chaque type prévu pour ce lieu sur un vrai point de sa scène.
func _harvest_site(site_id: StringName) -> void:
	var root := await go_to_site(site_id)
	if root == null:
		return
	calm_monsters()
	var nodes := nodes_of(root, GatherNode)
	for row: Array in TOOLS:
		if row[0] != site_id:
			continue
		var kind: StringName = row[1]
		var tool_card: StringName = row[2]
		var card_id: StringName = row[3]
		var count: int = row[4]
		var night: bool = row[5]
		var node: GatherNode = null
		for n: Node in nodes:
			var g := n as GatherNode
			if g.kind == kind and not g.is_exhausted():
				node = g
				break
		if node == null:
			fail("%s : aucun point « %s » disponible dans la scène" % [site_id, kind])
			continue
		var ctx := "%s/%s (%s)" % [site_id, node.name, kind]
		set_night(night)
		await stand_near(node)
		if tool_card != &"":
			assert_eq(node.required_tool_tag != &"", true, ctx + " : exige un outil")
			if player.equipment.get_weapon() != null and player.equipment.get_weapon().tags.has(node.required_tool_tag):
				pass   # outil déjà en main (même lieu, autre point) : le refus a été vérifié avant
			else:
				assert_false(node.can_interact(player), ctx + " : refusé sans l'outil")
				assert_true(node.get_prompt(player).begins_with("Il faut"), ctx + " : « %s »" % node.get_prompt(player))
				assert_false(player.interactor._server_interact(node.net_id), ctx + " : le serveur refuse sans l'outil")
				equip(tool_card)
		calm_monsters()
		assert_true(node.can_interact(player), ctx + " : récoltable (outil %s)" % tool_card)
		var before := book.count_of(card_id)
		assert_true(await gather(node, 2.0), ctx + " : récolte terminée (durée %.1f s)" % node.duration_s)
		assert_eq(book.count_of(card_id), before + count, ctx + " : « %s » ×%d reçue" % [card_id, count])
		if node.respawn_s > 0.0:
			assert_true(node.is_exhausted(), ctx + " : épuisé jusqu'à la réapparition")
		var g_ev: Array = events_of(&"gathered")
		if not g_ev.is_empty() and tool_card != &"":
			assert_eq(g_ev[-1]["tool_card"], tool_card, ctx + " : outil reconnu")
	set_night(false)
	stand_free()


func test_outils_a_blemont() -> void:
	if not await need(SCENARIO + " (Blémont)", [SYS_GATHER, SYS_CRAFT]):
		return
	await _harvest_site(&"blemont")
	var wood := _first_wood(&"blemont")
	if wood != null:
		assert_eq(wood.prompt, "Couper du bois", "invite du point de bois")
	# La meule : sans elle l'établi refuse, avec elle il moud (vrai établi du boulanger de Blémont).
	var root := world.get_streamer().get_site_node(&"blemont")
	var bench: CraftStation = null
	for n: Node in nodes_of(root, CraftStation):
		if (n as CraftStation).station == &"baker_bench":
			bench = n
	assert_not_null(bench, "établi du boulanger posé à Blémont")
	if bench == null:
		return
	await stand_near(bench)
	give(&"ble", 2)
	var refused := await craft(&"craft_farine_de_ble", bench)
	assert_false(refused["ok"], "farine refusée sans meule")
	give(&"meule")
	var flour := await craft(&"craft_farine_de_ble", bench)
	assert_true(flour["ok"], "farine moulue avec la meule (raison %s)" % flour["reason"])
	assert_eq(book.count_of(&"farine_de_ble"), 1)
	stand_free()


func test_outils_au_bois_central() -> void:
	if not await need(SCENARIO + " (Bois central)", [SYS_GATHER]):
		return
	await _harvest_site(&"bois_central")


func test_outils_a_port_goujon() -> void:
	if not await need(SCENARIO + " (Port-Goujon)", [SYS_GATHER]):
		return
	await _harvest_site(&"port_goujon")


func test_outils_a_la_carriere_et_au_camp_est() -> void:
	if not await need(SCENARIO + " (carrière, camp de l'Est)", [SYS_GATHER]):
		return
	await _harvest_site(&"carriere")
	await _harvest_site(&"camp_est")


func _first_wood(site_id: StringName) -> GatherNode:
	var root := world.get_streamer().get_site_node(site_id)
	if root == null:
		return null
	for n: Node in nodes_of(root, GatherNode):
		if (n as GatherNode).kind == &"wood":
			return n
	return null


## La hache : arme équipée dont les tags du coup fatal donnent la rondelle (chemin de butin réel) ; la torche : feu ×3.
func test_hache_rondelle_et_torche_sur_monstre_arbre() -> void:
	if not await need(SCENARIO + " (monstre-arbre)", [SYS_MONSTERS]):
		return
	equip(&"hache")
	var weapon := player.equipment.get_weapon()
	assert_eq(weapon.id, &"hache")
	var axe_tags: Array[StringName] = [&"melee"]
	axe_tags.append_array(weapon.tags)
	var tree := await spawn_monster(&"monstre_arbre", ground_near(0.0, -3.0))
	if tree == null:
		return
	var jenny := book.count_of(&"jenny")
	assert_true(strike(tree, axe_tags), "coup de hache")
	assert_true(await wait_until(func() -> bool: return _killed(&"monstre_arbre"), 2.0), "monstre-arbre achevé à la hache")
	assert_eq(book.count_of(&"rondelle_monstre_arbre"), 1, "la hache donne une rondelle")
	var gain := book.count_of(&"jenny") - jenny
	assert_true(gain >= 3 and gain <= 6, "3 à 6 Jenny de butin (%d)" % gain)

	# La torche : 8 dégâts de feu ×3 contre l'écorce.
	equip(&"torche")
	var torch := player.equipment.get_weapon()
	assert_eq(torch.id, &"torche")
	var tree2 := await spawn_monster(&"monstre_arbre", ground_near(2.0, -3.0))
	if tree2 == null:
		return
	var log_ := watch_damage(tree2)
	var info := DamageInfo.new()
	info.amount = torch.weapon.damage
	var fire_tags: Array[StringName] = [&"melee"]
	fire_tags.append_array(torch.tags)
	info.tags = fire_tags
	info.source_peer = player.peer_id
	var hb := zone_of(tree2, &"body")
	info.position = hb.global_position
	hb.receive_hit(info)
	assert_eq(log_.size(), 1, "coup de torche reçu")
	if log_.size() == 1:
		assert_eq(float(log_[0]["applied"]), torch.weapon.damage * 3.0, "feu ×3")


## Garde-fou statique (sans session) : aucun outil sans usage, aucun type de récolte posé hors de TOOLS.
func test_chaque_outil_a_un_usage_et_chaque_recolte_est_couverte() -> void:
	Ledger.mark_file(get_script().resource_path)
	var placed_tags: Dictionary = {}
	var placed_kinds: Dictionary = {}
	for b: BiomeDef in Db.world().biomes:
		for s: SiteDef in b.sites:
			var root := (load(s.scene_path) as PackedScene).instantiate()
			for n: Node in nodes_of(root, GatherNode):
				var g := n as GatherNode
				placed_kinds[g.kind] = true
				if g.required_tool_tag != &"":
					placed_tags[g.required_tool_tag] = true
			root.free()
	var used_tags: Dictionary = placed_tags.duplicate()
	for r: RecipeDef in Catalog.recipes():
		for t: StringName in r.tool_tags:
			used_tags[t] = true
	for m: MonsterDef in Catalog.monsters():
		for l: LootRule in m.loot:
			for t: StringName in l.required_tags:
				used_tags[t] = true
	for c: CardDef in Db.all_cards():
		if not c.tags.has(&"tool"):
			continue
		var used := false
		for t: StringName in c.tags:
			if t != &"tool" and used_tags.has(t):
				used = true
		assert_true(used, "outil « %s » : aucun point de récolte posé, aucune recette ni aucun butin n'exige ses tags %s" % [c.id, c.tags])
	var tested: Dictionary = {}
	for row: Array in TOOLS:
		tested[row[1]] = true
	for k: StringName in placed_kinds:
		assert_true(tested.has(k), "récolte « %s » posée dans un lieu mais absente de TOOLS (tests/e2e/test_r_outils.gd)" % k)
