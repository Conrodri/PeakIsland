# Rôle : schéma d'un biome (emprise, relief, sites, routes, décors) — ARCHI §5.7, §15.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name BiomeDef
extends Resource

@export var id: StringName
@export var chunk_rect: Rect2i                   # emprise en coordonnées de chunk sur la grille globale
@export var base_height: float = 6.0
@export var height_scale: float = 14.0
@export var noise_frequency: float = 0.004
@export var ground_color: Color
@export var sites: Array[SiteDef] = []
@export var roads: Array[RoadDef] = []
@export var scatter: Array[ScatterRule] = []
