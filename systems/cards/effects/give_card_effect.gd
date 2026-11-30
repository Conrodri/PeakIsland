# Rôle : effet de carte — donne count exemplaires de card_id — ARCHI §5.1.
# Exécution : serveur (apply). Échoue sans rien donner si le livre n'a pas la place pour tout (§9.3 règle 5).
class_name GiveCardEffect
extends CardEffect

const SOURCE := &"card_effect"   # source de l'événement card_obtained

@export var card_id: StringName
@export var count: int = 1


func apply(ctx: EffectContext) -> bool:
	if not Net.is_server():
		push_error("GiveCardEffect.apply appelé hors serveur")
		return false
	if ctx == null or ctx.user == null or ctx.user.book == null:
		push_error("GiveCardEffect.apply : contexte sans joueur ou sans Book")
		return false
	if card_id == &"" or count <= 0:
		push_error("GiveCardEffect.apply : card_id vide ou count <= 0 ('%s', %d)" % [card_id, count])
		return false
	var book: Book = ctx.user.book
	if book.room_for(card_id) < count:
		book.notify_full(card_id)
		return false
	return book.add_card(card_id, count, SOURCE) == count


## Faux (et le joueur prévenu) si le livre n'a pas la place pour les count exemplaires.
func can_apply(ctx: EffectContext) -> bool:
	if ctx == null or ctx.user == null or ctx.user.book == null or card_id == &"" or count <= 0:
		return false
	if ctx.user.book.room_for(card_id) < count:
		ctx.user.book.notify_full(card_id)
		return false
	return true


func validate() -> Array[String]:
	var out: Array[String] = []
	if count <= 0:
		out.append("effet GiveCard : count %d <= 0" % count)
	return out


func granted_cards() -> Array[StringName]:
	return [card_id] as Array[StringName]
