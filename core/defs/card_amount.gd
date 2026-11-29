# Rôle : couple (carte, quantité) utilisé par les recettes et la dotation de départ — ARCHI §5.1.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name CardAmount
extends Resource

@export var card_id: StringName
@export var count: int = 1
