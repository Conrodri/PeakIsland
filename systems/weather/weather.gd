# Rôle : calcul pur de la météo — fonction du temps serveur partagé (Game.server_time) et de la graine du monde, sans
# aucun état ni réseau : tous les pairs voient la même météo et les mêmes éclairs au même moment — ARCHI §15.1.
# Exécution : les deux (fonctions statiques). World s'en sert pour la lumière, le brouillard, le vent et WeatherFx ;
# le HUD et Game.get_context pour l'état affiché.
#
# Modèle : toutes les change_period_s, un « tirage » haché (graine, numéro de période) choisit un état selon les
# chance des quatre WeatherStateDef ; l'intensité vaut le centre de la bande de cet état (bandes de 0,25 : ensoleillé
# [0 ; 0,25[, nuageux, pluie, orage [0,75 ; 1]). Entre deux tirages, l'intensité glisse en douceur (smoothstep) : un
# passage d'ensoleillé à orage traverse donc nuageux puis pluie, jamais de saut. L'état affiché est la bande de
# l'intensité ; les valeurs continues (nuages, pluie, lumière…) sont celles des états, fondues sur ± blend autour de
# chaque seuil. Éclairs : créneaux de flash_slot_s hachés ; un créneau contient un éclair avec la probabilité
# lightning_per_min × flash_slot_s / 60, seulement quand l'état affiché est l'orage.
class_name Weather
extends RefCounted

const SUNNY := &"sunny"
const CLOUDY := &"cloudy"
const RAIN := &"rain"
const STORM := &"storm"
## Dans l'ordre d'intensité (indice = bande).
const STATES: Array[StringName] = [SUNNY, CLOUDY, RAIN, STORM]
const BAND := 0.25                       # largeur d'une bande d'intensité (4 états)
const MAX_BLEND := 0.125                 # blend < demi-bande : chaque état garde un palier pur
const FLASH_MIN_ELEVATION_DEG := 12.0    # éclairs dans les nuages : au-dessus de l'horizon…
const FLASH_MAX_ELEVATION_DEG := 55.0    # … sans être au zénith

const _MASK := 0xFFFFFFFF
const _SALT_LEVEL := 0x5EA7
const _SALT_FLASH := 0xF1A5
const _SALT_FLASH_AT := 0xF1A6
const _SALT_FLASH_YAW := 0xF1A7
const _SALT_FLASH_ELEV := 0xF1A8
const _SALT_WIND := 0x3B1D


## Échantillon complet à l'instant t (s, horloge serveur). def null (WorldDef sans météo) : ensoleillé, vent du projet.
static func sample_at(def: WeatherDef, world_seed: int, t: float, day_amount: float = 1.0) -> WeatherSample:
	var s := WeatherSample.new()
	s.day_amount = clampf(day_amount, 0.0, 1.0)
	if not _usable(def):
		return s
	var i := intensity_at(def, world_seed, t)
	s.state = state_for(i)
	var mix := _mix(def, i)
	s.cloud_cover = clampf(mix.cloud_cover, 0.0, 1.0)
	s.rain = clampf(mix.rain, 0.0, 1.0)
	s.storm = clampf(mix.storm, 0.0, 1.0)
	var base := def.wind_direction.normalized() if def.wind_direction.length() > 0.0001 else Vector2.RIGHT
	var veer := (_noise(def, world_seed, t, _SALT_WIND) * 2.0 - 1.0) * deg_to_rad(def.wind_veer_deg)
	s.wind = base.rotated(veer) * maxf(mix.wind_strength, 0.0)
	if s.state == STORM:
		_apply_flash(s, def, world_seed, t, mix.lightning_per_min)
	return s


## Intensité continue 0..1 (0 = grand beau, 1 = gros orage). def doit être utilisable (voir _usable).
static func intensity_at(def: WeatherDef, world_seed: int, t: float) -> float:
	var x := t / def.change_period_s
	var k := floori(x)
	var f := x - float(k)
	var total := _total_chance(def)
	return lerpf(_level_value(def, world_seed, k, total), _level_value(def, world_seed, k + 1, total), smoothstep(0.0, 1.0, f))


## État affiché pour une intensité.
static func state_for(intensity: float) -> StringName:
	return STATES[clampi(floori(intensity / BAND), 0, STATES.size() - 1)]


## État affiché à l'instant t ; def null : ensoleillé.
static func state_at(def: WeatherDef, world_seed: int, t: float) -> StringName:
	if not _usable(def):
		return SUNNY
	return state_for(intensity_at(def, world_seed, t))


## Réglages fondus à l'instant t (lumière, brouillard, vent…) dans un WeatherStateDef neuf ; null si def null
## (aucune modulation). chance n'a pas de sens dans le résultat.
static func mix_at(def: WeatherDef, world_seed: int, t: float) -> WeatherStateDef:
	if not _usable(def):
		return null
	return _mix(def, intensity_at(def, world_seed, t))


## État courant du monde chargé (Db.world(), Game.server_time()) : HUD, contexte.
static func current_state() -> StringName:
	var w := Db.world()
	if w == null:
		return SUNNY
	return state_at(w.weather, w.seed, Game.server_time())


# --- Interne -------------------------------------------------------------------------------------------------

## Une météo absente ou incomplète (Db.validate le signale) se comporte comme « toujours ensoleillé », sans erreur
## à chaque image.
static func _usable(def: WeatherDef) -> bool:
	if def == null or not (def.change_period_s > 0.0):
		return false
	if def.sunny == null or def.cloudy == null or def.rain == null or def.storm == null:
		return false
	return _total_chance(def) > 0.0


