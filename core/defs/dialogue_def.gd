# Rôle : arbre de dialogue d'un PNJ — ARCHI §5.3.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name DialogueDef
extends Resource

@export var id: StringName
@export var start: StringName
@export var nodes: Array[DialogueNode] = []


## Nœud d'identifiant node_id, ou null + push_error s'il n'existe pas.
func get_node_by_id(node_id: StringName) -> DialogueNode:
	for n: DialogueNode in nodes:
		if n != null and n.id == node_id:
			return n
	push_error("DialogueDef '%s' : nœud '%s' introuvable" % [id, node_id])
	return null
