# Rôle : point d'apparition de monstres posé dans les scènes de sites — ARCHI §14.
# Exécution : actif sur le SERVEUR seulement.
# T0 : squelette ; rempli par T12.
class_name MonsterSpawner
extends Marker3D

@export var monster_id: StringName
@export var count: int = 1
@export var radius: float = 6.0
@export var respawn_s: float = 90.0
@export var only_night: bool = false                # n'apparaît que la nuit ; ses monstres disparaissent à l'aube
