# Rôle : condition « une carte équipée porte le tag tag » — ARCHI §5.2.
# Exécution : serveur (validation) et client (affichage).
class_name EquippedTagCondition
extends Condition

@export var tag: StringName


func _is_met(player: Player) -> bool:
	if player == null or player.equipment == null:
		push_error("EquippedTagCondition('%s') : joueur ou équipement absent" % tag)
		return false
	for t: StringName in player.equipment.get_tags():
		if t == tag:
			return true
	return false
