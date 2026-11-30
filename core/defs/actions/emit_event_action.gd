# Rôle : action — émet event sur le bus avec payload (ex. delivered) — ARCHI §5.2.
# Exécution : serveur.
class_name EmitEventAction
extends Action

@export var event: StringName
@export var payload: Dictionary = {}


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("EmitEventAction.can_execute appelée hors serveur")
		return false
	if player == null:
		push_error("EmitEventAction : joueur absent")
		return false
	if event == &"":
		push_error("EmitEventAction : événement vide")
		return false
	return true


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	Events.emit_game(event, player.peer_id, payload.duplicate(true))
	return true
