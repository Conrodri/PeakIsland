# Rôle : description d'un coup porté (objet d'exécution, non Resource) — ARCHI §11.
# Exécution : serveur (calcul des dégâts) ; transportable vers les clients par to_dict.
class_name DamageInfo
extends RefCounted

var amount: float
var tags: Array[StringName] = []   # &"projectile" | &"melee" + tags de la carte source (ex. &"axe")
var zone: StringName = &"body"     # renseignée par la Hurtbox touchée
var source_peer: int = 0           # 0 = monstre ou environnement
var source_card: StringName
var position: Vector3


## Dictionnaire sérialisable par RPC (types natifs Godot).
func to_dict() -> Dictionary:
	return {
		"amount": amount,
		"tags": tags.duplicate(),
		"zone": zone,
		"source_peer": source_peer,
		"source_card": source_card,
		"position": position,
	}


## Tags reçus en Array quelconque (RPC, paramètres d'apparition, donnée) → Array[StringName], dans l'ordre, doublons
## compris. Une valeur qui n'est pas un Array donne une liste vide.
static func tags_from(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw is Array:
		for t: Variant in raw as Array:
			out.append(StringName(str(t)))
	return out


## Reconstruit un DamageInfo. null + push_error si amount manque.
static func from_dict(d: Dictionary) -> DamageInfo:
	if not d.has("amount"):
		push_error("DamageInfo.from_dict : clé amount absente dans %s" % [d])
		return null
	var info := DamageInfo.new()
	info.amount = float(d["amount"])
	info.tags = tags_from(d.get("tags", []))
	info.zone = StringName(str(d.get("zone", "body")))
	info.source_peer = int(d.get("source_peer", 0))
	info.source_card = StringName(str(d.get("source_card", "")))
	var pos: Variant = d.get("position", Vector3.ZERO)
	if pos is Vector3:
		info.position = pos
	else:
		push_warning("DamageInfo.from_dict : position non Vector3 (%s), remplacée par l'origine" % [pos])
		info.position = Vector3.ZERO
	return info
