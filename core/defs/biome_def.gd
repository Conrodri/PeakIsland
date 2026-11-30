# Rôle : schéma d'un biome (emprise, relief, sites, routes, décors) — ARCHI §5.7, §15.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name BiomeDef
extends Resource

@export var id: StringName
@export var chunk_rect: Rect2i                   # emprise en coordonnées de chunk sur la grille globale
@export var base_height: float = 6.0
@export var height_scale: float = 14.0
@export var noise_frequency: float = 0.004
# Couleurs (sRGB) : toutes fondues avec le biome voisin sur ±WorldGen.BIOME_BLEND autour d'une frontière ; en mer,
# celles des biomes les plus proches (WorldGen.biome_weights).
@export var ground_color: Color                  # herbe
@export var road_color: Color = Color(0.45, 0.37, 0.27, 1.0)       # route peinte sur les sommets
@export var sand_color: Color = Color(0.78, 0.72, 0.52, 1.0)       # plages, lacs, bord de mer et fond de la mer proche
@export var lake_bed_color: Color = Color(0.3, 0.32, 0.22, 1.0)    # fond vaseux d'un lac, vu à travers l'eau
@export var water_color: Color = Color(0.13, 0.33, 0.5, 0.78)      # plan d'eau de la mer au large de ce biome ; mer peu profonde de la carte
@export var lake_water_color: Color = Color(0.25, 0.56, 0.6, 1.0)  # eau douce (lacs des sites) sur la mini-carte et la carte M
@export var sites: Array[SiteDef] = []
@export var roads: Array[RoadDef] = []
@export var scatter: Array[ScatterRule] = []
