# Rôle : action — donne count exemplaires de card_id au livre du joueur — ARCHI §5.2.
# Exécution : serveur. Corps rempli par T7.
class_name GiveCardAction
extends Action

@export var card_id: StringName
@export var count: int = 1


func execute(player: Player) -> void:
	pass
