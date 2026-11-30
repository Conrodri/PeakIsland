# Rôle : schéma d'un site (ville ou lieu) posé dans un biome — ARCHI §5.7, §15.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name SiteDef
extends Resource

@export var id: StringName
@export var display_name: String
@export_file("*.tscn") var scene_path: String
@export var position: Vector2                    # x, z monde (centre)
@export var flatten_radius: float = 60.0         # terrain aplani au niveau du centre
@export var load_radius: float = 220.0
@export var is_town: bool = false                # une ville a une taverne et un cimetière
@export var road_access: bool = false            # le lieu doit être desservi : une route (BiomeDef.roads, n'importe quel
                                                 # biome) passe dans sa zone aplanie ; vérifié par Db.validate
@export var tavern_offset: Vector3               # point de réapparition « taverne », relatif au centre
@export var cemetery_offset: Vector3             # point de réapparition « cimetière », relatif au centre
@export var lakes: Array[LakeDef] = []           # dépressions creusées dans la zone aplanie (G2-UX)
