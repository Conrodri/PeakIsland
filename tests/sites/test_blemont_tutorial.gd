# Rôle : tests de la sous-scène du tutoriel de Blémont (world/sites/parts/blemont_tutorial.tscn) — instanciée une fois
# dans le site d'apparition, tuteur Anselme et pantin d'entraînement à quelques mètres du point d'apparition, dégagés,
# tournés vers lui ; pantin unique, à point fixe, de jour comme de nuit — ARCHI §13, CARDS §5.1.
# Exécution : lanceur de tests headless, sur le contenu réel (island.tres, scène de Blémont).
extends TestCase

const TUTORIAL_SCENE := "res://world/sites/parts/blemont_tutorial.tscn"
const TUTOR_MAX_FROM_SPAWN := 10.0   # le tuteur se voit et se rejoint dès l'apparition
const TUTOR_MIN_FROM_SPAWN := 2.5    # sans encombrer le point d'apparition
const DUMMY_MAX_FROM_TUTOR := 6.0    # le pantin est « à côté » du tuteur (son dialogue le dit)
const CLEARANCE := 0.6

var _root: Node3D


func before_each() -> void:
	var site := Db.world().find_site(Db.world().spawn_site)
	assert_not_null(site, "site d'apparition")
	if site != null:
		_root = (load(site.scene_path) as PackedScene).instantiate() as Node3D


func after_each() -> void:
	if is_instance_valid(_root):
		_root.free()
	_root = null


func _descendants(n: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_descendants(c))
	return out


## Repère relatif à la racine du site (la scène n'est pas dans l'arbre).
func _xform(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != _root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Nom de la forme statique (boîte ou cylindre) qui occupe p, marge comprise ; "" si dégagé.
func _blocked(p: Vector3) -> String:
	for n in _descendants(_root):
		var cs := n as CollisionShape3D
		if cs == null or not (cs.get_parent() is StaticBody3D):
			continue
		var inv := _xform(cs).affine_inverse()
		for h: float in [0.3, 1.0, 1.7]:
			var q := inv * Vector3(p.x, p.y + h, p.z)
			if cs.shape is BoxShape3D:
				var half := (cs.shape as BoxShape3D).size * 0.5 + Vector3.ONE * CLEARANCE
				if absf(q.x) <= half.x and absf(q.y) <= half.y and absf(q.z) <= half.z:
					return cs.name
			elif cs.shape is CylinderShape3D:
				var cyl := cs.shape as CylinderShape3D
				if Vector2(q.x, q.z).length() <= cyl.radius + CLEARANCE and absf(q.y) <= cyl.height * 0.5 + CLEARANCE:
					return cs.name
	return ""


func _tutor() -> NPC:
	for n in _descendants(_root):
		if n is NPC and (n as NPC).npc_id == &"anselme":
			return n as NPC
	return null


func _dummy_spawners() -> Array[MonsterSpawner]:
	var out: Array[MonsterSpawner] = []
	for n in _descendants(_root):
		if n is MonsterSpawner and (n as MonsterSpawner).monster_id == &"pantin":
			out.append(n as MonsterSpawner)
	return out


func test_tutorial_part_is_instanced_once_in_spawn_site() -> void:
	if _root == null:
		return
	var parts := 0
	for n in _descendants(_root):
		if n.owner == _root and n.scene_file_path == TUTORIAL_SCENE:
			parts += 1
	assert_eq(parts, 1, "sous-scène du tutoriel instanciée une fois dans %s" % Db.world().spawn_site)
	assert_not_null(_tutor(), "tuteur Anselme posé")
	assert_eq(_dummy_spawners().size(), 1, "un seul spawner de pantin")


func test_tutor_and_dummy_next_to_spawn_clear_and_facing_it() -> void:
	if _root == null:
		return
	var tutor := _tutor()
	var spawners := _dummy_spawners()
	if tutor == null or spawners.size() != 1:
		fail("tuteur ou pantin absent")
		return
	var dummy := spawners[0]
	var tp := _xform(tutor).origin
	var dp := _xform(dummy).origin
	var d := _flat(tp).length()
	assert_true(d <= TUTOR_MAX_FROM_SPAWN and d >= TUTOR_MIN_FROM_SPAWN, "tuteur à %.1f m de l'apparition" % d)
	assert_true(_flat(dp).distance_to(_flat(tp)) <= DUMMY_MAX_FROM_TUTOR, "pantin près du tuteur")
	assert_eq(_blocked(tp), "", "tuteur dégagé")
	assert_eq(_blocked(dp), "", "pantin dégagé")
	# Tous deux tournés vers l'apparition (l'avant d'un PNJ ou d'un monstre est −Z).
	for n: Node3D in [tutor, dummy]:
		var fwd := _flat(-_xform(n).basis.z).normalized()
		var to_spawn := _flat(-_xform(n).origin).normalized()
		assert_true(fwd.dot(to_spawn) > 0.7, "%s regarde vers l'apparition (%.2f)" % [n.name, fwd.dot(to_spawn)])


func test_dummy_spawner_is_fixed_single_and_always_there() -> void:
	if _root == null:
		return
	for sp: MonsterSpawner in _dummy_spawners():
		assert_eq(sp.count, 1, "un seul pantin")
		assert_true(sp.radius <= 0.0, "point fixe (radius ≤ 0) : il garde sa place et son orientation")
		assert_false(sp.only_night, "de jour comme de nuit")
		assert_not_null(Db.monster(sp.monster_id), "MonsterDef du pantin")
