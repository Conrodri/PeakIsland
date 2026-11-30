# Rôle : scénario (b) — le cyclope : un caillou sur le corps ne fait aucun dégât ; un caillou dans l'œil le tue, et il laisse
# l'Œil de cyclope et 50 Jenny.
# Exécution : tests (session solo ; monstre réel de data/monsters/cyclope.tres posé par Game.spawn_entity, IA coupée).
# En attente des monstres (T12) tant que Monster est un squelette.
extends "res://tests/e2e/e2e_base.gd"


func _killed(monster_id: StringName) -> bool:
	for p: Dictionary in events_of(&"monster_killed"):
		if p["monster_id"] == monster_id:
			return true
	return false


func test_cyclope_corps_puis_oeil() -> void:
	if not await need("b : cyclope", [SYS_MONSTERS]):
		return
	open_book(true)
	var cy := await spawn_monster(&"cyclope", ground_near(0.0, -10.0))
	if cy == null:
		return
	var seen := watch_damage(cy)
	var hp_start := cy.health.hp
	var jenny_start := book.count_of(&"jenny")
	assert_true(hp_start > 0.0)

	# 1. Un caillou sur le corps (visée basse, loin de l'œil) : touché, mais aucun dégât.
	assert_eq(use_card(&"caillou", cy.global_position + Vector3(0.0, 0.5, 0.0)), &"", "caillou lancé sur le corps")
	await wait_projectiles()
	assert_eq(seen.size(), 1, "le caillou a bien touché le cyclope")
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body", "zone touchée : le corps")
		assert_eq(seen[0]["applied"], 0.0, "aucun dégât appliqué")
	assert_eq(cy.health.hp, hp_start, "PV intacts")
	assert_false(cy.health.is_dead(), "il vit")
	assert_false(_killed(&"cyclope"))

	# 2. Un caillou dans l'œil : mort sur le coup, butin personnel.
	assert_true(await wait_cooldown(&"caillou"), "caillou rechargé")
	var eye := zone_of(cy, &"eye")
	assert_not_null(eye, "le cyclope a une zone « eye »")
	if eye == null:
		return
	assert_eq(use_card(&"caillou", eye.global_position), &"", "caillou lancé dans l'œil")
	assert_true(await wait_until(func() -> bool: return _killed(&"cyclope"), 3.0), "monster_killed émis")
	assert_eq(book.count_of(&"oeil_de_cyclope"), 1, "Œil de cyclope obtenu")
	assert_eq(book.count_of(&"jenny"), jenny_start + 50, "50 Jenny")
	for p: Dictionary in events_of(&"monster_killed"):
		if p["monster_id"] == &"cyclope":
			assert_true(p["killer"], "le joueur porte le coup fatal")
			assert_eq(p["zone"], &"eye", "zone du coup fatal")
