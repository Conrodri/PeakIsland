# Rôle : action — retire count exemplaires de card_id du livre du joueur — ARCHI §5.2.
# Exécution : serveur. Refusée (can_execute faux) si le livre n'en contient pas assez.
class_name TakeCardAction
extends Action

@export var card_id: StringName
@export var count: int = 1


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("TakeCardAction.can_execute appelée hors serveur")
		return false
	if player == null or player.book == null:
		push_error("TakeCardAction('%s') : joueur ou livre absent" % card_id)
		return false
	if count <= 0:
		push_error("TakeCardAction('%s') : quantité invalide %d" % [card_id, count])
		return false
	if player.book.count_of(card_id) < count:
		push_warning("TakeCardAction : le joueur %d n'a pas %d '%s' (condition HasCardCondition manquante ?)"
				% [player.peer_id, count, card_id])
		return false
	return true


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	if not player.book.remove_card(card_id, count):
		push_error("TakeCardAction : retrait de %d '%s' au joueur %d impossible malgré la vérification"
				% [count, card_id, player.peer_id])
		return false
	return true