# Appelé à chaque échantillon : sans tableau intermédiaire (chemin chaud, plusieurs fois par image).
static func _total_chance(def: WeatherDef) -> float:
	return maxf(def.sunny.chance, 0.0) + maxf(def.cloudy.chance, 0.0) + maxf(def.rain.chance, 0.0) + maxf(def.storm.chance, 0.0)


## Intensité au tirage k : centre de la bande de l'état tiré selon les chance (total = _total_chance).
static func _level_value(def: WeatherDef, world_seed: int, k: int, total: float) -> float:
	var u := _hash01(world_seed, k, _SALT_LEVEL) * total
	var acc := maxf(def.sunny.chance, 0.0)
	if u < acc:
		return 0.5 * BAND
	acc += maxf(def.cloudy.chance, 0.0)
	if u < acc:
		return 1.5 * BAND
	acc += maxf(def.rain.chance, 0.0)
	if u < acc:
		return 2.5 * BAND
	return 3.5 * BAND


## Poids des quatre états pour une intensité : fondu sur ± blend autour des seuils 0,25 / 0,5 / 0,75.
static func _weights(def: WeatherDef, intensity: float) -> PackedFloat32Array:
	var b := clampf(def.blend, 0.0, MAX_BLEND - 0.001)
	var steps := PackedFloat32Array()
	for n in range(1, STATES.size()):
		var th := n * BAND
		if b <= 0.0:
			steps.append(1.0 if intensity >= th else 0.0)
		else:
			steps.append(smoothstep(th - b, th + b, intensity))
	return PackedFloat32Array([1.0 - steps[0], steps[0] - steps[1], steps[1] - steps[2], steps[2]])


static func _mix(def: WeatherDef, intensity: float) -> WeatherStateDef:
	var w := _weights(def, intensity)
	var states := def.states()
	var out := WeatherStateDef.new()
	out.chance = 0.0
	out.cloud_cover = 0.0
	out.rain = 0.0
	out.storm = 0.0
	out.sun_energy = 0.0
	out.shadow_opacity = 0.0
	out.ambient_energy = 0.0
	out.ambient_grey = 0.0
	out.fog_distance = 0.0
	out.wind_strength = 0.0
	out.lightning_per_min = 0.0
	for n in range(states.size()):
		var st := states[n]
		var k := w[n]
		out.cloud_cover += st.cloud_cover * k
		out.rain += st.rain * k
		out.storm += st.storm * k
		out.sun_energy += st.sun_energy * k
		out.shadow_opacity += st.shadow_opacity * k
		out.ambient_energy += st.ambient_energy * k
		out.ambient_grey += st.ambient_grey * k
		out.fog_distance += st.fog_distance * k
		out.wind_strength += st.wind_strength * k
		out.lightning_per_min += st.lightning_per_min * k
	return out


## Éclair éventuel du créneau qui contient t (flash, flash_dir). Un éclair tient entièrement dans son créneau.
static func _apply_flash(s: WeatherSample, def: WeatherDef, world_seed: int, t: float, per_min: float) -> void:
	var slot := def.flash_slot_s
	if not (slot > 0.0) or not (per_min > 0.0):
		return
	var n := floori(t / slot)
	if _hash01(world_seed, n, _SALT_FLASH) >= clampf(per_min * slot / 60.0, 0.0, 1.0):
		return
	var dur := clampf(def.flash_duration_s, 0.05, slot)
	var start := float(n) * slot + _hash01(world_seed, n, _SALT_FLASH_AT) * (slot - dur)
	var x := (t - start) / dur
	if x < 0.0 or x >= 1.0:
		return
	s.flash = flash_envelope(x)
	var yaw := _hash01(world_seed, n, _SALT_FLASH_YAW) * TAU
	var elev := deg_to_rad(lerpf(FLASH_MIN_ELEVATION_DEG, FLASH_MAX_ELEVATION_DEG, _hash01(world_seed, n, _SALT_FLASH_ELEV)))
	s.flash_dir = Vector3(cos(elev) * sin(yaw), sin(elev), cos(elev) * cos(yaw)).normalized()


## Forme d'un éclair sur sa durée (x ∈ [0, 1[) : un premier trait vif, un second plus faible, puis une lueur qui s'éteint.
static func flash_envelope(x: float) -> float:
	if x < 0.0 or x >= 1.0:
		return 0.0
	var first := maxf(0.0, 1.0 - absf(x - 0.06) / 0.06)
	var second := 0.75 * maxf(0.0, 1.0 - absf(x - 0.3) / 0.08)
	var glow := 0.35 * pow(1.0 - x, 2.0)   # lueur continue : un éclair reste un seul événement jusqu'à sa fin
	return clampf(maxf(first, maxf(second, glow)), 0.0, 1.0)


## Bruit de valeur lissé 0..1 sur la période des changements (orientation du vent).
static func _noise(def: WeatherDef, world_seed: int, t: float, salt: int) -> float:
	var x := t / def.change_period_s
	var k := floori(x)
	var f := x - float(k)
	return lerpf(_hash01(world_seed, k, salt), _hash01(world_seed, k + 1, salt), smoothstep(0.0, 1.0, f))


## Hachage entier déterministe (identique sur tous les pairs, sans RandomNumberGenerator) → [0, 1[.
## Produits toujours < 2^63 : aucun dépassement d'entier.
static func _hash01(a: int, b: int, salt: int) -> float:
	var h := _mix32(a & _MASK)
	h = _mix32(h ^ (b & _MASK))
	h = _mix32(h ^ ((b >> 32) & _MASK))
	h = _mix32(h ^ (salt & _MASK))
	return float(h) / 4294967296.0


static func _mix32(x: int) -> int:
	x = (((x >> 16) ^ x) * 0x45d9f3b) & _MASK
	x = (((x >> 16) ^ x) * 0x45d9f3b) & _MASK
	return ((x >> 16) ^ x) & _MASK
