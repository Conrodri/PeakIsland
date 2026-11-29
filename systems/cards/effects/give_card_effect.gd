# Rôle : effet de carte — donne count exemplaires de card_id — ARCHI §5.1.
# Exécution : serveur (apply). Corps rempli par T5.
class_name GiveCardEffect
extends CardEffect

@export var card_id: StringName
@export var count: int = 1


func apply(ctx: EffectContext) -> bool:
	return false
