# Rôle : action — donne count exemplaires de card_id au livre du joueur — ARCHI §5.2.
# Exécution : serveur.
class_name GiveCardAction
extends Action

@export var card_id: StringName
@export var count: int = 1


func execute(player: Player) -> void:
	if not Net.is_server():
		push_error("GiveCardAction.execute appelée hors serveur")
		return
	if player == null:
		push_error("GiveCardAction : joueur absent")
		return
	if count <= 0:
		push_error("GiveCardAction('%s') : quantité invalide %d" % [card_id, count])
		return
	var added := player.book.add_card(card_id, count, &"action")
	if added < count:
		# Livre plein : Book prévient le joueur (ARCHI §9.3) ; on garde la trace côté serveur.
		push_warning("GiveCardAction : %d/%d '%s' ajoutée(s) au joueur %d" % [added, count, card_id, player.peer_id])
