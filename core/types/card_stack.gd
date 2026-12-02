# Rôle : pile de cartes d'un livre (objet d'exécution, non Resource) — ARCHI §5.1, §9.
# Exécution : les deux (état serveur, copie chez le propriétaire).
class_name CardStack
extends RefCounted

var uid: int                 # unique dans le livre du joueur
var card_id: StringName
var count: int = 1
var charges_left: int = 0
var expires_at: float = 0.0  # temps serveur ; 0 = jamais, ou décompte figé (voir left_s)
var left_s: float = 0.0      # carte qui ne s'use qu'équipée (CardDef.lifetime_while_equipped), rangée : secondes
                             # restantes, figées (expires_at = 0) ; 0 sinon. Book.to_dict y écrit aussi le temps
                             # restant d'une telle carte en train de brûler (instantané pour la sauvegarde).
var in_page: bool = false    # vrai = exemplaire rangé dans la page numérotée de sa carte (count = 1)


## Définition de la carte (via Db). null + erreur journalisée par Db si l'id est inconnu.
func def() -> CardDef:
	return Db.card(card_id)


## Secondes avant expiration (décompte en cours, ou temps figé d'une carte rangée) ; -1 si la pile n'expire pas.
func time_left(now: float) -> float:
	if expires_at > 0.0:
		return maxf(0.0, expires_at - now)
	if left_s > 0.0:
		return left_s
	return -1.0


## Vrai si le temps de la pile est figé (carte qui ne s'use qu'équipée, rangée).
func is_paused() -> bool:
	return expires_at <= 0.0 and left_s > 0.0


## Dictionnaire sérialisable (RPC et JSON). card_id est écrit en String.
func to_dict() -> Dictionary:
	return {
		"uid": uid,
		"card_id": String(card_id),
		"count": count,
		"charges_left": charges_left,
		"expires_at": expires_at,
		"left_s": left_s,
		"in_page": in_page,
	}


## Reconstruit une pile. null + push_error si card_id ou uid manque.
static func from_dict(d: Dictionary) -> CardStack:
	if not d.has("card_id") or not d.has("uid"):
		push_error("CardStack.from_dict : clé card_id ou uid absente dans %s" % [d])
		return null
	var s := CardStack.new()
	s.uid = int(d["uid"])
	s.card_id = StringName(str(d["card_id"]))
	s.count = int(d.get("count", 1))
	s.charges_left = int(d.get("charges_left", 0))
	s.expires_at = float(d.get("expires_at", 0.0))
	s.left_s = maxf(0.0, float(d.get("left_s", 0.0)))
	s.in_page = bool(d.get("in_page", false))
	return s
