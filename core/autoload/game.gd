# Rôle : registre des joueurs, apparition d'entités répliquées, horloge jour/nuit, contexte (autoload Game) — ARCHI §4.4, §6.1.
# Exécution : les deux ; les fonctions marquées SERVEUR ne s'exécutent que sur le serveur.
# T0 : squelette (server_time déjà réel) ; rempli par T1.
extends Node

signal player_spawned(player: Player)
signal player_despawned(peer_id: int)
signal local_player_ready(player: Player)


func get_world() -> World:
	return null


## null si absent.
func get_player(peer_id: int) -> Player:
	return null


func get_players() -> Array[Player]:
	return []


## null sur serveur dédié.
func get_local_player() -> Player:
	return null


## Secondes Unix du serveur (expiration des cartes).
func server_time() -> float:
	return Time.get_unix_time_from_system()


## 0.0 à 1.0 ; horloge du serveur, recalée chez les clients à la connexion.
func time_of_day() -> float:
	return 0.0


func is_night() -> bool:
	return false


## {"night": bool, "site": StringName, "area": StringName} — voir §6.1.
func get_context(peer_id: int) -> Dictionary:
	return {"night": false, "site": &"", "area": &""}


# --- SERVEUR ---

func spawn_entity(scene_path: String, xform: Transform3D, params: Dictionary = {}) -> Node:
	return null


## Tous les pairs ; null si absente. Retrouve une entité par params["net_id"].
func get_entity(net_id: int) -> Node:
	return null


func despawn_entity(node: Node) -> void:
	pass


## → Events.toast chez ce client.
func notify(peer_id: int, text: String) -> void:
	pass


func open_trade(peer_id: int, station_id: StringName, station_net_id: StringName) -> void:
	pass
