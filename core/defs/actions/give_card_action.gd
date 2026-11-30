# Rôle : action — donne count exemplaires de card_id au livre du joueur — ARCHI §5.2.
# Exécution : serveur. Refusée (can_execute faux) si le livre n'a pas la place pour TOUS les exemplaires.
class_name GiveCardAction
extends Action

@export var card_id: StringName
@export var count: int = 1


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("GiveCardAction.can_execute appelée hors serveur")
		return false
	if player == null or player.book == null:
		push_error("GiveCardAction('%s') : joueur ou livre absent" % card_id)
		return false
	if count <= 0:
		push_error("GiveCardAction('%s') : quantité invalide %d" % [card_id, count])
		return false
	if player.book.room_for(card_id) < count:
		push_warning("GiveCardAction : livre du joueur %d plein, %d '%s' refusée(s)" % [player.peer_id, count, card_id])
		return false
	return true


func card_wants() -> Dictionary:
	return {card_id: count}


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	var added := player.book.add_card(card_id, count, &"action")
	if added < count:
		push_error("GiveCardAction : %d/%d '%s' ajoutée(s) au joueur %d malgré la place vérifiée"
				% [added, count, card_id, player.peer_id])
		return false
	return true
