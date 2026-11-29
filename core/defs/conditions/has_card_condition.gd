# Rôle : condition « le livre du joueur contient au moins count exemplaires de card_id » — ARCHI §5.2.
# Exécution : serveur (validation) et client (affichage). Corps rempli par T7.
class_name HasCardCondition
extends Condition

@export var card_id: StringName
@export var count: int = 1


func _is_met(player: Player) -> bool:
	return false
