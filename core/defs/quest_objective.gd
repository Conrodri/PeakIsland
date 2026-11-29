# Rôle : objectif de quête (événement du bus, filtres, conditions, compteur) — ARCHI §5.4.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name QuestObjective
extends Resource

@export var text: String
@export var event: StringName           # nom d'un événement du catalogue §6
@export var filters: Dictionary = {}    # clé de payload → valeur attendue
@export var conditions: Array[Condition] = []
@export var count: int = 1
