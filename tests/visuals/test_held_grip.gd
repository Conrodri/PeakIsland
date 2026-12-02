# Rôle : vérifie la prise en main des objets tenus (ARCHI §8.3, « Prise en main ») : chaque scène de visuals/items/
# tenue par le joueur, posée sur hand_r comme le fait HandAnchor, est tenue par le manche, la partie utile vers l'avant
# (lame, fer, pointe, flamme…) au repos et au milieu de l'attaque. hand_r garde la pose de l'os (main dans l'axe du bras).
# Exécution : lanceur de tests headless.
extends "res://tests/visuals/anim_test_base.gd"

const GESTURE_T: float = 0.125
const FIST := Vector3(0, 0.06, 0)          # centre du poing dans le repère de hand_r

# Points du modèle (repère du .glb : manche le long de +Y, origine au bout du manche, avant de la lame vers −Z).
const AXE_HEAD := Vector3(0, 0.75, -0.15)
const PICKAXE_TIP := Vector3(0, 0.84, -0.35)
const SWORD_TIP := Vector3(0, 0.95, 0)
const SCYTHE_TIP := Vector3(0, 1.12, -0.45)
const TORCH_FLAME := Vector3(0, 0.58, 0)
const ROD_TIP := Vector3(0, 1.4, 0)
const SLING_POUCH := Vector3(0, 0.025, 0)
const SLING_KNOT := Vector3(0.06, 0.385, 0)

var _root: Node3D
var _ap: AnimationPlayer
var _hand: Node3D
var _anchor: Node3D


func before_each() -> void:
	_root = (load("res://visuals/characters/player.tscn") as PackedScene).instantiate() as Node3D
	add_child(_root)
	_ap = _player(_root)
	_hand = _root.find_child("hand_r", true, false) as Node3D
	_anchor = Node3D.new()
	add_child(_anchor)


func after_each() -> void:
	_root.queue_free()
	_anchor.queue_free()


## Pose l'animation, recopie hand_r sur l'ancre (comme Player._follow_hand), renvoie le repère global du nœud Model.
func _held(item: String, anim: String, t: float) -> Transform3D:
	for c: Node in _anchor.get_children():
		c.free()
	var inst := (load("res://visuals/items/%s.tscn" % item) as PackedScene).instantiate() as Node3D
	_anchor.add_child(inst)
	_seek(_ap, anim, t)
	await wait_frames(2)
	_anchor.global_transform = _hand.global_transform
	return (inst.get_node("Model") as Node3D).global_transform


func _fist() -> Vector3:
	return _hand.global_transform * FIST


func test_hand_bone_keeps_its_pose() -> void:
	var sk := _skeleton(_root)
	var bone := sk.find_bone("hand_r")
	_seek(_ap, "idle", 0.0)
	await wait_frames(2)
	assert_true(sk.get_bone_pose_rotation(bone).is_equal_approx(sk.get_bone_rest(bone).basis.get_rotation_quaternion()),
			"aucune rotation imposée à l'os hand_r : la main reste dans l'axe du bras")


func test_axe_blade_forward_and_down() -> void:
	for p: Array in [["idle", 0.0], ["attack", GESTURE_T]]:
		var m: Transform3D = await _held("axe", p[0], p[1])
		var fist := _fist()
		var head := m * AXE_HEAD
		assert_true(head.z < fist.z - 0.4, "hache (%s) : fer devant la main (%.2f / %.2f)" % [p[0], head.z, fist.z])
		assert_true(head.y < fist.y + 0.4, "hache (%s) : fer pas au-dessus de la tête (%.2f)" % [p[0], head.y - fist.y])
		var edge := -m.basis.z.normalized()
		assert_true(edge.y < -0.5, "hache (%s) : tranchant vers le bas (%.2f), pas vers le haut" % [p[0], edge.y])
		assert_true(m.origin.distance_to(fist) < 0.15, "hache (%s) : tenue par le bout du manche" % p[0])


func test_pickaxe_and_sword_point_forward() -> void:
	for item: String in ["pickaxe", "sword"]:
		var tip_local: Vector3 = PICKAXE_TIP if item == "pickaxe" else SWORD_TIP
		for p: Array in [["idle", 0.0], ["attack", GESTURE_T]]:
			var m: Transform3D = await _held(item, p[0], p[1])
			var fist := _fist()
			var tip := m * tip_local
			assert_true(tip.z < fist.z - 0.4, "%s (%s) : tête devant la main (%.2f / %.2f)" % [item, p[0], tip.z, fist.z])
			assert_true(m.origin.distance_to(fist) < 0.15, "%s (%s) : tenue par le manche" % [item, p[0]])
	# L'épée a le plat sur les côtés : les tranchants (axe X du modèle) restent dans le plan vertical avant-arrière.
	var s: Transform3D = await _held("sword", "idle", 0.0)
	assert_true(absf(s.basis.x.normalized().x) < 0.2, "épée : tranchants vers le haut et le bas, plat sur les côtés")


func test_scythe_blade_forward() -> void:
	for p: Array in [["idle", 0.0], ["attack", GESTURE_T]]:
		var m: Transform3D = await _held("scythe", p[0], p[1])
		var fist := _fist()
		var tip := m * SCYTHE_TIP
		assert_true(tip.z < fist.z - 0.15, "faux (%s) : lame devant la main (%.2f / %.2f)" % [p[0], tip.z, fist.z])
		var top := m * Vector3(0, 1.3, 0)
		assert_true(top.y > fist.y, "faux (%s) : manche vers le haut" % p[0])
		assert_true(top.z < 0.0, "faux (%s) : haut du manche devant le corps (%.2f), pas à travers la tête" % [p[0], top.z])


func test_torch_and_rod_point_up() -> void:
	for p: Array in [["idle", 0.0], ["walk", 0.17], ["attack", GESTURE_T]]:
		var torch: Transform3D = await _held("torch", p[0], p[1])
		assert_true((torch * TORCH_FLAME).y > _fist().y + 0.2, "torche (%s) : flamme en haut" % p[0])
		var rod: Transform3D = await _held("fishing_rod", p[0], p[1])
		var fist := _fist()
		var tip := rod * ROD_TIP
		assert_true(tip.y > fist.y + 0.5, "canne (%s) : scion en haut (%.2f)" % [p[0], tip.y - fist.y])
	var idle_rod: Transform3D = await _held("fishing_rod", "idle", 0.0)
	assert_true((idle_rod * ROD_TIP).z < _fist().z - 0.8, "canne au repos : scion devant")


func test_sling_hangs_from_the_fist() -> void:
	var m: Transform3D = await _held("sling", "idle", 0.0)
	var fist := _fist()
	assert_true((m * SLING_POUCH).y < fist.y - 0.25, "fronde : poche pendue sous le poing")
	assert_true(Vector2((m * SLING_KNOT).x, (m * SLING_KNOT).z).distance_to(Vector2(fist.x, fist.z)) < 0.12
			and absf((m * SLING_KNOT).y - fist.y) < 0.08, "fronde : nœuds des lanières dans le poing")
