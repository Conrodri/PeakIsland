# Rôle : lanceur de tests headless — trouve tests/**/test_*.gd, exécute chaque méthode test_* d'une
# instance neuve de TestCase, quitte avec le code 0 (tout vert) ou 1 (au moins un échec) — ARCHI §18.
# Exécution : headless, pair hors-ligne (id 1 = serveur). Le lanceur ne démarre PAS Net.start_solo()
# (qui charge le monde) : un test qui veut une session complète l'appelle puis appelle Net.leave().
# Filtre facultatif : -- --test=<fragment de chemin>   (ex. -- --test=book)
extends Node

const TESTS_ROOT := "res://tests"
const TestLoggerScript := preload("res://tests/test_logger.gd")

var _logger: Logger
var _passed: int = 0
var _failed: int = 0
## Sauvegardes du lancement : jamais les vraies, propres à ce processus (plusieurs worktrees peuvent tester en même
## temps sur le même user://), vidées après chaque test pour qu'aucun état (épuisement, horloge…) ne fuie d'un test
## ou d'un lancement à l'autre.
var _test_save_dir: String = "user://test_saves_%d" % OS.get_process_id()


func _ready() -> void:
	_logger = TestLoggerScript.new()
	OS.add_logger(_logger)
	_run.call_deferred()


func _run() -> void:
	var code := await _run_all()
	OS.remove_logger(_logger)
	get_tree().quit(code)


func _run_all() -> int:
	if not _check_solo_peer():
		return 1
	var filter := _arg_value("--test=")
	var files: Array[String] = []
	_collect(TESTS_ROOT, files)
	files.sort()
	if filter != "":
		files = files.filter(func(p: String) -> bool: return p.contains(filter))
	print("=== Tests : %d fichier(s)%s ===" % [files.size(), "" if filter == "" else " (filtre « %s »)" % filter])
	if files.is_empty():
		print("ÉCHEC : aucun fichier de test trouvé")
		return 1
	_reset_test_saves()
	for path in files:
		await _run_file(path)
	_remove_dir_recursive(ProjectSettings.globalize_path(_test_save_dir))
	Save.save_dir = Save.DEFAULT_SAVE_DIR
	print("=== Résultat : %d réussi(s), %d échoué(s) ===" % [_passed, _failed])
	return 0 if _failed == 0 else 1


## Le mode solo repose sur le pair hors-ligne : serveur, identifiant 1.
func _check_solo_peer() -> bool:
	if not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if not multiplayer.is_server() or multiplayer.get_unique_id() != 1:
		print("ÉCHEC : pair hors-ligne inattendu (is_server=%s, id=%d)" % [multiplayer.is_server(), multiplayer.get_unique_id()])
		return false
	return true


func _run_file(path: String) -> void:
	var script := load(path) as GDScript
	if script == null or not script.can_instantiate():
		_report_fail(path, "<chargement>", ["script illisible ou en erreur"])
		return
	var methods: Array[String] = []
	for m: Dictionary in script.get_script_method_list():
		var n: String = m["name"]
		if n.begins_with("test_") and not methods.has(n):
			methods.append(n)
	if methods.is_empty():
		_report_fail(path, "<fichier>", ["aucune méthode test_*"])
		return
	for method in methods:
		await _run_method(script, path, method)


func _run_method(script: GDScript, path: String, method: String) -> void:
	var inst: Object = script.new()
	if not (inst is TestCase):
		_report_fail(path, method, ["la classe n'hérite pas de TestCase"])
		if inst is Node:
			(inst as Node).free()
		return
	var tc := inst as TestCase
	tc.name = method
	tc._logger = _logger
	_logger.call("take_unexpected")
	add_child(tc)
	await tc.before_each()
	await tc.call(method)
	await tc.after_each()
	var failures: Array[String] = tc._failures.duplicate()
	# Démontage complet AVANT de vider la surcouche Db : les nœuds du test (et leurs appels différés)
	# peuvent encore lire leurs défs de test. Les erreurs du démontage sont imputées à ce test.
	remove_child(tc)
	tc.queue_free()
	await get_tree().process_frame
	for e: String in _logger.call("take_unexpected"):
		failures.append("erreur inattendue : " + e)
	Db.clear_test_defs()
	Events.clear_ui_blocking()
	_reset_test_saves()
	if failures.is_empty():
		_passed += 1
		print("  ok    %s :: %s" % [path.trim_prefix(TESTS_ROOT + "/"), method])
	else:
		_report_fail(path, method, failures)


func _reset_test_saves() -> void:
	_remove_dir_recursive(ProjectSettings.globalize_path(_test_save_dir))
	Save.save_dir = _test_save_dir


func _remove_dir_recursive(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	for sub: String in DirAccess.get_directories_at(abs_path):
		_remove_dir_recursive(abs_path.path_join(sub))
	for f: String in DirAccess.get_files_at(abs_path):
		DirAccess.remove_absolute(abs_path.path_join(f))
	DirAccess.remove_absolute(abs_path)


func _report_fail(path: String, method: String, reasons: Array[String]) -> void:
	_failed += 1
	print("  ÉCHEC %s :: %s" % [path.trim_prefix(TESTS_ROOT + "/"), method])
	for r in reasons:
		print("        - " + r)


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		print("ÉCHEC : dossier illisible %s (%s)" % [dir_path, error_string(DirAccess.get_open_error())])
		return
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_collect(dir_path.path_join(sub), out)
	if dir_path == TESTS_ROOT:
		return  # racine = infrastructure du lanceur ; les tests sont dans tests/<système>/
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path.path_join(f))


func _arg_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""
