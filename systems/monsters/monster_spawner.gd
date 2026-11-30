# Rôle : point d'apparition de monstres posé dans les scènes de sites — ARCHI §14.
# Exécution : actif sur le SERVEUR seulement (sur un client, il ne fait rien).
# Fait apparaître `count` monstres dans `radius` par Game.spawn_entity, les refait apparaître `respawn_s` après
# leur mort. `only_night` : n'apparaît que si Game.is_night() ; ses monstres disparaissent à l'aube.
class_name MonsterSpawner
extends Marker3D

@export var monster_id: StringName
@export var count: int = 1
@export var radius: float = 6.0                     # ≤ 0 : point fixe, orientation du spawner
@export var respawn_s: float = 90.0
@export var only_night: bool = false                # n'apparaît que la nuit ; ses monstres disparaissent à l'aube

var _slots: Array[Dictionary] = []                  # {"monster": Monster ou null, "wait": float} ; wait = délai avant (ré)apparition
var _rng := RandomNumberGenerator.new()
var _def: MonsterDef
var _invalid: bool = false


func _ready() -> void:
	_rng.randomize()
	for i in range(maxi(count, 0)):
		_slots.append({"monster": null, "wait": 0.0})


func _physics_process(delta: float) -> void:
	tick(delta)


## Avance le spawner de delta secondes (temps injectable : les tests l'appellent avec un delta choisi).
func tick(delta: float) -> void:
	if not Net.is_server() or _invalid:
		return
	var world := Game.get_world()
	if world == null:
		return   # monde pas encore chargé : on attend
	if _def == null:
		_def = Db.monster(monster_id)
		if _def == null:
			_invalid = true
			push_error("MonsterSpawner %s : monstre « %s » inconnu, spawner désactivé" % [get_path(), monster_id])
			return
		if _def.scene_path == "":
			_invalid = true
			push_error("MonsterSpawner %s : monstre « %s » sans scene_path, spawner désactivé" % [get_path(), monster_id])
			return
	if only_night and not Game.is_night():
		_despawn_all()
		return
	for slot: Dictionary in _slots:
		var m: Variant = slot["monster"]
		if m != null:
			if is_instance_valid(m) and not (m as Monster).is_queued_for_deletion() and not (m as Monster).health.is_dead():
				continue
			slot["monster"] = null
			slot["wait"] = respawn_s if (is_instance_valid(m) and (m as Monster).health.is_dead()) else 0.0
		slot["wait"] = float(slot["wait"]) - delta
		if float(slot["wait"]) <= 0.0:
			slot["monster"] = _spawn(world)
			slot["wait"] = respawn_s if slot["monster"] == null else 0.0   # échec : nouvel essai après respawn_s


## Aube : les monstres vivants de ce spawner disparaissent, la prochaine nuit les refera apparaître sans délai.
func _despawn_all() -> void:
	for slot: Dictionary in _slots:
		var m: Variant = slot["monster"]
		if m != null and is_instance_valid(m) and not (m as Monster).is_queued_for_deletion():
			Game.despawn_entity(m as Monster)
		slot["monster"] = null
		slot["wait"] = 0.0


## radius ≤ 0 : point fixe, le monstre prend la position et l'orientation (lacet) du spawner (pantin, gardien) ;
## sinon position et orientation tirées au hasard dans le rayon.
func _spawn(world: World) -> Monster:
	var pos := global_position
	var yaw := global_rotation.y
	if radius > 0.0:
		var angle := _rng.randf_range(0.0, TAU)
		var dist := radius * sqrt(_rng.randf())
		pos += Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		yaw = _rng.randf_range(0.0, TAU)
	pos.y = world.height_at(pos.x, pos.z)
	var xform := Transform3D(Basis(Vector3.UP, yaw), pos)
	var params := {"monster_id": monster_id, "spawner_id": StringName(str(get_path()))}
	return Game.spawn_entity(_def.scene_path, xform, params) as Monster
