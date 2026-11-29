# Rôle : monstre (couche MONSTER) piloté par une IA serveur et un MonsterDef — ARCHI §14.
# Exécution : IA et dégâts SERVEUR ; apparition par Game.spawn_entity, position synchronisée.
# T0 : squelette ; rempli par T12.
class_name Monster
extends CharacterBody3D

var def: MonsterDef

@onready var health: Health = $Health


## {"monster_id": StringName, "spawner_id": StringName}
func net_setup(params: Dictionary) -> void:
	pass
