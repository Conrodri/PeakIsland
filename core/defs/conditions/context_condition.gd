# Rôle : condition de contexte (heure, météo, site, zone) lue dans Game.get_context ; un champ vide est indifférent — ARCHI §5.2, §6.1.
# Exécution : serveur (validation) et client (affichage).
class_name ContextCondition
extends Condition

enum TimeOfDay { ANY, DAY, NIGHT }

@export var time: TimeOfDay = TimeOfDay.ANY
@export var site: StringName     # &"" = indifférent
@export var area: StringName     # &"" = indifférent
@export var weather: StringName  # &"" = indifférent ; sinon &"sunny" | &"cloudy" | &"rain" | &"storm" (§15.1)


func _is_met(player: Player) -> bool:
	if player == null:
		return _fail("ContextCondition : joueur absent")
	return _matches(_context_for(player))


## Contexte du joueur ({night, site, area}) ; isolé pour pouvoir être doublé en test.
func _context_for(player: Player) -> Dictionary:
	# Lieu exigé mais joueur ou monde absent : Game.get_context renverrait site/area &"", ce qui avec negate
	# donnerait « vrai » hors monde (R2 F10). Un contexte vide est incomplet : _matches le traite en ERREUR.
	if (site != &"" or area != &"") and (Game.get_player(player.peer_id) == null or Game.get_world() == null):
		return {}
	return Game.get_context(player.peer_id)


func _matches(ctx: Dictionary) -> bool:
	if not (ctx.has("night") and ctx.has("site") and ctx.has("area")):
		return _fail("ContextCondition : contexte incomplet %s" % [ctx])
	var night := bool(ctx["night"])
	if time == TimeOfDay.DAY and night:
		return false
	if time == TimeOfDay.NIGHT and not night:
		return false
	if site != &"" and StringName(str(ctx["site"])) != site:
		return false
	if area != &"" and StringName(str(ctx["area"])) != area:
		return false
	if weather != &"":
		if not ctx.has("weather"):
			return _fail("ContextCondition : contexte sans météo %s" % [ctx])
		if StringName(str(ctx["weather"])) != weather:
			return false
	return true
