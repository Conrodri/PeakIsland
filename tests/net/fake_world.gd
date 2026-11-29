# Rôle : doublure de World pour les tests de T1 — site et zone imposés par le test (site_at / area_at).
# Exécution : tests (pair hors-ligne, serveur). Hérite de world.tscn : arbre identique au vrai monde.
extends World

var forced_site: StringName = &""
var forced_area: StringName = &""


func site_at(_pos: Vector3) -> StringName:
	return forced_site


func area_at(_pos: Vector3) -> StringName:
	return forced_area
