# Rôle : session réseau — solo / héberger / rejoindre / quitter (autoload Net) — ARCHI §4.3, §7.
# Exécution : les deux.
# T0 : is_server, local_id et sender_id sont déjà réels (lus sur multiplayer) pour que tous les tests serveur
# fonctionnent en pair hors-ligne (id 1) ; le reste est rempli par T1.
extends Node

const DEFAULT_PORT := 24565
const MAX_PLAYERS := 16

signal session_started(is_server: bool)
signal session_ended(reason: String)
signal peer_joined(peer_id: int, info: Dictionary)   # info = {"name": String, "token": String}
signal peer_left(peer_id: int)


func start_solo() -> Error:
	return ERR_UNAVAILABLE


func host(port: int = DEFAULT_PORT) -> Error:
	return ERR_UNAVAILABLE


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	return ERR_UNAVAILABLE


func leave() -> void:
	pass


func is_active() -> bool:
	return false


## Vrai en solo, en hôte et en dédié (pair hors-ligne : vrai).
func is_server() -> bool:
	return multiplayer.is_server()


func is_dedicated() -> bool:
	return false


func local_id() -> int:
	return multiplayer.get_unique_id()


## get_remote_sender_id(), ou local_id() si 0 (appel local).
func sender_id() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else local_id()


func get_peer_info(peer_id: int) -> Dictionary:
	return {}
