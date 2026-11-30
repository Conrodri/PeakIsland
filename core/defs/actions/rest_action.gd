# Rôle : action — soin complet et point de réapparition (Player.rest_site = site courant) — ARCHI §5.2.
# Exécution : serveur.
class_name RestAction
extends Action


func can_execute(player: Player) -> bool:
	if not Net.is_server():
		push_error("RestAction.can_execute appelée hors serveur")
		return false
	if player == null:
		push_error("RestAction : joueur absent")
		return false
	if player.health == null:
		push_error("RestAction : joueur %d sans Health" % player.peer_id)
		return false
	return true


func execute(player: Player) -> bool:
	if not can_execute(player):
		return false
	player.health.heal(player.health.max_hp)
	var site := _site_for(player)
	if site == &"":
		push_warning("RestAction : joueur %d hors de tout site, point de réapparition inchangé" % player.peer_id)
		return true
	player.rest_site = site
	return true


## Site courant du joueur (Game.get_context) ; isolé pour pouvoir être doublé en test.
func _site_for(player: Player) -> StringName:
	return StringName(str(Game.get_context(player.peer_id).get("site", "")))
