# Rôle : action — ouvre l'interface de commerce de station_id chez le joueur (Game.open_trade) — ARCHI §5.2.
# Exécution : serveur.
class_name OpenTradeAction
extends Action

@export var station_id: StringName


func execute(player: Player) -> void:
	if not Net.is_server():
		push_error("OpenTradeAction.execute appelée hors serveur")
		return
	if player == null:
		push_error("OpenTradeAction : joueur absent")
		return
	# Ouverte depuis un dialogue : aucune station posée dans le monde, station_net_id vide.
	Game.open_trade(player.peer_id, station_id, &"")
