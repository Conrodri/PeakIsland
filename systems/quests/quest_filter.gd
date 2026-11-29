# Rôle : règles de filtrage des objectifs de quête — fusion du contexte dans le payload, égalité, « contient » — ARCHI §5.4, §6.
# Exécution : serveur (utilisé par l'autoload Quests). Fonctions statiques pures, sans état.
extends RefCounted


## Fusionne le contexte (Game.get_context) et le payload ; les clés du payload priment.
## Les clés sont normalisées en String pour que &"area" et "area" désignent la même entrée.
static func merge_context(payload: Dictionary, context: Dictionary) -> Dictionary:
	var merged: Dictionary = {}
	for key: Variant in context:
		merged[str(key)] = context[key]
	for key: Variant in payload:
		merged[str(key)] = payload[key]
	return merged


## Vrai si chaque filtre est satisfait par le payload (déjà fusionné, clés String) :
## égalité, ou appartenance si la valeur du payload est un tableau. Clé absente = filtre non satisfait.
static func matches(filters: Dictionary, merged: Dictionary) -> bool:
	for key: Variant in filters:
		var k := str(key)
		if not merged.has(k):
			return false
		if not value_matches(merged[k], filters[key]):
			return false
	return true


## Une valeur de payload contre une valeur attendue (« contient » pour un tableau).
static func value_matches(actual: Variant, expected: Variant) -> bool:
	if actual is Array or actual is PackedStringArray or actual is PackedInt32Array or actual is PackedInt64Array:
		for item: Variant in actual:
			if values_equal(item, expected):
				return true
		return false
	return values_equal(actual, expected)


## Égalité tolérante : String et StringName égaux si même texte ; int et float comparés numériquement ;
## types différents = inégaux (évite l'erreur d'opérandes invalides de GDScript).
static func values_equal(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	var stringy := [TYPE_STRING, TYPE_STRING_NAME]
	var numeric := [TYPE_INT, TYPE_FLOAT]
	if ta in stringy and tb in stringy:
		return str(a) == str(b)
	if ta in numeric and tb in numeric:
		if ta == TYPE_INT and tb == TYPE_INT:
			return a == b
		return is_equal_approx(float(a), float(b))
	if ta != tb:
		return false
	return a == b
