# Rôle : effet de carte — bonus temporaire de amount sur la statistique stat pendant duration_s — ARCHI §5.1.
# Exécution : serveur (apply). Le bonus est tenu par Equipment (get_stat l'additionne tant qu'il dure).
class_name BuffEffect
extends CardEffect

@export var stat: StringName
@export var amount: float = 0.0
@export var duration_s: float = 30.0


func apply(ctx: EffectContext) -> bool:
	if not Net.is_server():
		push_error("BuffEffect.apply appelé hors serveur")
		return false
	if ctx == null or ctx.user == null or ctx.user.equipment == null:
		push_error("BuffEffect.apply : contexte sans joueur ou sans Equipment")
		return false
	return ctx.user.equipment.add_buff(stat, amount, duration_s)


## Faux si le joueur n'a pas d'Equipment ou si Equipment.add_buff refuserait (stat vide, durée nulle).
func can_apply(ctx: EffectContext) -> bool:
	return ctx != null and ctx.user != null and ctx.user.equipment != null and stat != &"" and duration_s > 0.0


func validate() -> Array[String]:
	var out: Array[String] = []
	if not (stat in Db.STATS):
		out.append("effet Buff : statistique '%s' inconnue (catalogue Db.STATS %s)" % [stat, Db.STATS])
	if duration_s <= 0.0:
		out.append("effet Buff : duration_s %s <= 0" % duration_s)
	return out
