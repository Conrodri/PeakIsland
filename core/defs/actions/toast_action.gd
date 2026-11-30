# Rôle : action — affiche text chez le joueur (Game.notify) — ARCHI §5.2.
# Exécution : serveur.
class_name ToastAction
extends Action

@export var text: String


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("ToastAction.can_execute appelée hors serveur")
		return false
	if player == null:
		push_error("ToastAction : joueur absent")
		return false
	return true


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	Game.notify(player.peer_id, text)
	return true
