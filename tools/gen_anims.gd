# Rôle : génère les bibliothèques d'animation des visuels en primitives (monstres, joueur, PNJ) — ARCHI §14.4, §8.3, §13.
# Exécution : outil de développement, sans affichage, relançable (réécrit les .tres sans rien casser) :
#   Godot --headless --path . --script res://tools/gen_anims.gd
# Sorties : visuals/monsters/anims/<nom>.tres, visuals/characters/anims/player.tres et npc.tres.
# Toutes les animations sont des pistes de valeurs sur le nœud « Model » (et, pour le joueur, sur ses membres).
# Les amplitudes et durées sont les paramètres de MONSTERS et des fonctions _player_* ci-dessous.
extends SceneTree

const MONSTER_DIR: String = "res://visuals/monsters/anims/"
const CHAR_DIR: String = "res://visuals/characters/anims/"
const IMPACT_T: float = 0.4   # = Monster.ATTACK_IMPACT_T
const WIND_T: float = 0.22    # instant de la pose d'armement d'une attaque
const CAST_T: float = 0.125   # geste du joueur : image 3 à 24 i/s

# Canal -> [chemin de propriété depuis l'AnimationPlayer, valeur neutre, angles en degrés ?]
const CHANNELS: Dictionary = {
	"mp": ["Model:position", Vector3.ZERO, false],
	"mr": ["Model:rotation", Vector3.ZERO, true],
	"ms": ["Model:scale", Vector3.ONE, false],
	"ar": ["Model/ArmR:rotation", Vector3.ZERO, true],
	"al": ["Model/ArmL:rotation", Vector3.ZERO, true],
	"ll": ["Model/LegL:rotation", Vector3.ZERO, true],
	"lr": ["Model/LegR:rotation", Vector3.ZERO, true],
}

# Paramètres par monstre. Angles en degrés, distances en mètres, durées en secondes.
#  base : position de repos de Model (le feu follet flotte à 1 m).
#  idle   : dur, breath (amplitude de respiration), bob (flottement vertical).
#  run    : dur, bounce, tilt (inclinaison avant), sway (roulis), yaw (ondulation), crouch (affaissement).
#  attack : dur, back / back_tilt (recul d'armement), reach / tilt (détente), wind_scale / strike_scale, strike_y.
#  hit    : squash.   death : dur, axis, angle, lift, sink  (ou shrink pour le feu follet).
#  eye    : position du repère de zone à garder immobile (cyclope), tolérance 7 cm (marge sur les 10 cm du contrat).
const MONSTERS: Dictionary = {
	"tree_monster": {
		"base": Vector3.ZERO,
		"idle": {"dur": 2.4, "breath": 0.02},
		"run": {"dur": 0.8, "bounce": 0.07, "tilt": 8.0, "sway": 5.0},
		"attack": {"dur": 1.0, "back": 0.25, "back_tilt": 12.0, "reach": 0.5, "tilt": 22.0},
		"hit": {"squash": 0.12},
		"death": {"dur": 1.3, "axis": Vector3(0, 0, -1), "angle": 90.0, "lift": 0.9, "sink": 0.3},
	},
	"cyclops": {
		"base": Vector3.ZERO,
		"eye": Vector3(0.0, 3.2, -0.9),
		"idle": {"dur": 2.8, "breath": 0.012},
		"run": {"dur": 1.0, "bounce": 0.04, "tilt": 0.0, "sway": 0.6},
		"attack": {"dur": 1.0, "back": 0.0, "back_tilt": 0.0, "reach": 0.0, "tilt": 0.0,
				"wind_scale": Vector3(0.99, 1.03, 0.99), "strike_scale": Vector3(1.05, 0.93, 1.05)},
		"hit": {"squash": 0.04},
		"death": {"dur": 1.4, "axis": Vector3(1, 0, 0), "angle": 90.0, "lift": 0.5, "sink": 0.2},
	},
	"wolf": {
		"base": Vector3.ZERO,
		"idle": {"dur": 1.6, "breath": 0.03},
		"run": {"dur": 0.4, "bounce": 0.09, "tilt": 10.0, "sway": 3.0, "yaw": 3.0, "crouch": 0.05},
		"attack": {"dur": 0.7, "back": 0.2, "back_tilt": 10.0, "reach": 0.9, "tilt": 15.0, "strike_y": 0.1},
		"hit": {"squash": 0.18},
		"death": {"dur": 0.9, "axis": Vector3(0, 0, 1), "angle": 90.0, "lift": 0.35, "sink": 0.15},
	},
	"stone_golem": {
		"base": Vector3.ZERO,
		"idle": {"dur": 3.2, "breath": 0.01},
		"run": {"dur": 1.2, "bounce": 0.04, "tilt": 4.0, "sway": 5.0},
		"attack": {"dur": 1.2, "back": 0.2, "back_tilt": 10.0, "reach": 0.5, "tilt": 18.0},
		"hit": {"squash": 0.05},
		"death": {"dur": 1.6, "axis": Vector3(-1, 0, 0), "angle": 90.0, "lift": 0.5, "sink": 0.25},
	},
	"wisp": {
		"base": Vector3(0, 1, 0),
		"idle": {"dur": 2.0, "breath": 0.06, "bob": 0.08},
		"run": {"dur": 0.9, "bounce": 0.1, "tilt": 10.0, "sway": 14.0, "yaw": 12.0},
		"attack": {"dur": 0.8, "back": 0.3, "back_tilt": 0.0, "reach": 0.9, "tilt": 0.0,
				"wind_scale": Vector3(1.2, 1.2, 0.7), "strike_scale": Vector3(0.8, 0.8, 1.5)},
		"hit": {"squash": 0.3, "knock": 0.15},
		"death": {"dur": 1.0, "shrink": true},
	},
}


