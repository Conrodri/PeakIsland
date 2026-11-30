# Rôle : scénario (e) — la hache : activée livre ouvert → équipée ; livre fermé → attaque de mêlée ; monstre-arbre tué à la
# hache → rondelles ; même monstre tué au rocher → aucune rondelle.
# Exécution : tests (session solo ; monstre-arbre réel de data/monsters/, IA coupée). L'équipement et l'attaque à vide sont
# actifs tout de suite ; les deux morts attendent les monstres (T12).
extends "res://tests/e2e/e2e_base.gd"


func _killed(monster_id: StringName) -> bool:
	for p: Dictionary in events_of(&"monster_killed"):
		if p["monster_id"] == monster_id:
			return true
	return false


func _dir_to(m: Monster) -> Vector3:
	return (m.get_aim_point() - player.get_eye_position()).normalized()


func test_hache_equipee_livre_ouvert_attaque_livre_ferme() -> void:
	if not await need("e1 : hache équipée, attaque livre fermé", []):
		return
	give(&"hache")
	var dir := -player.global_basis.z
	assert_eq(player.melee.server_attack(player.peer_id, dir, 0), &"no_weapon", "sans arme équipée : pas d'attaque")
	open_book(true)
	assert_eq(use_card(&"hache"), &"", "hache activée livre ouvert")
	assert_eq(player.equipment.get_weapon().id, &"hache", "hache équipée")
	assert_eq(player.equipment.weapon_card_id, &"hache")
	assert_eq(book.count_of(&"hache"), 1, "la carte équipée reste dans le livre")
	open_book(false)
	assert_false(book.is_open)
	assert_eq(player.equipment.get_weapon().id, &"hache", "l'équipement reste actif livre fermé")
	assert_eq(player.melee.server_attack(player.peer_id, dir, 0), &"miss", "livre fermé : le coup est donné (dans le vide)")
	# Réactiver la hache livre fermé est refusé : elle reste équipée.
	assert_eq(use_card(&"hache"), &"closed")
	assert_eq(player.equipment.get_weapon().id, &"hache")


func test_monstre_arbre_tue_a_la_hache_donne_des_rondelles() -> void:
	if not await need("e2 : monstre-arbre tué à la hache", [SYS_MONSTERS]):
		return
	equip(&"hache")
	open_book(false)
	var tree := await spawn_monster(&"monstre_arbre", ground_near(0.0, -2.0))
	if tree == null:
		return
	var hp_start := tree.health.hp
	var tid := Game.net_id_of(tree)
	player.melee.request_attack(_dir_to(tree), tid)
	await wait_frames(2)
	assert_eq(tree.health.hp, hp_start - 12.0, "premier coup : 12 dégâts (livre fermé)")
	var swings := 1
	while not _killed(&"monstre_arbre") and swings < 20:
		assert_true(await wait_swing_ready(), "cadence de l'arme (swing_s) écoulée")
		player.melee.request_attack(_dir_to(tree), tid)
		await wait_frames(2)
		swings += 1
	assert_true(_killed(&"monstre_arbre"), "monstre-arbre tué en %d coups" % swings)
	assert_eq(book.count_of(&"rondelle_monstre_arbre"), 1, "la hache donne une rondelle")
	var j := book.count_of(&"jenny")
	assert_true(j >= 23 and j <= 26, "3 à 6 Jenny de butin (%d)" % j)


func test_monstre_arbre_tue_au_rocher_ne_donne_rien() -> void:
	if not await need("e3 : monstre-arbre tué au rocher", [SYS_MONSTERS]):
		return
	open_book(true)
	var tree := await spawn_monster(&"monstre_arbre", ground_near(0.0, -8.0))
	if tree == null:
		return
	var hp_start := tree.health.hp
	var rocks := book.count_of(&"rocher")
	assert_eq(use_card(&"rocher", null, tree), &"", "rocher lancé sur le monstre-arbre sélectionné")
	assert_true(await wait_until(func() -> bool: return tree.health.hp < hp_start, 3.0), "le rocher est tombé")
	assert_eq(tree.health.hp, hp_start - 40.0, "40 dégâts")
	assert_true(await wait_cooldown(&"rocher"), "rocher rechargé")
	assert_eq(use_card(&"rocher", null, tree), &"", "second rocher")
	assert_true(await wait_until(func() -> bool: return _killed(&"monstre_arbre"), 3.0), "monstre-arbre tué au rocher")
	assert_eq(book.count_of(&"rocher"), rocks - 2)
	assert_eq(book.count_of(&"rondelle_monstre_arbre"), 0, "aucune rondelle : pas de hache")
