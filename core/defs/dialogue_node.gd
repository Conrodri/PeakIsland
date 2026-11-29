# Rôle : réplique d'un PNJ et ses choix — ARCHI §5.3.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name DialogueNode
extends Resource

@export var id: StringName
@export_multiline var text: String
@export var choices: Array[DialogueChoice] = []   # vide = bouton « Fermer »
