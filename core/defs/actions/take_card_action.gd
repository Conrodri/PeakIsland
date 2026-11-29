# Rôle : action — retire count exemplaires de card_id du livre du joueur — ARCHI §5.2.
# Exécution : serveur.
class_name TakeCardAction
extends Action

@export var card_id: StringName
@export var count: int = 1


func execute(player: Player) -> void:
	if not Net.is_server():
		push_error("TakeCardAction.execute appelée hors serveur")
		return
	if player == null:
		push_error("TakeCardAction : joueur absent")
		return
	if count <= 0:
		push_error("TakeCardAction('%s') : quantité invalide %d" % [card_id, count])
		return
	if not player.book.remove_card(card_id, count):
		push_warning("TakeCardAction : le joueur %d n'a pas %d '%s' (condition HasCardCondition manquante ?)"
			% [player.peer_id, count, card_id])
