# Rôle : règle de dispersion déterministe des décors par chunk — ARCHI §5.7, §15.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name ScatterRule
extends Resource

@export_file("*.tscn") var scene_path: String
@export var per_chunk: int = 12
@export var min_road_distance: float = 6.0
@export var min_site_distance: float = 10.0
@export var salt: int = 0                        # décorrèle les tirages