func _initialize() -> void:
	var ok: bool = true
	for monster: String in MONSTERS:
		ok = _save_lib(MONSTER_DIR + monster + ".tres", _monster_lib(MONSTERS[monster])) and ok
	ok = _save_lib(CHAR_DIR + "player.tres", _player_lib()) and ok
	ok = _save_lib(CHAR_DIR + "npc.tres", _npc_lib()) and ok
	quit(0 if ok else 1)


func _save_lib(path: String, lib: AnimationLibrary) -> bool:
	var err: int = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if err != OK:
		push_error("gen_anims : dossier impossible pour %s (erreur %d)" % [path, err])
		return false
	err = ResourceSaver.save(lib, path)
	if err != OK:
		push_error("gen_anims : écriture impossible de %s (erreur %d)" % [path, err])
		return false
	print("gen_anims : %s (%s)" % [path, ", ".join(lib.get_animation_list())])
	return true


# --- Construction générique -----------------------------------------------------------------------

## Une clé : temps + canaux (voir CHANNELS). Un canal absent prend sa valeur neutre.
func _k(t: float, ch: Dictionary = {}) -> Dictionary:
	var key: Dictionary = ch.duplicate()
	key["t"] = t
	return key


func _build(length: float, loop: bool, keys: Array[Dictionary], cubic: bool, base: Vector3 = Vector3.ZERO) -> Animation:
	var anim: Animation = Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for channel: String in CHANNELS:
		var used: bool = false
		for key: Dictionary in keys:
			if key.has(channel):
				used = true
		if not used:
			continue
		var spec: Array = CHANNELS[channel]
		var idx: int = anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(idx, NodePath(spec[0]))
		anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_CUBIC if cubic else Animation.INTERPOLATION_LINEAR)
		anim.value_track_set_update_mode(idx, Animation.UPDATE_CONTINUOUS)
		for key: Dictionary in keys:
			var v: Vector3 = key.get(channel, spec[1])
			if bool(spec[2]):
				v = Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))
			if channel == "mp":
				v += base
			anim.track_insert_key(idx, float(key["t"]), v)
	return anim


func _lib(anims: Dictionary) -> AnimationLibrary:
	var lib: AnimationLibrary = AnimationLibrary.new()
	for name: String in anims:
		lib.add_animation(name, anims[name])
	return lib


# --- Monstres --------------------------------------------------------------------------------------

func _monster_lib(p: Dictionary) -> AnimationLibrary:
	var anims: Dictionary = {
		"idle": _build_monster(p, "idle", _idle_keys(p["idle"]), float(p["idle"]["dur"]), true, true),
		"run": _build_monster(p, "run", _run_keys(p["run"]), float(p["run"]["dur"]), true, true),
		"attack": _build_monster(p, "attack", _attack_keys(p["attack"]), float(p["attack"]["dur"]), false, false),
		"hit": _build_monster(p, "hit", _hit_keys(p["hit"]), 0.25, false, false),
		"death": _build_monster(p, "death", _death_keys(p["death"]), float(p["death"]["dur"]), false, false),
	}
	return _lib(anims)


func _build_monster(p: Dictionary, anim_name: String, keys: Array[Dictionary], length: float, loop: bool, cubic: bool) -> Animation:
	if p.has("eye") and anim_name != "death":
		keys = _pin_eye(keys, p["eye"], 0.07)
	return _build(length, loop, keys, cubic, p["base"])


