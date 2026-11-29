# Rôle : recherche de la cible d'interaction du joueur local, touche E, choix de dialogue — ARCHI §12, §13.
# Exécution : recherche et demandes côté CLIENT, validation SERVEUR.
# T0 : squelette ; rempli par T8.
class_name Interactor
extends Node3D


## Cible courante du joueur local.
func get_target() -> Interactable:
	return null


func request_interact() -> void:
	pass


func request_dialogue_choice(npc_net_id: StringName, node_id: StringName, choice: int) -> void:
	pass
