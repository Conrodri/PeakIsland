# Rôle : condition sur l'état d'une quête du joueur (&"none" | &"active" | &"done") — ARCHI §5.2.
# Exécution : serveur (les quêtes cachées ne sont connues que du serveur).
class_name QuestStateCondition
extends Condition

@export var quest_id: StringName
@export var state: StringName = &"done"   # &"none" | &"active" | &"done"


func _is_met(player: Player) -> bool:
	if player == null:
		push_error("QuestStateCondition('%s') : joueur absent" % quest_id)
		return false
	if Net.is_server():
		return Quests.get_state(player.peer_id, quest_id) == state
	# Client : seules les quêtes visibles sont connues (journal local) ; une quête cachée y vaut &"none".
	for entry: Dictionary in Quests.get_local_log():
		if StringName(str(entry.get("id", ""))) == quest_id:
			return StringName(str(entry.get("state", ""))) == state
	return state == &"none"
