# Rôle : effet de carte — ramène le joueur à la taverne de Player.rest_site ; échoue si aucune — ARCHI §5.1.
# Exécution : serveur (apply). Corps rempli par T5.
class_name ReturnEffect
extends CardEffect


func apply(ctx: EffectContext) -> bool:
	return false
