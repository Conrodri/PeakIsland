# Rôle : schéma du monde (graine, biomes, dotation de départ, cycle jour/nuit) — ARCHI §5.7.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name WorldDef
extends Resource

@export var seed: int
@export var chunk_size: float = 64.0
@export var sea_level: float = 0.0
@export var biomes: Array[BiomeDef] = []
@export var starting_cards: Array[CardAmount] = []   # données à tout nouveau joueur
@export var spawn_site: StringName                   # site d'apparition initial
@export var day_length_s: float = 1200.0             # un cycle jour + nuit = 20 min
@export var night_fraction: float = 0.3              # part du cycle qui est la nuit (6 min)
