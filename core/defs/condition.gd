# Rôle : classe de base des conditions (dialogues, quêtes, recettes, usages de carte) — ARCHI §5.2.
# Exécution : serveur (validation) et client (affichage) ; sous-classes dans core/defs/conditions/.
class_name Condition
extends Resource

@export var negate: bool = false


## À surcharger par les sous-classes.
func _is_met(player: Player) -> bool:
	return true


## Résultat de la condition, negate appliqué.
func check(player: Player) -> bool:
	return _is_met(player) != negate


## Vrai si toutes les conditions sont remplies (liste vide = vrai). Une entrée nulle est une erreur de données.
static func all_met(list: Array[Condition], player: Player) -> bool:
	for c: Condition in list:
		if c == null:
			push_error("Condition.all_met : condition nulle dans la liste")
			return false
		if not c.check(player):
			return false
	return true
