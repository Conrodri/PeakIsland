# Rôle : réglages d'un état de météo (ensoleillé, nuageux, pluie, orage) : fréquence, intensités visibles, effet sur la
# lumière, le brouillard et le vent, fréquence des éclairs — ARCHI §5.7, §15.1.
# Exécution : les deux (donnée chargée par Db sur chaque pair). Les valeurs sont fondues d'un état à l'autre (Weather).
class_name WeatherStateDef
extends Resource

@export var chance: float = 1.0              # fréquence relative de l'état (poids, ≥ 0 ; les quatre ne sont pas forcément à 1 au total)
@export var cloud_cover: float = 0.0         # 0..1 couverture des nuages (WeatherSample.cloud_cover)
@export var rain: float = 0.0                # 0..1 intensité de la pluie
@export var storm: float = 0.0               # 0..1 activité orageuse
@export var sun_energy: float = 1.0          # facteur (0..2) sur l'énergie du soleil (et de la lune)
@export var shadow_opacity: float = 1.0      # 0..1 opacité des ombres du soleil (ciel couvert : ombres adoucies)
@export var ambient_energy: float = 1.0      # facteur (0..2) sur l'énergie de la lumière ambiante
@export var ambient_grey: float = 0.0        # 0..1 part de gris dans la couleur ambiante et celle du brouillard
@export var fog_distance: float = 1.0        # facteur (0..2] sur les distances du brouillard (0,5 = deux fois plus proche)
@export var wind_strength: float = 1.0       # force du vent (global shader wind_strength ; 1 = vent du projet)
@export var lightning_per_min: float = 0.0   # éclairs par minute (orage seulement ; 0 ailleurs)
