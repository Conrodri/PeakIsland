# Rôle : scénario (l) — économie : avec la dotation de départ (20 J), on achète la Faux (15 J), on vend du blé (1 J pièce),
# puis on achète la Hache (30 J) chez Basile. Second scénario, le cas d'un vrai joueur : 20 J + q_pantin (10 J) = 30 J tout
# dépensés dans la Hache ; la hache coupe les arbres de Blémont (bûches) et achève un monstre-arbre (rondelle + Jenny) ; la
# vente à Basile rend de quoi acheter la Faux.
# Exécution : tests (session solo ; Basile = vrai PNJ, recettes de magasin réelles de data/recipes/ ; second scénario sur
# les vrais PNJ, le vrai pantin et les vrais points de bois de la scène de Blémont). En attente de l'artisanat (T13).
extends "res://tests/e2e/e2e_base.gd"

const StartQuestActionScript := preload("res://core/defs/actions/start_quest_action.gd")


func test_faux_puis_ble_puis_hache() -> void:
	if not await need("l : économie", [SYS_CRAFT]):
		return
	var basile := npc(&"basile")
	assert_eq(book.count_of(&"jenny"), 20, "dotation de départ")

	# 1. La Faux (15 J) est à la portée de la dotation ; la Hache (30 J) ne l'est pas encore.
	var too_early := await craft(&"achat_shop_marche_hache", basile)
	assert_false(too_early["ok"], "hache trop chère avec 20 J")
	assert_eq(book.count_of(&"hache"), 0)
	assert_eq(book.count_of(&"jenny"), 20, "rien n'est débité sur un refus")
	var scythe := await craft(&"achat_shop_marche_faux", basile)
	assert_true(scythe["ok"], "achat de la Faux (raison %s)" % scythe["reason"])
	assert_eq(book.count_of(&"faux"), 1)
	assert_eq(book.count_of(&"jenny"), 5, "20 − 15")

	# 2. Du blé vendu à 1 J pièce : 25 blés (récoltés ailleurs : voir le scénario c) portent la bourse à 30 J.
	give(&"ble", 25)
	for i in range(25):
		var sale := await craft(&"vente_shop_marche_ble", basile)
		if not sale["ok"]:
			fail("vente %d refusée (raison %s)" % [i + 1, sale["reason"]])
			return
	assert_eq(book.count_of(&"ble"), 0, "25 blés vendus")
	assert_eq(book.count_of(&"jenny"), 30, "5 + 25")

	# 3. La Hache (30 J).
	var axe := await craft(&"achat_shop_marche_hache", basile)
	assert_true(axe["ok"], "achat de la Hache (raison %s)" % axe["reason"])
	assert_eq(book.count_of(&"hache"), 1)
	assert_eq(book.count_of(&"jenny"), 0, "30 − 30")


## PNJ posé dans la scène d'un lieu chargé.
func _site_npc(root: Node, npc_id: StringName) -> NPC:
	for n: Node in nodes_of(root, NPC):
		if (n as NPC).npc_id == npc_id:
			return n
	fail("PNJ « %s » absent du lieu" % npc_id)
	return null


func _trade(recipe_id: StringName, vendor: NPC) -> bool:
	await stand_near(vendor, 1.5)
	var r := await craft(recipe_id, vendor)
	return bool(r["ok"])


func test_tout_dans_la_hache_puis_bois_et_monstre_arbre_jusqu_a_la_faux() -> void:
	if not await need("l : 30 J dans la hache, puis la faux", [SYS_CRAFT, SYS_GATHER, SYS_MONSTERS]):
		return
	var root := await go_to_site(&"blemont")
	if root == null:
		return
	var anselme := _site_npc(root, &"anselme")
	var basile := _site_npc(root, &"basile")
	if anselme == null or basile == null:
		return
	assert_eq(book.count_of(&"jenny"), 20, "dotation de départ")

	# 1. Le tutoriel d'Anselme : trois coups au vrai pantin → 10 J. Le joueur a 30 J, comme dans le retour de jeu.
	await stand_near(anselme, 1.5)
	var starts := func(c: DialogueChoice) -> bool: return choice_has_action(c, StartQuestActionScript)
	assert_true(dialogue_pick(anselme, starts), "Anselme : q_pantin acceptée")
	player.interactor.end_dialogue()
	assert_true(await wait_until(func() -> bool: return not monsters_of(&"pantin").is_empty(), 5.0), "pantin posé")
	var dummy: Monster = monsters_of(&"pantin")[0]
	for i in range(3):
		assert_true(strike(dummy, [&"projectile"] as Array[StringName]), "coup %d au pantin" % (i + 1))
		await wait_physics_frames(1)
	assert_eq(Quests.get_state(player.peer_id, &"q_pantin"), &"done", "q_pantin terminée")
	assert_eq(book.count_of(&"jenny"), 30, "20 + 10")

	# 2. Tout dans la Hache : plus un Jenny, la Faux est hors de portée.
	assert_true(await _trade(&"achat_shop_marche_hache", basile), "achat de la Hache")
	assert_eq(book.count_of(&"jenny"), 0, "30 − 30")
	assert_false(await _trade(&"achat_shop_marche_faux", basile), "Faux refusée sans Jenny")
	assert_eq(book.count_of(&"faux"), 0)

	# 3. La hache coupe les arbres de la lisière de Blémont (vrais points de la scène, durée et invite réelles).
	equip(&"hache")
	calm_monsters()
	var cut := 0
	for n: Node in nodes_of(root, GatherNode):
		var g := n as GatherNode
		if g.kind != &"wood" or g.is_exhausted():
			continue
		await stand_near(g)
		assert_eq(g.get_prompt(player), "Couper du bois", "%s : invite" % g.name)
		assert_true(await gather(g, 2.0), "%s : arbre coupé" % g.name)
		cut += 1
	assert_true(cut >= 4, "au moins quatre arbres à couper à Blémont (%d)" % cut)
	assert_eq(book.count_of(&"buche"), cut, "une bûche par arbre")
	stand_free()

	# 4. Un monstre-arbre achevé à la hache : rondelle et Jenny (chemin de butin réel, tags de l'arme équipée).
	var axe_tags: Array[StringName] = [&"melee"]
	axe_tags.append_array(player.equipment.get_weapon().tags)
	var tree := await spawn_monster(&"monstre_arbre", ground_near(0.0, -4.0))
	if tree == null:
		return
	assert_true(strike(tree, axe_tags), "coup de hache fatal")
	assert_true(await wait_until(func() -> bool: return _killed(&"monstre_arbre"), 2.0), "monstre-arbre tué")
	assert_eq(book.count_of(&"rondelle_monstre_arbre"), 1, "rondelle")
	var loot := book.count_of(&"jenny")
	assert_true(loot >= 3 and loot <= 6, "3 à 6 J de butin (%d)" % loot)

	# 5. Tout vendre à Basile, puis acheter la Faux.
	for i in range(cut):
		assert_true(await _trade(&"vente_shop_marche_buche", basile), "vente de la bûche %d" % (i + 1))
	assert_true(await _trade(&"vente_shop_marche_rondelle_monstre_arbre", basile), "vente de la rondelle")
	assert_eq(book.count_of(&"jenny"), loot + 2 * cut + 4, "bûches à 2 J, rondelle à 4 J")
	assert_true(book.count_of(&"jenny") >= 15, "de quoi payer la Faux (%d J)" % book.count_of(&"jenny"))
	assert_true(await _trade(&"achat_shop_marche_faux", basile), "achat de la Faux")
	assert_eq(book.count_of(&"faux"), 1, "Faux achetée sans l'avoir eue avant")
	stand_free()