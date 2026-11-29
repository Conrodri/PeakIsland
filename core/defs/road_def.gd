# Rôle : route (polyligne x, z) d'un biome — ARCHI §5.7, §15.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name RoadDef
extends Resource

@export var points: PackedVector2Array           # polyligne x, z
@export var width: float = 5.0
