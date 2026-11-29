# Rôle : action — ouvre l'interface de commerce de station_id chez le joueur (Game.open_trade) — ARCHI §5.2.
# Exécution : serveur. station_net_id = PNJ du dialogue en cours (Interactor.get_dialogue_npc_id) : le Crafter
# vérifie la proximité de ce PNJ à chaque achat ; &"" hors dialogue (récompense de quête).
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
	if player.interactor == null:
		push_error("OpenTradeAction : joueur %d sans Interactor" % player.peer_id)
		return
	Game.open_trade(player.peer_id, station_id, player.interactor.get_dialogue_npc_id())
