# Rôle : schéma du monde (graine, biomes, dotation de départ, cycle jour/nuit, météo, réapparition) — ARCHI §5.7.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name WorldDef
extends Resource

@export var seed: int
@export var chunk_size: float = 64.0
@export var sea_level: float = 0.0
@export var biomes: Array[BiomeDef] = []
@export var starting_cards: Array[CardAmount] = []   # données à tout nouveau joueur
@export var currency_card: StringName = &""         # carte-monnaie du livre (interface de commerce) ; ARCHI §5.5.1 ; exigée par Db.validate
@export var spawn_site: StringName                   # site d'apparition initial
@export var day_length_s: float = 1200.0             # un cycle jour + nuit = 20 min
@export var night_fraction: float = 0.3              # part du cycle qui est la nuit (6 min)
@export var weather: WeatherDef                      # météo (ARCHI §15.1) ; null = toujours ensoleillé
@export var respawn_timeout_s: float = 15.0          # écran de mort : délai avant le cimetière automatique (§8.2)
@export var tavern_hp_ratio: float = 1.0             # part des PV max rendue au retour à la taverne
@export var cemetery_hp_ratio: float = 0.5           # part des PV max rendue au retour au cimetière


## Tous les sites de tous les biomes, dans l'ordre des biomes, sans les entrées nulles (biome ou site null : Db.validate
## les signale). Nouveau tableau à chaque appel.
func all_sites() -> Array[SiteDef]:
	var out: Array[SiteDef] = []
	for biome: BiomeDef in biomes:
		if biome == null:
			continue
		for site: SiteDef in biome.sites:
			if site != null:
				out.append(site)
	return out


## Site d'identifiant site_id dans tous les biomes ; null si inconnu (l'appelant signale l'erreur).
func find_site(site_id: StringName) -> SiteDef:
	for site in all_sites():
		if site.id == site_id:
			return site
	return null
