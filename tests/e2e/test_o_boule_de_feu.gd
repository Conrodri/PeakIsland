# Rôle : scénario (o) — boule de feu : la fusion à l'autel donne 3 cartes ; lancée sur un loup entouré de deux autres :
# 18 dégâts au premier, 8 aux deux autres (explosion de 2 m) ; lancée au pied d'un cyclope : il vit.
# Exécution : tests (session solo ; monstres réels de data/monsters/, IA coupée). La fusion attend l'artisanat (T13), les
# deux lancers attendent les monstres (T12).
extends "res://tests/e2e/e2e_base.gd"


func test_fusion_donne_trois_boules() -> void:
	if not await need("o1 : fusion de la boule de feu", [SYS_CRAFT]):
		return
	# Trois cartes précises à l'autel de fusion, de jour comme de nuit.
	give(&"feu_follet")
	give(&"torche")
	give(&"champignon_lunaire")
	set_night(false)
	var r := await craft(&"fusion_boule_de_feu", bench(&"fusion_altar"))
	assert_true(r["ok"], "fusion acceptée de jour (raison %s)" % r["reason"])
	assert_eq(book.count_of(&"boule_de_feu"), 3, "3 boules de feu")
	for c: StringName in [&"feu_follet", &"torche", &"champignon_lunaire"]:
		assert_eq(book.count_of(c), 0, "« %s » consommée" % c)


func test_loup_entoure_de_deux_autres() -> void:
	if not await need("o2 : boule de feu sur une meute", [SYS_MONSTERS]):
		return
	give(&"boule_de_feu")
	open_book(true)
	var a := await spawn_monster(&"loup", ground_near(0.0, -10.0))
	var b := await spawn_monster(&"loup", ground_near(-1.4, -10.0))
	var c := await spawn_monster(&"loup", ground_near(1.4, -10.0))
	if a == null or b == null or c == null:
		return
	var hp_max := a.health.max_hp
	assert_true(hp_max > 18.0, "le loup survit à une boule de feu")
	assert_eq(use_card(&"boule_de_feu", a.get_aim_point()), &"", "boule de feu lancée sur le premier loup")
	await wait_projectiles()
	assert_eq(a.health.hp, hp_max - 18.0, "18 dégâts au loup touché")
	assert_eq(b.health.hp, hp_max - 8.0, "8 dégâts au loup de gauche (explosion)")
	assert_eq(c.health.hp, hp_max - 8.0, "8 dégâts au loup de droite (explosion)")
	assert_eq(book.count_of(&"boule_de_feu"), 0)


func test_boule_de_feu_au_pied_du_cyclope() -> void:
	if not await need("o3 : boule de feu au pied du cyclope", [SYS_MONSTERS]):
		return
	give(&"boule_de_feu")
	open_book(true)
	var cy := await spawn_monster(&"cyclope", ground_near(0.0, -10.0))
	if cy == null:
		return
	var hp_start := cy.health.hp
	var feet := world.snap_to_ground(cy.global_position + Vector3(0.0, 0.0, 1.0))
	assert_eq(use_card(&"boule_de_feu", feet), &"", "boule de feu lancée au pied du cyclope")
	await wait_projectiles()
	assert_eq(book.count_of(&"boule_de_feu"), 0, "consommée")
	assert_eq(cy.health.hp, hp_start, "l'explosion frappe le corps : aucun dégât")
	assert_false(cy.health.is_dead(), "il vit")
	assert_eq(events_of(&"monster_killed").size(), 0, "aucune mort")
