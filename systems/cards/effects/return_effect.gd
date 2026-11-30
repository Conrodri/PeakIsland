# Rôle : effet de carte — ramène le joueur à la taverne de Player.rest_site ; échoue si aucune — ARCHI §5.1.
# Exécution : serveur (apply).
class_name ReturnEffect
extends CardEffect

const RESPAWN_KIND := &"tavern"


func apply(ctx: EffectContext) -> bool:
	if not Net.is_server():
		push_error("ReturnEffect.apply appelé hors serveur")
		return false
	if ctx == null or ctx.user == null:
		push_error("ReturnEffect.apply : contexte sans joueur")
		return false
	if ctx.user.rest_site == &"":
		return false   # jamais reposé dans une taverne : échec normal, la carte n'est pas consommée
	var world := CardServices.get_world()
	if world == null:
		push_error("ReturnEffect.apply : aucun monde chargé (rest_site '%s')" % [ctx.user.rest_site])
		return false
	var pos := world.get_respawn_position(ctx.user.rest_site, RESPAWN_KIND)
	if not pos.is_finite():
		# Site inconnu du monde (World.NO_POSITION, déjà journalisé par World) : échec, la carte n'est pas consommée.
		push_error("ReturnEffect.apply : taverne de '%s' introuvable, joueur %d non déplacé" % [ctx.user.rest_site, ctx.user.peer_id])
		return false
	ctx.user.teleport(pos)
	return true


## Faux si le joueur ne s'est jamais reposé dans une taverne ou si aucun monde n'est chargé.
func can_apply(ctx: EffectContext) -> bool:
	return ctx != null and ctx.user != null and ctx.user.rest_site != &"" and CardServices.get_world() != null
