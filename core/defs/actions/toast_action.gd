# Rôle : action — affiche text chez le joueur (Game.notify) — ARCHI §5.2.
# Exécution : serveur.
class_name ToastAction
extends Action

@export var text: String


func execute(player: Player) -> void:
	if not Net.is_server():
		push_error("ToastAction.execute appelée hors serveur")
		return
	if player == null:
		push_error("ToastAction : joueur absent")
		return
	Game.notify(player.peer_id, text)
