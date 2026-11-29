# Rôle : action — émet event sur le bus avec payload (ex. delivered) — ARCHI §5.2.
# Exécution : serveur.
class_name EmitEventAction
extends Action

@export var event: StringName
@export var payload: Dictionary = {}


func execute(player: Player) -> void:
	if not Net.is_server():
		push_error("EmitEventAction.execute appelée hors serveur")
		return
	if player == null:
		push_error("EmitEventAction : joueur absent")
		return
	if event == &"":
		push_error("EmitEventAction : événement vide")
		return
	Events.emit_game(event, player.peer_id, payload.duplicate(true))
