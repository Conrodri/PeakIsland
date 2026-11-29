# Rôle : choix de réponse dans un dialogue — ARCHI §5.3.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name DialogueChoice
extends Resource

@export var text: String
@export var next: StringName                     # &"" = fin du dialogue
@export var conditions: Array[Condition] = []    # choix masqué si non remplies
@export var actions: Array[Action] = []          # exécutées par le serveur
