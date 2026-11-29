# Rôle : projectile simulé par le serveur, balayage par rayon à chaque pas physique (caillou) — ARCHI §11.
# Exécution : simulation SERVEUR ; position synchronisée aux clients.
# T0 : squelette ; rempli par T6.
class_name Projectile
extends Node3D


## params : {"velocity": Vector3, "gravity": float, "damage": float, "tags": Array, "peer": int, "card": StringName, "life_s": float}
func net_setup(params: Dictionary) -> void:
	pass
