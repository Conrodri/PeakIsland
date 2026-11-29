# Rôle : règles de touche partagées par toutes les attaques (projectile, explosion, rocher, mêlée) — ARCHI §11, §11.1, §21.
# Exécution : SERVEUR (appelé pendant la résolution des coups).
class_name CombatRules
extends RefCounted


## Le coup décrit par info peut-il toucher cette Hurtbox ? Jeu coopératif PvE (§21) : un coup venu d'un joueur
## (source_peer ≠ 0) ne touche jamais un joueur, lanceur compris ; un coup de monstre ou de l'environnement
## (source_peer 0) touche tout le monde. Point unique à changer pour le PvP.
static func can_hit(info: DamageInfo, hurtbox: Hurtbox) -> bool:
	if info == null or hurtbox == null:
		push_error("CombatRules.can_hit : info ou hurtbox null (info %s, hurtbox %s)" % [info, hurtbox])
		return false
	if info.source_peer == 0:
		return true
	return not (hurtbox.get_entity() is Player)


## Une Hurtbox de zone &"body" par entité, parmi les résultats d'un intersect_shape (couche HURTBOX).
## Une attaque de zone ne touche jamais une zone spéciale (œil…) : une entité dont seule une zone spéciale
## est dans la forme n'est pas touchée. Ne dépend pas de Monster.get_body_hurtbox().
static func body_hurtboxes(hits: Array[Dictionary]) -> Array[Hurtbox]:
	var out: Array[Hurtbox] = []
	var seen: Array[Node] = []
	for r: Dictionary in hits:
		var hb := r.get("collider") as Hurtbox
		if hb == null or hb.zone != &"body":
			continue
		var entity := hb.get_entity()
		if entity == null or seen.has(entity):
			continue
		seen.append(entity)
		out.append(hb)
	return out
