# Rôle : T20 (R2 M2, F10) — Condition est tri-état : une ERREUR vaut toujours « non remplie », negate ou non.
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1).
extends TestCase

const Doubles := preload("res://tests/quests/quest_doubles.gd")


class _Failing:
	extends Condition
	func _is_met(_p: Player) -> bool:
		return _fail("_Failing : erreur d'essai")


class _Yes:
	extends Condition
	func _is_met(_p: Player) -> bool:
		return true


func test_error_is_false_even_with_negate() -> void:
	var c := _Failing.new()
	begin_expect_errors()
	assert_eq(c.evaluate(null), Condition.Result.ERROR)
	assert_false(c.check(null))
	c.negate = true
	assert_eq(c.evaluate(null), Condition.Result.ERROR, "negate n'inverse pas une erreur")
	assert_false(c.check(null), "erreur + negate = faux")
	end_expect_errors(3)


func test_met_and_not_met_still_follow_negate() -> void:
	var c := _Yes.new()
	assert_eq(c.evaluate(null), Condition.Result.MET)
	assert_true(c.check(null))
	c.negate = true
	assert_eq(c.evaluate(null), Condition.Result.NOT_MET)
	assert_false(c.check(null))


func test_error_state_does_not_leak_to_next_evaluation() -> void:
	var c := _Failing.new()
	begin_expect_errors()
	c.evaluate(null)
	end_expect_errors(1)
	var d := _Yes.new()
	assert_true(d.check(null))


func test_all_met_with_negated_error_is_false() -> void:
	var c := HasCardCondition.new()
	c.card_id = &"x"
	c.negate = true   # joueur absent : erreur ; « ne possède pas x » ne doit PAS devenir vrai
	begin_expect_errors()
	assert_false(Condition.all_met([c] as Array[Condition], null))
	end_expect_errors(1)


func test_negated_site_condition_outside_world_is_false() -> void:
	# R2 F10 : « pas en ville » ne doit pas être vrai quand le joueur n'est pas dans le monde (contexte vide).
	var p := Doubles.make_player(7)
	var c := ContextCondition.new()
	c.site = &"blemont"
	c.negate = true
	begin_expect_errors()
	assert_eq(c.evaluate(p), Condition.Result.ERROR)
	assert_false(c.check(p))
	end_expect_errors(2)
	p.free()


func test_time_only_condition_does_not_need_world() -> void:
	var p := Doubles.make_player(7)
	var c := ContextCondition.new()
	c.time = ContextCondition.TimeOfDay.DAY
	assert_eq(c.evaluate(p), Condition.Result.MET, "jour par défaut hors monde, sans erreur")
	p.free()
