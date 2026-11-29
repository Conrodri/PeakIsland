# Rôle : racine du monde (terrain par chunks, sites, joueurs, entités) et requêtes spatiales — ARCHI §15.
# Exécution : les deux (terrain et sites générés à l'identique sur chaque pair).
# T0 : squelette (arbre de world.tscn figé) ; rempli par T3.
class_name World
extends Node3D


func height_at(x: float, z: float) -> float:
	return 0.0


func snap_to_ground(pos: Vector3) -> Vector3:
	return pos


func get_site_position(site_id: StringName) -> Vector3:
	return Vector3.ZERO


## kind = &"tavern" | &"cemetery" ; calculé depuis SiteDef, site chargé ou non.
func get_respawn_position(site_id: StringName, kind: StringName) -> Vector3:
	return Vector3.ZERO


## &"" si aucun.
func site_at(pos: Vector3) -> StringName:
	return &""


## AreaTag contenant pos (le plus petit), &"" si aucun.
func area_at(pos: Vector3) -> StringName:
	return &""


func is_loaded_at(pos: Vector3) -> bool:
	return false
