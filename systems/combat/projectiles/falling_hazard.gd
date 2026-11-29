# Rôle : danger qui apparaît immobile, tombe après delay_s et blesse à l'impact (rocher) — ARCHI §11.
# Exécution : simulation SERVEUR ; position synchronisée aux clients.
# T0 : squelette ; rempli par T6.
class_name FallingHazard
extends Node3D


## params : {"delay_s": float, "damage": float, "tags": Array, "peer": int, "card": StringName}
func net_setup(params: Dictionary) -> void:
	pass
