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
	if stat == &"" or duration_s <= 0.0:
		push_error("BuffEffect.apply : stat vide ou duration_s <= 0 (stat '%s', durée %s)" % [stat, duration_s])
		return false
	return ctx.user.equipment._add_buff(stat, amount, duration_s)
