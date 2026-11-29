# Rôle : action — émet event sur le bus avec payload (ex. delivered) — ARCHI §5.2.
# Exécution : serveur. Corps rempli par T7.
class_name EmitEventAction
extends Action

@export var event: StringName
@export var payload: Dictionary = {}


func execute(player: Player) -> void:
	pass
