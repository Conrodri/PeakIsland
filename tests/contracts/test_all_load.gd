# Rôle : charge chaque script (.gd), scène (.tscn) et ressource (.tres) du projet pour détecter les erreurs
# d'analyse et les fichiers illisibles que l'import ne signale pas (un script jamais chargé n'est pas analysé).
# Exécution : lanceur de tests headless.
extends TestCase

const SKIP_DIRS: Array[String] = ["res://.godot", "res://.verify", "res://.git", "res://docs"]
const EXTENSIONS: Array[String] = ["gd", "tscn", "tres"]


func test_every_file_loads() -> void:
	var files: Array[String] = []
	_collect("res://", files)
	assert_true(files.size() > 50, "fichiers trouvés : %d" % files.size())
	for path in files:
		var res := load(path)
		assert_not_null(res, "chargement de " + path)
		if res is GDScript:
			assert_true((res as GDScript).can_instantiate(), "script valide : " + path)


func _collect(dir_path: String, out: Array[String]) -> void:
	if dir_path.trim_suffix("/") in SKIP_DIRS:
		return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		fail("dossier illisible %s (%s)" % [dir_path, error_string(DirAccess.get_open_error())])
		return
	for sub in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.get_extension() in EXTENSIONS:
			out.append(dir_path.path_join(f))
