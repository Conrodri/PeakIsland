# Rôle : ciblage du joueur local (état local du client, validé par le serveur à chaque demande) — ARCHI §11.1.
# Exécution : CLIENT, actif chez le propriétaire.
# T0b : squelette ; rempli par la tâche Ciblage.
class_name TargetSelector
extends Node

const RANGE_M := 30.0
const FOV_DEG := 120.0                         # cône centré sur la direction de la caméra

signal target_changed(target: Monster)         # null = plus de cible ; relayé par Events.target_changed


## null si aucune.
func get_target() -> Monster:
	return null


## 0 si aucune.
func get_target_net_id() -> int:
	return 0


## Tab (+1) / Maj+Tab (-1).
func select_next(step: int = 1) -> void:
	pass


func select(monster: Monster) -> void:
	pass


## target_pick : monstre sous le réticule ou sous le curseur.
func pick_under_aim() -> void:
	pass


func clear() -> void:
	pass
