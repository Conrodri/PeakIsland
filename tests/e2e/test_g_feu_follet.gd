# Rôle : scénario (g) — feu follet : de jour le cimetière est vide ; de nuit un feu follet apparaît ; un caillou ne lui fait
# rien ; un filet le capture et donne la carte Feu follet.
# Exécution : tests (session solo ; un MonsterSpawner `only_night` posé comme dans un cimetière de site ; monstre réel de
# data/monsters/feu_follet.tres). En attente des monstres (T12).
extends "res://tests/e2e/e2e_base.gd"


func _killed(monster_id: StringName) -> bool:
	for p: Dictionary in events_of(&"monster_killed"):
		if p["monster_id"] == monster_id:
			return true
	return false


func test_feu_follet_de_nuit_au_cimetiere() -> void:
	if not await need("g : feu follet", [SYS_MONSTERS]):
		return
	give(&"filet")
	open_book(true)
	var sp := place_wisp_spawner()

	# De jour, le cimetière est vide.
	set_night(false)
	await wait_physics_frames(10)   # le spawner de nuit évalue Game.is_night() à chaque image physique
	assert_eq(monsters_of(&"feu_follet").size(), 0, "de jour : aucun feu follet")

	# De nuit, un feu follet apparaît.
	set_night(true)
	var appeared := await wait_until(func() -> bool: return monsters_near(&"feu_follet", sp).size() > 0, 8.0)
	assert_true(appeared, "de nuit : un feu follet apparaît")
	if not appeared:
		return
	var wisp := monsters_near(&"feu_follet", sp)[0]
	freeze(wisp)
	await wait_physics_frames(2)
	var seen := watch_damage(wisp)
	var hp_start := wisp.health.hp

	# Un caillou : il n'y a rien à gagner (invulnérable, pas de butin).
	assert_eq(use_card(&"caillou", wisp.get_aim_point()), &"", "caillou lancé")
	await wait_projectiles()
	assert_eq(seen.size(), 1, "le caillou l'a touché")
	assert_eq(wisp.health.hp, hp_start, "aucun dégât")
	assert_false(wisp.health.is_dead(), "toujours là")
	assert_eq(book.count_of(&"feu_follet"), 0, "pas de carte")
	assert_false(_killed(&"feu_follet"))

	# Un filet : capturé, la carte est obtenue.
	assert_true(await wait_cooldown(&"caillou"), "caillou rechargé")
	assert_eq(use_card(&"filet", wisp.get_aim_point()), &"", "filet lancé")
	assert_true(await wait_until(func() -> bool: return _killed(&"feu_follet"), 3.0), "feu follet capturé")
	assert_eq(book.count_of(&"feu_follet"), 1, "carte Feu follet obtenue")
	assert_eq(book.count_of(&"filet"), 0, "filet consommé")
