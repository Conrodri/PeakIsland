# Rôle : zone de touche nommée (couche HURTBOX) qui transmet les coups à un Health — ARCHI §11.
# Exécution : serveur (receive_hit) ; la zone existe sur tous les pairs.
# T0 : squelette ; rempli par T6.
class_name Hurtbox
extends Area3D

@export var zone: StringName = &"body"
@export var health_path: NodePath


## Fixe info.zone puis appelle Health.apply_damage.
func receive_hit(info: DamageInfo) -> float:
	return 0.0


## Racine de l'entité (Player ou Monster).
func get_entity() -> Node:
	return null
