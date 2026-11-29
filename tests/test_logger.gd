# Rôle : journal interne du lanceur de tests — compte les erreurs (push_error, SCRIPT ERROR) pour faire
# échouer le test en cours, sauf dans un bloc begin_expect_errors / end_expect_errors (tests/test_case.gd).
# Exécution : lanceur headless. Appelé depuis n'importe quel fil : accès protégés par un Mutex.
extends Logger

var _mutex := Mutex.new()
var _count: int = 0
var _expecting: bool = false
var _unexpected: Array[String] = []


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	_mutex.lock()
	_count += 1
	if not _expecting:
		var text := rationale if rationale != "" else code
		var where := "%s:%d" % [file.get_file(), line]
		for bt: ScriptBacktrace in script_backtraces:
			if bt != null and bt.get_frame_count() > 0:
				where = "%s:%d" % [bt.get_frame_file(0), bt.get_frame_line(0)]
				break
		_unexpected.append("%s (%s)" % [text, where])
	_mutex.unlock()


func _log_message(message: String, error: bool) -> void:
	pass


func error_count() -> int:
	_mutex.lock()
	var n := _count
	_mutex.unlock()
	return n


func set_expecting(on: bool) -> void:
	_mutex.lock()
	_expecting = on
	_mutex.unlock()


## Renvoie et vide la liste des erreurs inattendues.
func take_unexpected() -> Array[String]:
	_mutex.lock()
	var out := _unexpected.duplicate()
	_unexpected.clear()
	_expecting = false
	_mutex.unlock()
	return out
