# Rôle : échantillon de météo à un instant (état affiché + intensités continues), calculé par Weather.sample_at — ARCHI §15.1.
# Exécution : les deux (valeur pure, aucun état réseau). Lu par World (lumière, brouillard, vent) et WeatherFx (ciel,
# pluie, éclairs) côté client avec affichage, par le HUD (icône) et Game.get_context (« weather »).
class_name WeatherSample
extends RefCounted

var state: StringName = &"sunny"   # &"sunny" | &"cloudy" | &"rain" | &"storm" (état affiché)
var cloud_cover: float = 0.0       # 0..1 couverture et assombrissement des nuages
var rain: float = 0.0              # 0..1 intensité de pluie
var storm: float = 0.0             # 0..1 activité orageuse
var flash: float = 0.0             # 0..1 intensité de l'éclair en cours (0 = aucun)
var flash_dir: Vector3 = Vector3.UP  # direction monde (unitaire, au-dessus de l'horizon) de l'éclair dans le ciel
var wind: Vector2 = Vector2(1, 0.35) # direction × force du vent (même repère que le global shader wind_direction)
var day_amount: float = 1.0        # 0 nuit .. 1 jour (pour que les FX s'éteignent/assombrissent la nuit)


## Remet toutes les valeurs à celles d'un échantillon neuf (ensoleillé, sans éclair, vent par défaut) ; day_amount donné.
func reset(day: float = 1.0) -> void:
	state = &"sunny"
	cloud_cover = 0.0
	rain = 0.0
	storm = 0.0
	flash = 0.0
	flash_dir = Vector3.UP
	wind = Vector2(1, 0.35)
	day_amount = day
