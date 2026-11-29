# Rôle : recette (artisanat, fusion, achat, vente) — ARCHI §5.5.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name RecipeDef
extends Resource

@export var id: StringName
@export var display_name: String
@export var station: StringName                  # ex. &"baker_bench", ou &"shop_blemont_market"
@export var inputs: Array[CardAmount] = []       # consommées
@export var tool_tags: Array[StringName] = []    # le livre doit contenir une carte portant chaque tag (non consommée)
@export var conditions: Array[Condition] = []    # ex. ContextCondition(nuit)
@export var outputs: Array[CardAmount] = []
@export var hidden: bool = false                 # masquée tant que le joueur ne possède pas toutes les entrées
