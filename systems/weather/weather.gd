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
	sample_into(s, WeatherStateDef.new(), def, world_seed, t, day_amount)
	return s


## sample_at et mix_at en un seul calcul, sans allocation (chemin chaud de World, chaque image) : remplit out (tous ses
## champs) et mix_out (réglages fondus, comme mix_at). Faux si def est inutilisable : out ensoleillé, mix_out inchangé
## (aucune modulation). Fonction pure du temps et de la graine, comme sample_at.
static func sample_into(out: WeatherSample, mix_out: WeatherStateDef, def: WeatherDef, world_seed: int, t: float, day_amount: float = 1.0) -> bool:
	out.reset(clampf(day_amount, 0.0, 1.0))
	if not _usable(def):
		return false
	var i := intensity_at(def, world_seed, t)
	out.state = state_for(i)
	_mix_into(def, i, mix_out)
	out.cloud_cover = clampf(mix_out.cloud_cover, 0.0, 1.0)
	out.rain = clampf(mix_out.rain, 0.0, 1.0)
	out.storm = clampf(mix_out.storm, 0.0, 1.0)
	var base := def.wind_direction.normalized() if def.wind_direction.length() > 0.0001 else Vector2.RIGHT
	var veer := (_noise(def, world_seed, t, _SALT_WIND) * 2.0 - 1.0) * deg_to_rad(def.wind_veer_deg)
	out.wind = base.rotated(veer) * maxf(mix_out.wind_strength, 0.0)
	if out.state == STORM:
		_apply_flash(out, def, world_seed, t, mix_out.lightning_per_min)
	return true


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
	var out := WeatherStateDef.new()
	_mix_into(def, intensity_at(def, world_seed, t), out)
	return out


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


## Seuil fondu de la bande n (1..3) : 0 sous th - blend, 1 au-dessus de th + blend (th = n × BAND).
static func _step(n: int, b: float, intensity: float) -> float:
	var th := n * BAND
	if b <= 0.0:
		return 1.0 if intensity >= th else 0.0
	return smoothstep(th - b, th + b, intensity)


## Réglages fondus pour une intensité, écrits dans out (réutilisé : aucune allocation). Poids des quatre états : fondu
## sur ± blend autour des seuils 0,25 / 0,5 / 0,75. chance n'a pas de sens dans le résultat (0).
static func _mix_into(def: WeatherDef, intensity: float, out: WeatherStateDef) -> void:
	var b := clampf(def.blend, 0.0, MAX_BLEND - 0.001)
	var s1 := _step(1, b, intensity)
	var s2 := _step(2, b, intensity)
	var s3 := _step(3, b, intensity)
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
	_add_state(out, def.sunny, 1.0 - s1)
	_add_state(out, def.cloudy, s1 - s2)
	_add_state(out, def.rain, s2 - s3)
	_add_state(out, def.storm, s3)


static func _add_state(out: WeatherStateDef, st: WeatherStateDef, k: float) -> void:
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
