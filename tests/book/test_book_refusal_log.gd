# Rôle : T18 — chaque refus d'usage de carte par le serveur est journalisé (push_warning) avec le joueur, l'uid,
# la carte et la cible (ARCHI §7.4) ; un usage accepté ne journalise rien.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur).
extends "res://tests/book/book_test_base.gd"


## Capture des avertissements pendant un test.
class WarningCapture extends Logger:
	var _mutex := Mutex.new()
	var lines: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		lines.append(rationale if rationale != "" else code)
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func refusals() -> Array[String]:
		_mutex.lock()
		var out: Array[String] = []
		for l in lines:
			if l.contains("Book._req_use : refus"):
				out.append(l)
		_mutex.unlock()
		return out


var _capture: WarningCapture


func before_each() -> void:
	super.before_each()
	_capture = WarningCapture.new()
	OS.add_logger(_capture)


func after_each() -> void:
	OS.remove_logger(_capture)
	super.after_each()


func test_unowned_card_refusal_is_logged() -> void:
	make_player()
	book.set_open(true)
	assert_eq(use(9999), &"missing")
	var logged := _capture.refusals()
	assert_eq(logged.size(), 1, "un avertissement de refus")
	if logged.size() == 1:
		assert_true(logged[0].contains("« missing »"), "raison : %s" % logged[0])
		assert_true(logged[0].contains("joueur 1"), "joueur : %s" % logged[0])
		assert_true(logged[0].contains("uid 9999"), "uid : %s" % logged[0])


func test_forged_target_and_far_origin_refusals_are_logged() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))   # ciblage AIM
	book.add_card(&"t_caillou", 3)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_caillou")
	assert_eq(use(uid, 987654), &"no_target")
	results.clear()
	book.request_use(uid, Vector3(0, 0, 60), Vector3.FORWARD, 0)
	assert_eq(results[-1]["reason"], &"range")
	var logged := _capture.refusals()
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
	assert_eq(_capture.refusals().size(), 0)
