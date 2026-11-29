# Rôle : action — ouvre l'interface de commerce de station_id chez le joueur (Game.open_trade) — ARCHI §5.2.
# Exécution : serveur. Corps rempli par T7.
class_name OpenTradeAction
extends Action

@export var station_id: StringName


func execute(player: Player) -> void:
	pass
