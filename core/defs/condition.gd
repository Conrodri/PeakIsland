# Rôle : classe de base des conditions (dialogues, quêtes, recettes, usages de carte) — ARCHI §5.2.
# Exécution : serveur (validation) et client (affichage) ; sous-classes dans core/defs/conditions/.
# Tri-état : evaluate() renvoie MET, NOT_MET ou ERROR. Une ERREUR (donnée ou contexte invalide, journalisée par
# la sous-classe via _fail) vaut toujours « non remplie », même avec negate : negate n'inverse que MET / NOT_MET.
class_name Condition
extends Resource

enum Result { NOT_MET, MET, ERROR }

@export var negate: bool = false

var _errored: bool = false   # posé par _fail() pendant _is_met ; remis à zéro par evaluate()


## À surcharger par les sous-classes. Sur une erreur, appeler `return _fail("message")`.
func _is_met(player: Player) -> bool:
	return true


## Journalise une erreur de donnée/contexte et marque l'évaluation en cours comme ERREUR ; renvoie faux.
func _fail(message: String) -> bool:
	push_error(message)
	_errored = true
	return false


## Résultat tri-état, negate appliqué aux seuls MET / NOT_MET.
func evaluate(player: Player) -> Result:
	_errored = false
	var met := _is_met(player)
	if _errored:
		_errored = false
		return Result.ERROR
	return Result.MET if met != negate else Result.NOT_MET


## Vrai seulement si evaluate() == MET (une ERREUR donne faux, negate ou non).
func check(player: Player) -> bool:
	return evaluate(player) == Result.MET


## Vrai si toutes les conditions sont remplies (liste vide = vrai). Une entrée nulle est une erreur de données.
static func all_met(list: Array[Condition], player: Player) -> bool:
	for c: Condition in list:
		if c == null:
			push_error("Condition.all_met : condition nulle dans la liste")
			return false
		if not c.check(player):
			return false
	return true
