# Rôle : persistance JSON du monde et des joueurs dans user:// (autoload Save) — ARCHI §4.7, §16.
# Exécution : SERVEUR uniquement.
# T0 : squelette ; rempli par T15.
extends Node

const VERSION := 1


## SERVEUR, au démarrage de session.
func load_world() -> void:
	pass


## faux = nouveau joueur → cartes de départ.
func load_player(peer_id: int) -> bool:
	return false


func save_player(peer_id: int) -> void:
	pass


## Auto toutes les 60 s, à la déconnexion, à la fermeture.
func save_all() -> void:
	pass
