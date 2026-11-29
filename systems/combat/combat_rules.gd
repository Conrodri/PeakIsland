# Rôle : règles de touche partagées par les attaques de zone (rocher, explosion) — ARCHI §11, §11.1.
# Exécution : SERVEUR (appelé pendant la résolution des coups).
class_name CombatRules
extends RefCounted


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
