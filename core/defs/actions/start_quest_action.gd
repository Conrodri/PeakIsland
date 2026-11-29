# Rôle : action — démarre la quête quest_id pour le joueur — ARCHI §5.2.
# Exécution : serveur.
class_name StartQuestAction
extends Action

@export var quest_id: StringName


func execute(player: Player) -> void:
	if not Net.is_server():
		push_error("StartQuestAction.execute appelée hors serveur")
		return
	if player == null:
		push_error("StartQuestAction : joueur absent")
		return
	if not Quests.start_quest(player.peer_id, quest_id):
		push_warning("StartQuestAction : quête '%s' non démarrée pour le joueur %d (déjà active, terminée ou prérequis)"
			% [quest_id, player.peer_id])
