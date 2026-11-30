# Rôle : classe de base des effets de carte (sous-classes dans systems/cards/effects/) — ARCHI §5.1.
# Exécution : serveur (apply) ; la donnée est chargée sur chaque pair.
class_name CardEffect
extends Resource


## SERVEUR. faux = échec, la charge n'est pas consommée.
func apply(ctx: EffectContext) -> bool:
	return true


## Incohérences propres à cet effet (sans contexte ni carte), une phrase par faute ; vide = valide.
## Appelé par Db.validate, qui préfixe le nom de la carte (ARCHI §5.1). À surcharger.
func validate() -> Array[String]:
	return []


## Ids des cartes que cet effet peut donner (Db.validate : références vivantes et règle « source »). À surcharger.
func granted_cards() -> Array[StringName]:
	return []


## Aide des sous-classes : faute si la scène manque ou n'existe pas.
static func scene_faults(label: String, path: String) -> Array[String]:
	if path == "":
		return ["%s : scene_path vide" % label] as Array[String]
	if not ResourceLoader.exists(path):
		return ["%s : scene_path inexistant '%s'" % [label, path]] as Array[String]
	return [] as Array[String]
