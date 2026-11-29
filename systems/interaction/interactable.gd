# Rôle : base de tout objet utilisable avec E (couche INTERACTABLE), enregistré dans WorldState — ARCHI §12.
# Exécution : les deux ; can_interact évaluée côté client (affichage) ET serveur (validation).
# T0 : squelette ; rempli par T8.
class_name Interactable
extends Area3D

@export var prompt: String = "Interagir"
@export var net_id: StringName                    # vide → WorldState.id_for(self)
@export var max_distance: float = 3.0


func get_prompt(player: Player) -> String:
	return prompt


func can_interact(player: Player) -> bool:
	return false


## Client propriétaire, immédiat (ouvrir une interface).
func interact_local(player: Player) -> void:
	pass


## Serveur, après validation.
func interact_server(player: Player) -> void:
	pass
