# Rôle : scénario (k), voie « butin » — la Peau de loup (loup, 60 %), la Rondelle (monstre-arbre, coup fatal à la hache), l'Œil
# de cyclope (coup fatal dans l'œil) et le Cœur de golem (coup fatal à la pioche) tombent du monstre réel, dans le livre du
# joueur qui porte le coup fatal.
# Exécution : tests (session solo ; monstres réels de data/monsters/, IA coupée ; le coup passe par la Hurtbox du monstre).
# En attente des monstres (T12).
extends "res://tests/e2e/e2e_base.gd"

const SCENARIO := "k : butin"


## Tue un monstre par une zone, avec les tags du coup fatal ; renvoie vrai si le monstre est mort (monster_killed émis).
func _kill(monster_id: StringName, tags: Array[StringName], zone: StringName, dx: float) -> bool:
	var before := events_of(&"monster_killed").size()
	var m := await spawn_monster(monster_id, ground_near(dx, -6.0))
	if m == null:
		return false
	if not strike(m, tags, zone):
		return false
	await wait_physics_frames(2)
	return events_of(&"monster_killed").size() > before


func test_cartes_de_butin() -> void:
	Ledger.mark_route(Ledger.ROUTE_BUTIN)
	if not await need(SCENARIO, [SYS_MONSTERS]):
		Ledger.expect_pending(Ledger.cards_of(Ledger.ROUTE_BUTIN), String(SYS_MONSTERS))
		return

	# Loup : la peau tombe avec 60 % de chance, on en tue jusqu'à en avoir une (au plus 20).
	var kills := 0
	while book.count_of(&"peau_de_loup") == 0 and kills < 20:
		assert_true(await _kill(&"loup", [&"melee"], &"body", 0.0), "loup %d tué" % (kills + 1))
		kills += 1
	cover_if_present(&"peau_de_loup", Ledger.ROUTE_BUTIN, SCENARIO)

	# Monstre-arbre : la rondelle exige le tag « axe » sur le coup fatal.
	assert_true(await _kill(&"monstre_arbre", [&"melee", &"weapon", &"tool"], &"body", -1.0), "monstre-arbre tué sans hache")
	assert_eq(book.count_of(&"rondelle_monstre_arbre"), 0, "pas de rondelle sans la hache")
	assert_true(await _kill(&"monstre_arbre", [&"melee", &"weapon", &"axe", &"tool"], &"body", 1.0), "monstre-arbre tué à la hache")
	cover_if_present(&"rondelle_monstre_arbre", Ledger.ROUTE_BUTIN, SCENARIO)

	# Cyclope : l'œil exige un projectile dans la zone « eye ».
	assert_true(await _kill(&"cyclope", [&"projectile"], &"eye", 0.0), "cyclope tué dans l'œil")
	cover_if_present(&"oeil_de_cyclope", Ledger.ROUTE_BUTIN, SCENARIO)

	# Golem : le cœur exige le tag « pickaxe » sur le coup fatal.
	assert_true(await _kill(&"golem_de_pierre", [&"melee", &"weapon", &"tool"], &"body", -1.0), "golem tué sans pioche")
	assert_eq(book.count_of(&"coeur_de_golem"), 0, "pas de cœur sans la pioche")
	assert_true(await _kill(&"golem_de_pierre", [&"melee", &"weapon", &"pickaxe", &"tool"], &"body", 1.0), "golem tué à la pioche")
	cover_if_present(&"coeur_de_golem", Ledger.ROUTE_BUTIN, SCENARIO)
