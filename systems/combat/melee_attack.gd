# Rôle : attaque de mêlée avec l'arme équipée (demande client, balayage serveur) — ARCHI §11.
# Exécution : demande CLIENT, résolution SERVEUR.
# T0 : squelette ; rempli par T6.
class_name MeleeAttack
extends Node3D


## CLIENT ; le serveur balaie devant le joueur avec l'arme équipée.
func request_attack(aim_dir: Vector3) -> void:
	pass
