# Rôle : schéma d'une quête, visible ou cachée — ARCHI §5.4, §6.
# Exécution : les deux (donnée chargée par Db sur chaque pair ; les quêtes cachées ne sont évaluées que par le serveur).
class_name QuestDef
extends Resource

@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var hidden: bool = false        # cachée : jamais envoyée au client, jamais affichée
@export var auto_start: bool = false    # active pour tout joueur dès la connexion
@export var repeatable: bool = false    # se réarme après récompense
@export var prerequisites: Array[Condition] = []
@export var objectives: Array[QuestObjective] = []   # toutes requises
@export var rewards: Array[Action] = []
