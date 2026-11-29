# Rôle : scénario (j) — mort : choix « cimetière » → cimetière de la dernière ville à 50 % PV ; après un repos payé chez le
# tavernier, choix « taverne » → taverne de cette ville à PV pleins ; aucune carte perdue (hors les 5 Jenny du repos).
# Exécution : tests (session solo, vrais systèmes et vrai contenu de data/). Le tavernier est le vrai dialogue de Gaspard.
extends "res://tests/e2e/e2e_base.gd"

const RestActionScript := preload("res://core/defs/actions/rest_action.gd")

var _shown: Array[Dictionary] = []


func _on_death_screen(options: Dictionary) -> void:
	_shown.append(options)


func _xz_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func test_mort_cimetiere_puis_taverne() -> void:
	if not await need("j : mort", []):
		return
	Events.death_screen_requested.connect(_on_death_screen)
	var wdef := Db.world()
	var town := player.last_town
	assert_eq(town, wdef.spawn_site, "dernière ville = ville d'apparition")
	var town_name := wdef.find_site(town).display_name
	var spawn_pos := player.global_position
	var gaspard := npc(&"gaspard")
	var cards_before := snapshot_cards()
	assert_eq(player.rest_site, &"", "jamais reposé")

	# 1. Mort, taverne indisponible (jamais reposé), choix cimetière.
	kill_player()
	await wait_frames(2)
	assert_true(player.health.is_dead(), "mort")
	assert_eq(_shown.size(), 1, "écran de mort demandé")
	if _shown.size() == 1:
		assert_eq(_shown[0]["tavern"], "", "pas de taverne proposée")
		assert_eq(_shown[0]["cemetery"], town_name, "cimetière de la dernière ville")
		assert_eq(_shown[0]["timeout_s"], wdef.respawn_timeout_s)
	player.request_respawn(&"tavern")   # refusé : le serveur ne se fie pas au client
	await wait_frames(2)
	assert_true(player.health.is_dead(), "la taverne est refusée sans repos préalable")
	player.request_respawn(&"cemetery")
	await wait_frames(2)
	assert_false(player.health.is_dead(), "réapparu")
	assert_eq(player.health.hp, player.health.max_hp * wdef.cemetery_hp_ratio, "50 % des PV")
	var cemetery := world.get_respawn_position(town, &"cemetery")
	assert_true(_xz_distance(player.global_position, cemetery) < 1.0, "au cimetière de %s : %s vs %s" % [town, player.global_position, cemetery])
	assert_eq(snapshot_cards(), cards_before, "aucune carte perdue")

	# 2. Repos payé : retour devant le tavernier, choix du dialogue réel (5 Jenny, soin complet, point de réapparition).
	player.global_position = spawn_pos
	player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(dialogue_pick(gaspard, func(c: DialogueChoice) -> bool: return choice_has_action(c, RestActionScript)), "repos accepté")
	assert_eq(player.rest_site, town, "point de réapparition = taverne de la ville")
	assert_eq(book.count_of(&"jenny"), cards_before[&"jenny"] - 5, "5 Jenny payés")
	assert_eq(player.health.hp, player.health.max_hp, "repos : PV pleins")

	# 3. Seconde mort : la taverne est proposée, choix taverne → PV pleins à la taverne.
	var cards_rested := snapshot_cards()
	kill_player()
	await wait_frames(2)
	assert_eq(_shown.size(), 2)
	if _shown.size() == 2:
		assert_eq(_shown[1]["tavern"], town_name, "taverne proposée après un repos")
	player.request_respawn(&"tavern")
	await wait_frames(2)
	assert_false(player.health.is_dead(), "réapparu à la taverne")
	assert_eq(player.health.hp, player.health.max_hp * wdef.tavern_hp_ratio, "PV pleins")
	var tavern := world.get_respawn_position(player.rest_site, &"tavern")
	assert_true(_xz_distance(player.global_position, tavern) < 1.0, "à la taverne : %s vs %s" % [player.global_position, tavern])
	assert_eq(snapshot_cards(), cards_rested, "aucune carte perdue")
	var expected := cards_before.duplicate()
	expected[&"jenny"] = int(expected[&"jenny"]) - 5
	assert_eq(snapshot_cards(), expected, "le livre est celui du départ, moins les 5 Jenny du repos")
