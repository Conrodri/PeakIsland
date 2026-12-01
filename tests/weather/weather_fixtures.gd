# Rôle : météo d'essai construite en code (mêmes ordres de grandeur que data/world/island.tres) et recherche d'instants
# d'un état donné, pour les tests de la météo (Weather, World, HUD, Db) — ARCHI §15.1.
# Exécution : tests. Pas de méthode test_* ici.
extends RefCounted

const PERIOD := 240.0
const SEED := 4242


static func state_def(chance: float, cloud: float, rain: float, storm: float, sun: float, fog: float, wind: float,
		lightning: float) -> WeatherStateDef:
	var s := WeatherStateDef.new()
	s.chance = chance
	s.cloud_cover = cloud
	s.rain = rain
	s.storm = storm
	s.sun_energy = sun
	s.shadow_opacity = sun
	s.ambient_energy = lerpf(0.7, 1.0, sun)
	s.ambient_grey = 1.0 - sun
	s.fog_distance = fog
	s.wind_strength = wind
	s.lightning_per_min = lightning
	return s


static func make_def() -> WeatherDef:
	var d := WeatherDef.new()
	d.change_period_s = PERIOD
	d.blend = 0.08
	d.flash_slot_s = 2.5
	d.flash_duration_s = 0.8
	d.sunny = state_def(0.52, 0.12, 0.0, 0.0, 1.0, 1.0, 1.0, 0.0)
	d.cloudy = state_def(0.2, 0.65, 0.0, 0.0, 0.55, 0.85, 1.4, 0.0)
	d.rain = state_def(0.16, 0.85, 0.7, 0.0, 0.35, 0.62, 1.9, 0.0)
	d.storm = state_def(0.12, 1.0, 1.0, 1.0, 0.22, 0.48, 2.8, 5.0)
	return d


## Premier tirage (instant k × période : intensité au centre exact de la bande, donc palier pur) dont l'état est
## state, après t_from. -1 si introuvable sur 5000 périodes.
static func knot_time(def: WeatherDef, world_seed: int, state: StringName, t_from: float) -> float:
	var k := floori(t_from / def.change_period_s) + 1
	for i in range(5000):
		var t := float(k + i) * def.change_period_s
		if Weather.state_at(def, world_seed, t) == state:
			return t
	return -1.0