## Corrige la position de Model clé par clé pour que le repère « eye » ne s'écarte pas de plus de tol.
func _pin_eye(keys: Array[Dictionary], eye: Vector3, tol: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: Dictionary in keys:
		var k: Dictionary = key.duplicate()
		var rot: Vector3 = k.get("mr", Vector3.ZERO)
		var scl: Vector3 = k.get("ms", Vector3.ONE)
		var pos: Vector3 = k.get("mp", Vector3.ZERO)
		var basis: Basis = Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))).scaled_local(scl)
		var moved: Vector3 = basis * eye + pos
		var delta: Vector3 = eye - moved
		if delta.length() > tol:
			pos += delta * (1.0 - tol / delta.length())
		k["mp"] = pos
		out.append(k)
	return out


func _idle_keys(q: Dictionary) -> Array[Dictionary]:
	var d: float = q["dur"]
	var b: float = q["breath"]
	var bob: float = q.get("bob", 0.0)
	var up: Dictionary = {"ms": Vector3(1.0 + b * 0.4, 1.0 + b, 1.0 + b * 0.4), "mp": Vector3(0, bob, 0)}
	return [_k(0.0), _k(d * 0.5, up), _k(d)]


func _run_keys(q: Dictionary) -> Array[Dictionary]:
	var d: float = q["dur"]
	var keys: Array[Dictionary] = []
	for i: int in range(5):
		var f: float = float(i) / 4.0
		var swing: float = [0.0, 1.0, 0.0, -1.0, 0.0][i]
		var up: float = 1.0 if i % 2 == 1 else 0.0
		var crouch: float = q.get("crouch", 0.0)
		keys.append(_k(d * f, {
			"mp": Vector3(0, float(q["bounce"]) * up - crouch, 0),
			"mr": Vector3(-float(q["tilt"]), float(q.get("yaw", 0.0)) * swing, float(q["sway"]) * swing),
		}))
	return keys


## Pose partielle : même pose atténuée par un poids (0 = repos, 1 = pleine).
func _blend(key: Dictionary, t: float, w: float) -> Dictionary:
	var out: Dictionary = {}
	for channel: String in CHANNELS:
		if key.has(channel):
			var neutral: Vector3 = CHANNELS[channel][1]
			var v: Vector3 = key[channel]
			out[channel] = neutral.lerp(v, w)
	return _k(t, out)


func _attack_keys(q: Dictionary) -> Array[Dictionary]:
	var d: float = q["dur"]
	var back: float = q["back"]
	var wind: Dictionary = {
		"mp": Vector3(0, 0, back),
		"mr": Vector3(float(q["back_tilt"]), 0, 0),
		"ms": q.get("wind_scale", Vector3.ONE),
	}
	var strike: Dictionary = {
		"mp": Vector3(0, float(q.get("strike_y", 0.0)), -float(q["reach"])),
		"mr": Vector3(-float(q["tilt"]), 0, 0),
		"ms": q.get("strike_scale", Vector3.ONE),
	}
	var follow_t: float = IMPACT_T + (d - IMPACT_T) * 0.3
	return [_k(0.0), _k(WIND_T, wind), _k(IMPACT_T, strike), _blend(strike, follow_t, 0.55), _k(d)]


func _hit_keys(q: Dictionary) -> Array[Dictionary]:
	var s: float = q["squash"]
	var squash: Dictionary = {
		"ms": Vector3(1.0 + s * 0.8, 1.0 - s, 1.0 + s * 0.8),
		"mp": Vector3(0, 0, float(q.get("knock", 0.0))),
	}
	return [_k(0.0), _k(0.08, squash), _k(0.25)]


func _death_keys(q: Dictionary) -> Array[Dictionary]:
	var d: float = q["dur"]
	if q.get("shrink", false):
		return [
			_k(0.0),
			_k(d * 0.1, {"ms": Vector3(1.3, 1.3, 1.3)}),
			_k(d * 0.35, {"ms": Vector3(0.7, 0.7, 0.7), "mp": Vector3(0, 0.1, 0)}),
			_k(d * 0.5, {"ms": Vector3(1.0, 1.0, 1.0), "mp": Vector3(0, 0.15, 0)}),
			_k(d * 0.8, {"ms": Vector3(0.3, 0.3, 0.3), "mp": Vector3(0, 0.3, 0)}),
			_k(d, {"ms": Vector3(0.01, 0.01, 0.01), "mp": Vector3(0, 0.35, 0)}),
		]
	var axis: Vector3 = q["axis"]
	var angle: float = q["angle"]
	var lift: float = q["lift"]
	var sink: float = q["sink"]
	return [
		_k(0.0),
		_k(d * 0.35, {"mr": axis * angle * 0.2}),
		_k(d * 0.6, {"mr": axis * angle, "mp": Vector3(0, lift, 0)}),
		_k(d * 0.7, {"mr": axis * angle * 0.93, "mp": Vector3(0, lift, 0)}),
		_k(d * 0.8, {"mr": axis * angle, "mp": Vector3(0, lift, 0)}),
		_k(d, {"mr": axis * angle, "mp": Vector3(0, lift - sink, 0)}),
	]


