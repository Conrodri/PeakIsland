# Rôle : T18 — chaque refus d'usage de carte par le serveur est journalisé (push_warning) avec le joueur, l'uid,
# la carte et la cible (ARCHI §7.4) ; un usage accepté ne journalise rien.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur).
extends "res://tests/book/book_test_base.gd"



func before_each() -> void:
	super.before_each()
	capture_warnings()


## Avertissements de refus d'usage de carte captés.
func _refusals() -> Array[String]:
	var out: Array[String] = []
	for l: String in _log_capture.warnings():
		if l.contains("Book._req_use : refus"):
			out.append(l)
	return out


func test_unowned_card_refusal_is_logged() -> void:
	make_player()
	book.set_open(true)
	assert_eq(use(9999), &"missing")
	var logged := _refusals()
	assert_eq(logged.size(), 1, "un avertissement de refus")
	if logged.size() == 1:
		assert_true(logged[0].contains("« missing »"), "raison : %s" % logged[0])
		assert_true(logged[0].contains("joueur 1"), "joueur : %s" % logged[0])
		assert_true(logged[0].contains("uid 9999"), "uid : %s" % logged[0])


func test_forged_target_and_far_origin_refusals_are_logged() -> void:
	make_player()
	var fx := RecordEffect.new()
	# Carte AUTOGUIDÉE : seule à faire valider une cible jointe (une carte en visée libre l'ignore, §11.1).
	instant(&"t_caillou", 1, 99, fx_list(fx)).homing = true
	book.add_card(&"t_caillou", 3)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_caillou")
	assert_eq(use(uid, 987654), &"no_target")
	results.clear()
	book.request_use(uid, Vector3(0, 0, 60), Vector3.FORWARD, 0)
	assert_eq(results[-1]["reason"], &"range")
	var logged := _refusals()
	assert_eq(logged.size(), 2, "deux avertissements de refus : %s" % [logged])
	if logged.size() == 2:
		assert_true(logged[0].contains("« no_target »") and logged[0].contains("cible 987654")
				and logged[0].contains("t_caillou"), "cible falsifiée : %s" % logged[0])
		assert_true(logged[1].contains("« range »"), "origine lointaine : %s" % logged[1])
	assert_eq(book.count_of(&"t_caillou"), 3, "un refus ne consomme rien")
	assert_eq(fx.calls.size(), 0)


func test_accepted_use_logs_no_refusal() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"")
	assert_eq(_refusals().size(), 0)
