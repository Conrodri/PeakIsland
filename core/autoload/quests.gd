# Rôle : moteur de quêtes visibles et cachées, piloté par le bus d'événements (autoload Quests) — ARCHI §4.6, §6.
# Exécution : SERVEUR (moteur) ; get_local_log côté CLIENT (journal des quêtes visibles du joueur local).
# T0 : squelette ; rempli par T7.
extends Node

signal quest_started(peer_id: int, quest_id: StringName)
signal quest_progressed(peer_id: int, quest_id: StringName, objective: int, value: int)
signal quest_completed(peer_id: int, quest_id: StringName)


# --- SERVEUR ---

func start_quest(peer_id: int, quest_id: StringName) -> bool:
	return false


## &"none" | &"active" | &"done"
func get_state(peer_id: int, quest_id: StringName) -> StringName:
	return &"none"


func get_progress(peer_id: int, quest_id: StringName) -> Array[int]:
	return []


func to_dict(peer_id: int) -> Dictionary:
	return {}


func from_dict(peer_id: int, d: Dictionary) -> void:
	pass


func forget(peer_id: int) -> void:
	pass


# --- CLIENT : journal des quêtes VISIBLES du joueur local (les cachées ne quittent jamais le serveur) ---

## [{id, title, description, state, objectives:[{text, value, count}]}]
func get_local_log() -> Array[Dictionary]:
	return []
