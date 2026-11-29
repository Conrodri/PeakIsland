# Rôle : effet de carte — lance un projectile (Game.spawn_entity) depuis l'œil du joueur vers la visée (ex. Caillou) — ARCHI §5.1.
# Exécution : serveur (apply). Corps rempli par T5.
class_name SpawnProjectileEffect
extends CardEffect

@export_file("*.tscn") var scene_path: String
@export var speed: float = 28.0
@export var damage: float = 6.0
@export var gravity: float = 9.8
@export var extra_tags: Array[StringName] = []


func apply(ctx: EffectContext) -> bool:
	return false
