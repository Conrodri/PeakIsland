# Rôle : classe de base des effets de carte (sous-classes dans systems/cards/effects/) — ARCHI §5.1.
# Exécution : serveur (apply) ; la donnée est chargée sur chaque pair.
class_name CardEffect
extends Resource


## SERVEUR. faux = échec, la charge n'est pas consommée.
func apply(ctx: EffectContext) -> bool:
	return true
