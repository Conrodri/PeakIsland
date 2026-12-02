# Rôle : règle de dispersion déterministe des décors par chunk — ARCHI §5.7, §15.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
# Les valeurs par défaut donnent la dispersion d'origine (mêmes positions, échelle 1, partout au-dessus de la mer).
class_name ScatterRule
extends Resource

@export_file("*.tscn") var scene_path: String
@export var per_chunk: int = 12                  # essais par chunk (les rejets en laissent moins)
@export var min_road_distance: float = 6.0
@export var min_site_distance: float = 10.0
@export var salt: int = 0                        # décorrèle les tirages
# Variété (ajout « nature ») :
@export var scale_min: float = 1.0               # échelle uniforme tirée dans [scale_min, scale_max]
@export var scale_max: float = 1.0
@export_range(0.0, 0.5) var height_jitter: float = 0.0   # étirement vertical en plus : ± cette fraction
@export var min_height: float = 0.5              # bande d'altitude, en m au-dessus de la mer (≥ 0 : jamais dans l'eau)
@export var max_height: float = 0.0              # 0 = sans plafond ; sinon > min_height (ex. 0.5 à 2 : bord de mer)
@export var cluster_frequency: float = 0.0       # 0 = pas de regroupement ; sinon fréquence du bruit (≈ 1 / taille des bosquets en m)
@export_range(0.0, 1.0) var cluster_threshold: float = 0.5   # part du bruit (0..1) sous laquelle on ne sème pas (clairières)
@export var cluster_salt: int = 0                # carte de bosquets : même valeur = mêmes bosquets (arbres et buissons ensemble)
@export var min_spacing: float = 0.0             # écart minimal entre deux décors de la règle dans un même chunk (0 = libre)
@export var visibility_range_end: float = 0.0    # m au-delà desquels le décor n'est plus dessiné (0 = toujours)
@export var cast_shadow: bool = true                # false : le décor ne projette pas d'ombre (petits décors : économie de GPU)
# Collision (ARCHI §15.2) : true = le décor bloque joueurs, caméra et projectiles. Ses formes sont celles du StaticBody3D
# de sa scène (visuals/props : tronc, rocher…), mises à l'échelle du tirage et posées sur le StaticBody du chunk, sur
# TOUS les pairs (serveur sans affichage compris). false = traversable (herbes, fleurs, petites pierres) : le corps de la
# scène est alors retiré. Décidé par règle : une même scène (rock.tscn) bloque en gros rochers, pas en cailloux.
@export var solid: bool = false
