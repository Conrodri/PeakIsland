# Rôle : règle de butin conditionnel d'un monstre — ARCHI §5.6.
# Exécution : les deux (donnée chargée par Db sur chaque pair ; appliquée par le serveur).
class_name LootRule
extends Resource

@export var card_id: StringName
@export var count_min: int = 1
@export var count_max: int = 1
@export var chance: float = 1.0
@export var required_tags: Array[StringName] = []   # tags du coup fatal (ex. &"axe")
@export var required_zone: StringName               # &"" = indifférent
