# Rôle : porte G1 — le contenu réel de data/ est cohérent : Db.validate() ne signale rien.
# Exécution : tests (pair hors-ligne). Aucune donnée d'essai : Db tel qu'il est chargé au démarrage.
extends TestCase


func test_real_content_validates_clean() -> void:
	assert_true(Db.all_cards().size() > 0, "contenu réel chargé")
	assert_not_null(Db.world(), "island.tres chargé")
	var msgs: Array[String] = Db.validate()
	for m in msgs:
		print("  Db.validate : %s" % m)
	assert_eq(msgs.size(), 0, "Db.validate() sur le contenu réel : %s" % [msgs])


func test_world_has_spawn_site_and_starting_cards() -> void:
	var def := Db.world()
	assert_eq(def.spawn_site, &"blemont", "apparition à Blémont (CARDS §5)")
	var start := {}
	for ca: CardAmount in def.starting_cards:
		start[ca.card_id] = ca.count
	assert_eq(start, {&"caillou": 10, &"rocher": 3, &"jenny": 20}, "dotation de départ (CARDS §2)")
