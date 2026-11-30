# Rôle : action — ouvre le magasin station_id du PNJ du dialogue en cours — ARCHI §5.2, §12.
# Exécution : serveur. N'existe que dans un choix de dialogue : elle enregistre le magasin dans la session de
# l'Interactor (set_trade_station) — le Crafter n'accepte un achat au PNJ que pour CE magasin — puis ouvre
# l'interface chez le joueur (Game.open_trade, station_net_id = PNJ du dialogue). Hors dialogue (récompense de
# quête) elle est refusée : aucun commerce sans PNJ à proximité.
class_name OpenTradeAction
extends Action

@export var station_id: StringName


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("OpenTradeAction.can_execute appelée hors serveur")
		return false
	if player == null:
		push_error("OpenTradeAction : joueur absent")
		return false
	if station_id == &"":
		push_error("OpenTradeAction : station vide")
		return false
	if player.interactor == null:
		push_error("OpenTradeAction : joueur %d sans Interactor" % player.peer_id)
		return false
	if player.interactor.get_dialogue_npc_id() == &"":
		push_error("OpenTradeAction('%s') hors dialogue (joueur %d) : un magasin ne s'ouvre que depuis un choix de dialogue"
				% [station_id, player.peer_id])
		return false
	return true


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	player.interactor.set_trade_station(station_id)
	Game.open_trade(player.peer_id, station_id, player.interactor.get_dialogue_npc_id())
	return true
