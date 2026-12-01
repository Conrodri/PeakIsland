# Rôle : schéma de la météo du monde (cadence des changements, douceur des transitions, éclairs, vent, et les quatre
# états) — ARCHI §5.7, §15.1. Référencé par WorldDef.weather ; null = toujours ensoleillé.
# Exécution : les deux (donnée chargée par Db sur chaque pair). Vérifié par Db.validate.
class_name WeatherDef
extends Resource

@export var change_period_s: float = 240.0          # s entre deux « tirages » d'état (un état dure souvent 1 à 3 périodes)
@export var blend: float = 0.08                     # douceur des transitions (0 = nette … 0,12 = la plus lente) ; < 0,125
@export var flash_slot_s: float = 2.5               # créneau (s) où peut tomber au plus un éclair
@export var flash_duration_s: float = 0.8           # durée (s) d'un éclair (≤ flash_slot_s)
@export var wind_direction: Vector2 = Vector2(1, 0.35)  # direction de base du vent (x, z monde), non nulle
@export var wind_veer_deg: float = 25.0             # le vent tourne lentement de ± cet angle autour de sa direction de base
@export var sunny: WeatherStateDef
@export var cloudy: WeatherStateDef
@export var rain: WeatherStateDef
@export var storm: WeatherStateDef


## Les quatre états dans l'ordre d'intensité (ensoleillé → orage), éventuellement null (Db.validate le signale).
func states() -> Array[WeatherStateDef]:
	return [sunny, cloudy, rain, storm]
