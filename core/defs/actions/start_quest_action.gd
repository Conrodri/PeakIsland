# Rôle : action — démarre la quête quest_id pour le joueur — ARCHI §5.2.
# Exécution : serveur. Une quête déjà active, terminée ou aux prérequis non remplis n'est pas un échec de l'action
# (le choix « accepter la quête » reste rejouable sans bloquer le dialogue) : seule une quête inconnue l'est.
class_name StartQuestAction
extends Action

@export var quest_id: StringName


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("StartQuestAction.can_execute appelée hors serveur")
		return false
	if player == null:
		push_error("StartQuestAction : joueur absent")
		return false
	if Db.quest(quest_id) == null:
		push_error("StartQuestAction : quête inconnue '%s'" % quest_id)
		return false
	return true


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	if not Quests.start_quest(player.peer_id, quest_id):
		push_warning("StartQuestAction : quête '%s' non démarrée pour le joueur %d (déjà active, terminée ou prérequis)"
			% [quest_id, player.peer_id])
	return true
