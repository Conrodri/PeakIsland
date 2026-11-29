# Rôle : condition « une carte équipée porte le tag tag » — ARCHI §5.2.
# Exécution : serveur (validation) et client (affichage). Corps rempli par T7.
class_name EquippedTagCondition
extends Condition

@export var tag: StringName


func _is_met(player: Player) -> bool:
	return false
