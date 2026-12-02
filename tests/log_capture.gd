# Rôle : capteur de journal des tests — garde les avertissements (push_warning : refus serveur journalisés, ARCHI §7.4)
# et les erreurs (push_error, SCRIPT ERROR) émis pendant qu'il est installé (le lanceur, lui, ne compte que les erreurs).
# Exécution : tests (TestCase.capture_warnings() l'installe et le retire à la fin du test) et processus du test
# multijoueur (tests/mp/mp_autotest.gd). Appelé depuis n'importe quel fil : accès protégés par un Mutex.
class_name LogCapture
extends Logger

var _mutex := Mutex.new()
var _warnings: Array[String] = []
var _errors: Array[String] = []


func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	_mutex.lock()
	if error_type == ERROR_TYPE_WARNING:
		_warnings.append(("%s %s" % [code, rationale]).strip_edges())
	else:
		var text := rationale if rationale != "" else code
		var where := "%s:%d" % [file.get_file(), line]
		for bt: ScriptBacktrace in script_backtraces:
			if bt != null and bt.get_frame_count() > 0:
				where = "%s:%d" % [bt.get_frame_file(0), bt.get_frame_line(0)]
				break
		_errors.append("%s (%s)" % [text, where])
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass


## Tous les avertissements captés.
func warnings() -> Array[String]:
	_mutex.lock()
	var out := _warnings.duplicate()
	_mutex.unlock()
	return out


## Avertissements qui contiennent chacun des fragments donnés.
func warnings_with(parts: Array) -> Array[String]:
	var out: Array[String] = []
	for w: String in warnings():
		var all := true
		for p: String in parts:
			if not w.contains(p):
				all = false
				break
		if all:
			out.append(w)
	return out


## Vrai si un avertissement contient tous les fragments.
func has_warning(parts: Array) -> bool:
	return not warnings_with(parts).is_empty()


func errors() -> Array[String]:
	_mutex.lock()
	var out := _errors.duplicate()
	_mutex.unlock()
	return out
