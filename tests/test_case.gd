# Rôle : classe de base des tests (assertions, attentes, erreurs attendues) — ARCHI §18.
# Exécution : lanceur headless (tests/test_runner.tscn), pair hors-ligne id 1 = serveur.
# Usage : un fichier tests/<système>/test_*.gd, « extends TestCase », méthodes test_* (await permis).
# Une instance neuve par méthode : before_each() → test_*() → after_each(). Les nœuds ajoutés par
# add_child sont libérés avec l'instance. Toute erreur journalisée pendant un test le fait échouer,
# sauf entre begin_expect_errors() et end_expect_errors().
class_name TestCase
extends Node

const EXPECT_BEGIN := ">>> ERREURS ATTENDUES : début"
const EXPECT_END := ">>> ERREURS ATTENDUES : fin"

var _failures: Array[String] = []
var _logger: Object              # TestLogger du lanceur (tests/test_logger.gd), null hors lanceur
var _expect_mark: int = -1


## À surcharger : préparation avant chaque méthode test_*.
func before_each() -> void:
	pass


## À surcharger : nettoyage après chaque méthode test_*.
func after_each() -> void:
	pass


# --- Assertions ----------------------------------------------------------------------------------

func assert_true(condition: bool, msg: String = "") -> void:
	if not condition:
		_fail("attendu vrai", msg)


func assert_false(condition: bool, msg: String = "") -> void:
	if condition:
		_fail("attendu faux", msg)


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if not _values_equal(actual, expected):
		_fail("attendu %s (%s), obtenu %s (%s)" % [
			var_to_str(expected), type_string(typeof(expected)),
			var_to_str(actual), type_string(typeof(actual))], msg)


func assert_null(value: Variant, msg: String = "") -> void:
	if value != null:
		_fail("attendu null, obtenu %s" % [value], msg)


func assert_not_null(value: Variant, msg: String = "") -> void:
	if value == null:
		_fail("attendu non null", msg)


## Échec inconditionnel.
func fail(msg: String) -> void:
	_fail("échec", msg)


# --- Attentes ------------------------------------------------------------------------------------

func wait_frames(n: int = 1) -> void:
	for i in range(n):
		await get_tree().process_frame


func wait_physics_frames(n: int = 1) -> void:
	for i in range(n):
		await get_tree().physics_frame


func wait_seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Attend qu'une condition devienne vraie (sondée à chaque image, délai en temps réel). Renvoie son état final :
## c'est à l'appelant de l'asserter. À préférer à wait_seconds : pas de marge fragile, rapide quand tout va bien.
func wait_until(cond: Callable, timeout_s: float = 3.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while not bool(cond.call()) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return bool(cond.call())


# --- Erreurs attendues ---------------------------------------------------------------------------

## Ouvre un bloc où des erreurs (push_error…) sont attendues : elles ne font pas échouer le test,
## et tools/verify.ps1 ignore les lignes d'erreur du journal situées entre les deux marqueurs.
func begin_expect_errors() -> void:
	print(EXPECT_BEGIN)
	_expect_mark = _logger.call("error_count") if _logger != null else 0
	if _logger != null:
		_logger.call("set_expecting", true)


## Ferme le bloc ; renvoie le nombre d'erreurs journalisées dedans et échoue s'il est < min_count.
func end_expect_errors(min_count: int = 1) -> int:
	var n := 0
	if _logger != null:
		_logger.call("set_expecting", false)
		n = int(_logger.call("error_count")) - _expect_mark
	print("%s (%d)" % [EXPECT_END, n])
	_expect_mark = -1
	if _logger != null and n < min_count:
		_fail("au moins %d erreur(s) attendue(s), %d journalisée(s)" % [min_count, n], "")
	return n


# --- Interne (lanceur) ---------------------------------------------------------------------------

func _fail(what: String, msg: String) -> void:
	var where := ""
	var stack := get_stack()
	for frame: Dictionary in stack:
		var src: String = frame.get("source", "")
		if not src.ends_with("test_case.gd"):
			where = "%s:%d" % [src.get_file(), int(frame.get("line", 0))]
			break
	var text := what if msg == "" else "%s — %s" % [msg, what]
	_failures.append("%s (%s)" % [text, where] if where != "" else text)


func _values_equal(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	var numeric := [TYPE_INT, TYPE_FLOAT]
	var stringy := [TYPE_STRING, TYPE_STRING_NAME]
	if ta == tb:
		if ta == TYPE_FLOAT:
			return is_equal_approx(a, b)
		return a == b
	if ta in numeric and tb in numeric:
		return is_equal_approx(float(a), float(b))
	if ta in stringy and tb in stringy:
		return String(a) == String(b)
	return false
