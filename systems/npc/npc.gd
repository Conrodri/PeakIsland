# Rôle : PNJ posé dans une scène de site ; interaction = ouverture de son dialogue — ARCHI §13.
# Exécution : les deux (non répliqué : chargé à l'identique sur chaque pair).
# T0 : squelette ; rempli par T8.
class_name NPC
extends Interactable

@export var npc_id: StringName               # la définition vient de Db.npc(npc_id)


func get_def() -> NPCDef:
	return null
