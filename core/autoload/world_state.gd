# Rôle : registre et état persistant des objets du monde (autoload WorldState) — ARCHI §4.5.
# Exécution : les deux ; set_state est SERVEUR (diffusé à tous + instantané à la connexion).
# T0 : squelette ; rempli par T8.
extends Node

signal state_changed(id: StringName, value: Variant)


## Chemin relatif à World, stable sur tous les pairs.
func id_for(node: Node) -> StringName:
	return &""


func register(id: StringName, node: Node) -> void:
	pass


func unregister(id: StringName) -> void:
	pass


## null si non chargé.
func find(id: StringName) -> Node:
	return null


func get_state(id: StringName, default: Variant = null) -> Variant:
	return default


## SERVEUR ; diffusé à tous + instantané à la connexion.
func set_state(id: StringName, value: Variant) -> void:
	pass


func to_dict() -> Dictionary:
	return {}


func from_dict(d: Dictionary) -> void:
	pass