# --- Joueur ----------------------------------------------------------------------------------------

func _player_lib() -> AnimationLibrary:
	var rest: Dictionary = {}
	return _lib({
		"idle": _build(1.0, true, [
			_k(0.0),
			_k(0.5, {"ms": Vector3(1.005, 1.015, 1.005), "ar": Vector3(0, 0, 2), "al": Vector3(0, 0, -2)}),
			_k(1.0)], true),
		"walk": _build(0.67, true, _gait_keys(0.67, 28.0, 22.0, 0.04, 0.0), true),
		"sprint": _build(0.5, true, _gait_keys(0.5, 55.0, 60.0, 0.09, -14.0), true),
		"jump": _build(0.25, false, [
			_k(0.0),
			_k(0.125, _jump_pose()),
			_k(0.25, _jump_pose())], false),
		"cast": _build(0.5, false, [
			_k(0.0, rest),
			_k(0.06, {"ar": Vector3(-45, 0, 0), "mr": Vector3(5, 0, 0)}),
			_k(CAST_T, {"ar": Vector3(100, 0, 0), "mr": Vector3(-8, 0, 0)}),
			_k(0.25, {"ar": Vector3(95, 0, 0), "mr": Vector3(-6, 0, 0)}),
			_k(0.375, {"ar": Vector3(40, 0, 0), "mr": Vector3(-2, 0, 0)}),
			_k(0.5, rest)], false),
		"attack": _build(0.5, false, [
			_k(0.0, rest),
			_k(0.06, {"ar": Vector3(-75, 0, 0), "mr": Vector3(10, 0, 0)}),
			_k(CAST_T, {"ar": Vector3(95, 0, 0), "mr": Vector3(-14, 0, 0), "mp": Vector3(0, -0.03, 0)}),
			_k(0.25, {"ar": Vector3(80, 0, 0), "mr": Vector3(-9, 0, 0), "mp": Vector3(0, -0.02, 0)}),
			_k(0.375, {"ar": Vector3(35, 0, 0), "mr": Vector3(-3, 0, 0)}),
			_k(0.5, rest)], false),
		"death": _build(0.75, false, [
			_k(0.0),
			_k(0.3, {"mr": Vector3(50, 0, 0), "mp": Vector3(0, 0.08, 0), "ar": Vector3(0, 0, 30), "al": Vector3(0, 0, -30)}),
			_k(0.5, {"mr": Vector3(98, 0, 0), "mp": Vector3(0, 0.18, 0), "ar": Vector3(0, 0, 50), "al": Vector3(0, 0, -50),
					"ll": Vector3(8, 0, 4), "lr": Vector3(-8, 0, -4)}),
			_k(0.62, {"mr": Vector3(90, 0, 0), "mp": Vector3(0, 0.18, 0), "ar": Vector3(0, 0, 50), "al": Vector3(0, 0, -50),
					"ll": Vector3(8, 0, 4), "lr": Vector3(-8, 0, -4)}),
			_k(0.75, {"mr": Vector3(90, 0, 0), "mp": Vector3(0, 0.18, 0), "ar": Vector3(0, 0, 50), "al": Vector3(0, 0, -50),
					"ll": Vector3(8, 0, 4), "lr": Vector3(-8, 0, -4)})], false),
	})


func _jump_pose() -> Dictionary:
	return {"ll": Vector3(32, 0, 0), "lr": Vector3(-14, 0, 0), "ar": Vector3(0, 0, 65), "al": Vector3(0, 0, -65),
			"mr": Vector3(-4, 0, 0)}


## Démarche : jambes en opposition, bras en opposition aux jambes, rebond aux passages de jambes.
func _gait_keys(dur: float, leg: float, arm: float, bounce: float, lean: float) -> Array[Dictionary]:
	var keys: Array[Dictionary] = []
	var n: int = 8
	for i: int in range(n + 1):
		var f: float = float(i) / float(n)
		var s: float = snappedf(sin(TAU * f), 0.0001)
		var c: float = snappedf(cos(TAU * f), 0.0001)
		keys.append(_k(dur * f, {
			"ll": Vector3(leg * s, 0, 0),
			"lr": Vector3(-leg * s, 0, 0),
			"ar": Vector3(arm * s, 0, 0),
			"al": Vector3(-arm * s, 0, 0),
			"mp": Vector3(0, bounce * c * c, 0),
			"mr": Vector3(lean, 0, 0),
		}))
	return keys


# --- PNJ -------------------------------------------------------------------------------------------

func _npc_lib() -> AnimationLibrary:
	return _lib({
		"idle": _build(1.2, true, [
			_k(0.0),
			_k(0.6, {"ms": Vector3(1.005, 1.014, 1.005)}),
			_k(1.2)], true),
	})
