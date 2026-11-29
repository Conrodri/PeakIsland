# Rôle : attaque de mêlée avec l'arme équipée (demande client, balayage serveur) — ARCHI §11.
# Exécution : demande CLIENT, résolution SERVEUR.
# T0 : squelette ; rempli par T6.
class_name MeleeAttack
extends Node3D


## CLIENT ; le serveur balaie devant le joueur avec l'arme équipée. target_net_id ≠ 0 : cible sélectionnée (§11.1).
func request_attack(aim_dir: Vector3, target_net_id: int = 0) -> void:
	pass
