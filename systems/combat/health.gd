# Rôle : points de vie et résolution des règles de dégâts — ARCHI §11.
# Exécution : hp décidé par le SERVEUR, répliqué à tous.
# T0 : squelette ; rempli par T6.
class_name Health
extends Node

signal hp_changed(hp: float, max_hp: float)
signal damaged(info: DamageInfo, applied: float)
signal died(info: DamageInfo)

@export var max_hp: float = 100.0

var hp: float                                  # répliqué
var default_multiplier: float = 1.0
var rules: Array[DamageRule] = []


## SERVEUR ; renvoie les dégâts appliqués.
func apply_damage(info: DamageInfo) -> float:
	return 0.0


## SERVEUR. keep_ratio : conserve le pourcentage de PV (§14.3).
func set_max_hp(value: float, keep_ratio: bool = true) -> void:
	pass


func heal(amount: float) -> void:
	pass


func is_dead() -> bool:
	return false


func revive() -> void:
	pass
