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
@export var road_color: Color = Color(0.45, 0.37, 0.27, 1.0)       # route peinte sur les sommets (sRGB)
@export var sand_color: Color = Color(0.78, 0.72, 0.52, 1.0)       # plages, lacs et bord de mer (sRGB)
@export var lake_bed_color: Color = Color(0.3, 0.32, 0.22, 1.0)    # fond vaseux d'un lac, vu à travers l'eau (sRGB)
@export var water_color: Color = Color(0.13, 0.33, 0.5, 0.78)      # plan d'eau de la mer ; pris sur le premier biome du monde
@export var sites: Array[SiteDef] = []
@export var roads: Array[RoadDef] = []
@export var scatter: Array[ScatterRule] = []
