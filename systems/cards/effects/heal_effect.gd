# Rôle : effet de carte — soigne le joueur de amount PV — ARCHI §5.1.
# Exécution : serveur (apply). Corps rempli par T5.
class_name HealEffect
extends CardEffect

@export var amount: float = 25.0


func apply(ctx: EffectContext) -> bool:
	return false
