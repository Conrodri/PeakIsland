# Rôle : scénario (n) — ciblage et visée libre (§11.1) : cyclope SÉLECTIONNÉ (Tab) + caillou au réticule sur le corps →
# 0 dégât et « Aucun effet », il vit ; même sélection, réticule sur l'œil → « Dans l'œil ! », mort (la sélection ne
# détourne pas un tir libre, aucun Échap nécessaire) ; idem à la fronde ; monstre-arbre sélectionné DERRIÈRE le joueur :
# le caillou part vers le réticule (devant), pas vers lui ; réticule sur lui → touché.
# Exécution : tests (session solo ; monstres réels de data/monsters/, IA coupée ; lancers par la barre rapide, favori 1 =
# caillou, ou par use_stack : visée = vraie caméra à l'épaule posée par aim_reticle_at, cible = TargetSelector).
extends "res://tests/e2e/e2e_base.gd"


var _toast_log: Array[String] = []


func after_each() -> void:
	if Events.toast.is_connected(_on_toast):
		Events.toast.disconnect(_on_toast)
	await super.after_each()


func _on_toast(text: String) -> void:
	_toast_log.append(text)


## Bandeaux (Events.toast) reçus à partir de maintenant.
func _toasts() -> Array[String]:
	_toast_log.clear()
	if not Events.toast.is_connected(_on_toast):
		Events.toast.connect(_on_toast)
	return _toast_log


func test_cyclope_selectionne_oeil_au_reticule() -> void:
	if not await need("n1 : cyclope sélectionné, œil au réticule", [SYS_MONSTERS]):
		return
	open_book(true)
	var cy := await spawn_monster(&"cyclope", ground_near(0.0, -10.0))
	if cy == null:
		return
	var seen := watch_damage(cy)
	var toasts := _toasts()
	var hp_start := cy.health.hp
	var selector := player.target_selector
	selector.select(cy)
	await wait_frames(1)
	assert_eq(selector.get_target(), cy, "cyclope sélectionné")

	# Réticule sur le corps (sous l'œil) : 0 dégât, le joueur est prévenu.
	await aim_reticle_at(cy.get_aim_point() + Vector3(0.0, -0.6, 0.0))
	book.use_slot(0)
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	await wait_projectiles()
	assert_eq(seen.size(), 1, "touché")
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body", "corps")
		assert_eq(seen[0]["applied"], 0.0, "0 dégât")
	assert_eq(cy.health.hp, hp_start)
	assert_true(toasts.has(MeleeAttack.NO_EFFECT_TEXT % "Cyclope"), "« Aucun effet » (%s)" % [toasts])

	# Toujours sélectionné, réticule sur l'œil : il meurt.
	assert_eq(selector.get_target(), cy, "toujours sélectionné : pas d'Échap")
	assert_true(await wait_cooldown(&"caillou"), "caillou rechargé")
	var eye := zone_of(cy, &"eye")
	assert_not_null(eye)
	if eye == null:
		return
	await aim_reticle_at(eye.global_position)
	book.use_slot(0)
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	assert_true(await wait_until(func() -> bool: return _killed(&"cyclope"), 3.0), "mort du cyclope")
	if seen.size() == 2:
		assert_eq(seen[1]["zone"], &"eye", "dans l'œil")
	assert_true(toasts.has(Projectile.ZONE_HIT_TEXT[&"eye"]), "« Dans l'œil ! » (%s)" % [toasts])


func test_fronde_dans_l_oeil_cible_selectionnee() -> void:
	if not await need("n1b : fronde dans l'œil, cyclope sélectionné", [SYS_MONSTERS]):
		return
	open_book(true)
	give(&"fronde")
	var cy := await spawn_monster(&"cyclope", ground_near(2.0, -12.0))
	if cy == null:
		return
	var seen := watch_damage(cy)
	player.target_selector.select(cy)
	await wait_frames(1)
	var eye := zone_of(cy, &"eye")
	if eye == null:
		fail("œil du cyclope absent")
		return
	await aim_reticle_at(eye.global_position)
	var before := results.size()
	book.use_stack(book.uid_for_card(&"fronde"))
	assert_eq(results.size(), before + 1, "réponse du serveur")
	assert_true(results[-1]["ok"], "fronde tirée (raison %s)" % results[-1]["reason"])
	assert_true(await wait_until(func() -> bool: return cy.health.is_dead(), 3.0), "mort du cyclope à la fronde")
	if not seen.is_empty():
		assert_eq(seen[0]["zone"], &"eye")
	assert_true(book.has_card(&"fronde"), "la fronde ne se consomme pas")


func test_monstre_arbre_selectionne_ne_detourne_pas_le_tir() -> void:
	if not await need("n2 : monstre-arbre sélectionné derrière, tir au réticule", [SYS_MONSTERS]):
		return
	open_book(true)
	# Le monstre-arbre est DERRIÈRE le joueur ; le réticule regarde devant, vers un point de ciel.
	var tree := await spawn_monster(&"monstre_arbre", ground_near(0.0, 8.0))
	if tree == null:
		return
	var seen := watch_damage(tree)
	var hp_start := tree.health.hp
	player.target_selector.select(tree)
	await wait_frames(1)
	assert_eq(player.target_selector.get_target(), tree)
	await aim_reticle_at(player.get_eye_position() + Vector3(0.0, 6.0, -20.0))
	book.use_slot(0)
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	await wait_projectiles()
	assert_eq(seen.size(), 0, "la cible sélectionnée ne détourne pas un tir en visée libre")
	assert_eq(tree.health.hp, hp_start)
	# Réticule sur lui : touché au corps, 6 dégâts.
	assert_true(await wait_cooldown(&"caillou"), "caillou rechargé")
	await aim_reticle_at(tree.get_aim_point())
	book.use_slot(0)
	assert_true(results[-1]["ok"], "caillou lancé (raison %s)" % results[-1]["reason"])
	await wait_projectiles()
	assert_eq(seen.size(), 1, "touché en le visant")
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body")
		assert_eq(seen[0]["applied"], 6.0, "6 dégâts de caillou")
	assert_eq(tree.health.hp, hp_start - 6.0)
