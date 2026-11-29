# Rôle : condition sur l'état d'une quête du joueur (&"none" | &"active" | &"done") — ARCHI §5.2.
# Exécution : serveur (les quêtes cachées ne sont connues que du serveur). Corps rempli par T7.
class_name QuestStateCondition
extends Condition

@export var quest_id: StringName
@export var state: StringName = &"done"   # &"none" | &"active" | &"done"


func _is_met(player: Player) -> bool:
	return false
