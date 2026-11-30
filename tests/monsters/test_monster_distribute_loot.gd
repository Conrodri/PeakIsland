# Rôle : tests de T20 (R3 14, R2 M8) — _distribute_loot : bénéficiaires limites (déconnecté, mort, seuil exact, tueur
# sous le seuil, environnement), butin perdu journalisé (carte inconnue, livre plein), LootRule chance 0,0 / 1,0 / graine.
# Exécution : tests (pair hors-ligne, serveur). Monstre d'essai « pinata » (MonsterDef de test, scène du loup).
extends "res://tests/monsters/monster_test_base.gd"

const HIT: Array[StringName] = [&"melee"]
const FULL_CARD := &"t20_non_empilable"


func before_each() -> void:
	super.before_each()
	place(player, 0.0, 0.0)


func _rule(card: StringName, chance: float = 1.0) -> LootRule:
	var r := LootRule.new()
	r.card_id = card
	r.chance = chance
	return r


func _pinata(rules: Array[LootRule]) -> Monster:
	var d := MonsterDef.new()
	d.id = &"pinata"
	d.max_hp = 100.0
	d.behavior = MonsterDef.Behavior.STATIONARY
	d.scene_path = "res://systems/monsters/loup/loup.tscn"
	d.loot = rules
	Db.register_test_def(d)
	return spawn_monster(&"pinata", FAR_M, FAR_M)


func _jenny(chance: float = 1.0) -> Array[LootRule]:
	return [_rule(&"jenny", chance)] as Array[LootRule]


func _peers_killed() -> Array[int]:
	var out: Array[int] = []
	for e: Dictionary in killed_events():
		out.append(int(e["peer"]))
	out.sort()
	return out


func test_disconnected_contributor_gets_nothing_and_no_error() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := _pinata(_jenny())
	begin_expect_errors()   # RPC du livre du pair 2 absent en hors-ligne
	hit_body(m, 40.0, HIT, 2)
	end_expect_errors(0)
	b.free()   # sans attendre : un monstre éloigné s'endormirait et se soignerait (abandon)
	assert_null(Game.get_player(2))
	hit_body(m, 60.0, HIT, 1)
	assert_true(m.health.is_dead())
	assert_eq(_peers_killed(), [1] as Array[int], "seul le tueur connecté est bénéficiaire")
	assert_true(player.book.count_of(&"jenny") > 0)


func test_dead_contributor_still_gets_his_share() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := _pinata(_jenny())
	begin_expect_errors()
	hit_body(m, 40.0, HIT, 2)
	b.health.apply_damage(make_info(1000000.0, [], 0))
	assert_true(b.health.is_dead())
	hit_body(m, 60.0, HIT, 1)
	end_expect_errors(0)
	assert_eq(_peers_killed(), [1, 2] as Array[int], "un contributeur mort mais connecté garde sa part")
	assert_true(b.book.count_of(&"jenny") > 0)


func test_environment_kill_without_contribution_gives_nothing() -> void:
	var m := _pinata(_jenny())
	var info := make_info(0.0, [], 0)
	m._distribute_loot(info)   # total == 0 et pas de tueur : aucun bénéficiaire
	assert_eq(killed_events().size(), 0)
	assert_eq(player.book.count_of(&"jenny"), 0)


func test_share_exactly_at_threshold_is_beneficiary() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := _pinata(_jenny())   # 100 PV, seuil 0,2
	begin_expect_errors()
	hit_body(m, 20.0, HIT, 2)    # 20 / 100 = 0,2 pile
	hit_body(m, 80.0, HIT, 1)
	end_expect_errors(0)
	assert_eq(_peers_killed(), [1, 2] as Array[int], "part == seuil : bénéficiaire")


func test_killer_under_threshold_is_still_beneficiary() -> void:
	var b := add_player(2)
	place(b, 0.0, 0.0)
	var m := _pinata(_jenny())
	begin_expect_errors()
	hit_body(m, 95.0, HIT, 2)
	hit_body(m, 5.0, HIT, 1)     # tueur à 5 %
	end_expect_errors(0)
	assert_eq(_peers_killed(), [1, 2] as Array[int])
	var by_peer := {}
	for e: Dictionary in killed_events():
		by_peer[e["peer"]] = e["payload"]
	assert_true(by_peer[1]["killer"])
	assert_eq(by_peer[1]["share"], 0.05)
	assert_true(player.book.count_of(&"jenny") > 0, "le tueur reçoit son tirage")


func test_chance_zero_never_drops_and_chance_one_always_drops() -> void:
	var never := _pinata(_jenny(0.0))
	hit_body(never, 500.0, HIT, 1)
	assert_eq(player.book.count_of(&"jenny"), 0, "chance 0,0 : rien")
	var always := _pinata(_jenny(1.0))
	hit_body(always, 500.0, HIT, 1)
	assert_eq(player.book.count_of(&"jenny"), 1, "chance 1,0 : toujours")
	assert_eq(killed_events().size(), 2, "monster_killed même sans butin")


func test_seeded_chance_is_deterministic() -> void:
	var outcomes: Array[int] = []
	for i in range(2):
		var before := player.book.count_of(&"jenny")
		var m := _pinata(_jenny(0.5))
		m._rng.seed = 12345
		hit_body(m, 500.0, HIT, 1)
		outcomes.append(player.book.count_of(&"jenny") - before)
	assert_eq(outcomes[0], outcomes[1], "même graine, même tirage")
	# Le premier tirage (randf) décide ; on le recalcule indépendamment.
	var probe := RandomNumberGenerator.new()
	probe.seed = 12345
	assert_eq(outcomes[0], 1 if probe.randf() < 0.5 else 0)


func test_lost_loot_is_logged_unknown_card() -> void:
	var m := _pinata([_rule(&"carte_qui_n_existe_pas")] as Array[LootRule])
	begin_expect_errors()
	hit_body(m, 500.0, HIT, 1)
	end_expect_errors(1)


func test_lost_loot_is_logged_full_book() -> void:
	var c := CardDef.new()
	c.id = FULL_CARD
	c.display_name = "t20"
	c.stack_max = 1
	Db.register_test_def(c)
	while player.book.free_slots_left() > 0:
		player.book.add_card(FULL_CARD, 1, &"test")
	var count := player.book.count_of(FULL_CARD)
	var m := _pinata([_rule(FULL_CARD)] as Array[LootRule])
	begin_expect_errors()
	hit_body(m, 500.0, HIT, 1)
	end_expect_errors(1)
	assert_eq(player.book.count_of(FULL_CARD), count, "rien d'ajouté dans un livre plein")
