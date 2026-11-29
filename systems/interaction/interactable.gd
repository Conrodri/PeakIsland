# Rôle : base de tout objet utilisable avec E (couche INTERACTABLE), enregistré dans WorldState — ARCHI §12.
# Exécution : les deux ; can_interact évaluée côté client (affichage) ET serveur (validation).
class_name Interactable
extends Area3D

const GROUP := &"interactables"

@export var prompt: String = "Interagir"
@export var net_id: StringName                    # vide → WorldState.id_for(self)
@export var max_distance: float = 3.0


func _enter_tree() -> void:
	collision_layer = Layers.INTERACTABLE
	collision_mask = 0
	add_to_group(GROUP)
	if net_id == &"":
		net_id = WorldState.id_for(self)
	if net_id != &"":
		WorldState.register(net_id, self)


func _exit_tree() -> void:
	if net_id != &"" and WorldState.find(net_id) == self:
		WorldState.unregister(net_id)


## Texte affiché après « E — » ; à surcharger pour un texte dépendant de l'état.
func get_prompt(player: Player) -> String:
	return prompt


## Vrai par défaut ; les sous-classes ajoutent leurs règles (état, conditions). Évaluée sur le client et sur le serveur.
func can_interact(player: Player) -> bool:
	return true


## Client propriétaire, immédiat (ouvrir une interface).
func interact_local(player: Player) -> void:
	pass


## Serveur, après validation.
func interact_server(player: Player) -> void:
	pass
