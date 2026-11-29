# Rôle : condition de contexte (heure, site, zone) lue dans Game.get_context ; un champ vide est indifférent — ARCHI §5.2, §6.1.
# Exécution : serveur (validation) et client (affichage).
class_name ContextCondition
extends Condition

enum TimeOfDay { ANY, DAY, NIGHT }

@export var time: TimeOfDay = TimeOfDay.ANY
@export var site: StringName     # &"" = indifférent
@export var area: StringName     # &"" = indifférent


func _is_met(player: Player) -> bool:
	if player == null:
		push_error("ContextCondition : joueur absent")
		return false
	return _matches(_context_for(player))


## Contexte du joueur ({night, site, area}) ; isolé pour pouvoir être doublé en test.
func _context_for(player: Player) -> Dictionary:
	return Game.get_context(player.peer_id)


func _matches(ctx: Dictionary) -> bool:
	if not (ctx.has("night") and ctx.has("site") and ctx.has("area")):
		push_error("ContextCondition : contexte incomplet %s" % [ctx])
		return false
	var night := bool(ctx["night"])
	if time == TimeOfDay.DAY and night:
		return false
	if time == TimeOfDay.NIGHT and not night:
		return false
	if site != &"" and StringName(str(ctx["site"])) != site:
		return false
	if area != &"" and StringName(str(ctx["area"])) != area:
		return false
	return true
