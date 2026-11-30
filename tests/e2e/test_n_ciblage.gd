# Rôle : scénario (n) — ciblage : cyclope sélectionné (Tab) + caillou → touché au corps, 0 dégât, il vit ; cible abandonnée +
# caillou visé à la main dans l'œil → mort ; monstre-arbre sélectionné + caillou → touché au corps sans viser.
# Exécution : tests (session solo ; monstres réels de data/monsters/, IA coupée ; lancers par la barre rapide, favori 1 = caillou,
# donc avec la cible du TargetSelector du joueur). En attente des monstres (T12).
extends "res://tests/e2e/e2e_base.gd"


func _killed(monster_id: StringName) -> bool:
	for p: Dictionary in events_of(&"monster_killed"):
		if p["monster_id"] == monster_id:
			return true
	return false


func test_cyclope_selectionne_puis_oeil_a_la_main() -> void:
	if not await need("n1 : cyclope sélectionné", [SYS_MONSTERS]):
		return
	open_book(true)
	var cy := await spawn_monster(&"cyclope", ground_near(0.0, -10.0))
	if cy == null:
		return
	var seen := watch_damage(cy)
	var hp_start := cy.health.hp
	var selector := player.target_selector

	# Cyclope sélectionné : le tir est verrouillé sur le centre du corps.
	selector.select(cy)
	await wait_frames(1)
	assert_eq(selector.get_target(), cy, "cyclope sélectionné")
	assert_eq(selector.get_target_net_id(), Game.net_id_of(cy))
	book.use_slot(0)
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	await wait_projectiles()
	assert_eq(seen.size(), 1, "touché")
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body", "toujours au corps quand on est verrouillé")
		assert_eq(seen[0]["applied"], 0.0, "0 dégât")
	assert_eq(cy.health.hp, hp_start)
	assert_false(cy.health.is_dead(), "il vit")

	# Cible abandonnée : visé à la main dans l'œil, il meurt.
	selector.clear()
	assert_null(selector.get_target(), "cible abandonnée")
	assert_true(await wait_cooldown(&"caillou"), "caillou rechargé")
	var eye := zone_of(cy, &"eye")
	assert_not_null(eye)
	if eye == null:
		return
	assert_eq(use_card(&"caillou", eye.global_position), &"", "caillou visé à la main")
	assert_true(await wait_until(func() -> bool: return _killed(&"cyclope"), 3.0), "mort du cyclope")


func test_monstre_arbre_selectionne_touche_sans_viser() -> void:
	if not await need("n2 : monstre-arbre sélectionné", [SYS_MONSTERS]):
		return
	open_book(true)
	# Le monstre-arbre est DERRIÈRE le joueur : la caméra ne le voit pas, la cible sélectionnée suffit.
	var tree := await spawn_monster(&"monstre_arbre", ground_near(0.0, 8.0))
	if tree == null:
		return
	var seen := watch_damage(tree)
	var hp_start := tree.health.hp
	player.target_selector.select(tree)
	await wait_frames(1)
	assert_eq(player.target_selector.get_target(), tree)
	book.use_slot(0)
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	await wait_projectiles()
	assert_eq(seen.size(), 1, "touché sans avoir visé")
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body")
		assert_eq(seen[0]["applied"], 6.0, "6 dégâts de caillou")
	assert_eq(tree.health.hp, hp_start - 6.0)
