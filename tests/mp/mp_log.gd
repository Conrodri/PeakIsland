# Rôle : T18 — journal interne d'un processus du test à deux instances : garde les avertissements (refus serveur
# journalisés, ARCHI §7.4) et les erreurs (push_error, SCRIPT ERROR, erreurs du moteur) pour que le scénario les
# vérifie lui-même, en plus du contrôle des journaux par tools/mp_test.ps1.
# Exécution : serveur et client du test multijoueur. Appelé depuis n'importe quel fil : accès protégés par un Mutex.
extends Logger

var _mutex := Mutex.new()
var _warnings: Array[String] = []
var _errors: Array[String] = []


func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var text := rationale if rationale != "" else code
	_mutex.lock()
	if error_type == ERROR_TYPE_WARNING:
		_warnings.append(text)
	else:
		var where := "%s:%d" % [file.get_file(), line]
		for bt: ScriptBacktrace in script_backtraces:
			if bt != null and bt.get_frame_count() > 0:
				where = "%s:%d" % [bt.get_frame_file(0), bt.get_frame_line(0)]
				break
		_errors.append("%s (%s)" % [text, where])
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass


## Avertissements qui contiennent chacun des fragments donnés.
func warnings_with(parts: Array[String]) -> Array[String]:
	var out: Array[String] = []
	_mutex.lock()
	for w in _warnings:
		var all := true
		for p in parts:
			if not w.contains(p):
				all = false
				break
		if all:
			out.append(w)
	_mutex.unlock()
	return out


func errors() -> Array[String]:
	_mutex.lock()
	var out := _errors.duplicate()
	_mutex.unlock()
	return out
