# Rôle : pile de cartes d'un livre (objet d'exécution, non Resource) — ARCHI §5.1, §9.
# Exécution : les deux (état serveur, copie chez le propriétaire).
class_name CardStack
extends RefCounted

var uid: int                 # unique dans le livre du joueur
var card_id: StringName
var count: int = 1
var charges_left: int = 0
var expires_at: float = 0.0  # temps serveur ; 0 = jamais
var in_page: bool = false    # vrai = exemplaire rangé dans la page numérotée de sa carte (count = 1)


## Définition de la carte (via Db). null + erreur journalisée par Db si l'id est inconnu.
func def() -> CardDef:
	return Db.card(card_id)


## Dictionnaire sérialisable (RPC et JSON). card_id est écrit en String.
func to_dict() -> Dictionary:
	return {
		"uid": uid,
		"card_id": String(card_id),
		"count": count,
		"charges_left": charges_left,
		"expires_at": expires_at,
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
	s.in_page = bool(d.get("in_page", false))
	return s
