# Rôle : effet de carte — soigne le joueur de amount PV — ARCHI §5.1.
# Exécution : serveur (apply).
class_name HealEffect
extends CardEffect

@export var amount: float = 25.0


func apply(ctx: EffectContext) -> bool:
	if not Net.is_server():
		push_error("HealEffect.apply appelé hors serveur")
		return false
	if ctx == null or ctx.user == null or ctx.user.health == null:
		push_error("HealEffect.apply : contexte sans joueur ou sans Health")
		return false
	if ctx.user.health.is_dead():
		return false   # un mort ne se soigne pas : échec normal, rien n'est consommé
	ctx.user.health.heal(amount)
	return true


## Faux pour un mort (un mort ne se soigne pas).
func can_apply(ctx: EffectContext) -> bool:
	return ctx != null and ctx.user != null and ctx.user.health != null and not ctx.user.health.is_dead()


func validate() -> Array[String]:
	var out: Array[String] = []
	if amount <= 0.0:
		out.append("effet Heal : amount %s <= 0" % amount)
	return out
