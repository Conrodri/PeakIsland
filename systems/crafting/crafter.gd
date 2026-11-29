# Rôle : composant du joueur qui fabrique, fusionne, achète et vend via les recettes — ARCHI §5.5, §12.
# Exécution : demande CLIENT, validation et exécution SERVEUR.
# T0 : squelette ; rempli par T13.
class_name Crafter
extends Node

signal craft_result(recipe_id: StringName, ok: bool, reason: StringName)


func can_craft(recipe: RecipeDef) -> bool:
	return false


func request_craft(recipe_id: StringName, station_net_id: StringName) -> void:
	pass
