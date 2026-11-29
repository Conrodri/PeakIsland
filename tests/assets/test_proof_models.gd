# Rôle : prouve la chaîne d'assets (Blender → .glb → import Godot, ARCHI §17) sur les deux modèles d'essai.
# Exécution : lanceur de tests headless (verify.ps1 importe d'abord les .glb).
extends TestCase

const PROP_PATH: String = "res://assets/models/_proof/proof_prop.glb"
const DUMMY_PATH: String = "res://assets/models/_proof/proof_dummy.glb"
const PROP_BUDGET: int = 300
const DUMMY_BUDGET: int = 1500
const EXPECTED_ANIMS: Array[String] = ["attack", "idle", "run"]
const ATTACK_MIN_S: float = 0.7
const ATTACK_MAX_S: float = 1.2


func _load_root(path: String) -> Node:
	var packed: PackedScene = load(path) as PackedScene
	assert_not_null(packed, "%s doit être importé en PackedScene" % path)
	if packed == null:
		return null
	return packed.instantiate()


func _triangles(node: Node) -> int:
	var total: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		total += (node as MeshInstance3D).mesh.get_faces().size() / 3
	for c in node.get_children():
		total += _triangles(c)
	return total


func test_prop_within_budget() -> void:
	var root: Node = _load_root(PROP_PATH)
	if root == null:
		return
	var tris: int = _triangles(root)
	assert_true(tris > 0, "le tonneau a des triangles")
	assert_true(tris <= PROP_BUDGET, "tonneau %d triangles (budget %d)" % [tris, PROP_BUDGET])
	assert_eq(root.find_children("*", "AnimationPlayer", true, false).size(), 0, "le tonneau n'est pas animé")
	root.free()


func test_dummy_has_exactly_the_contract_animations() -> void:
	var root: Node = _load_root(DUMMY_PATH)
	if root == null:
		return
	var players: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
	assert_eq(players.size(), 1, "un seul AnimationPlayer")
	if players.size() == 1:
		var player: AnimationPlayer = players[0] as AnimationPlayer
		var names: Array[String] = []
		for a in player.get_animation_list():
			if String(a) != "RESET":
				names.append(String(a))
		names.sort()
		assert_eq(names, EXPECTED_ANIMS, "noms d'animations conservés tels quels")
		for n in EXPECTED_ANIMS:
			if player.has_animation(n):
				assert_true(player.get_animation(n).length > 0.0, "%s a une durée" % n)
		if player.has_animation("attack"):
			var d: float = player.get_animation("attack").length
			assert_true(d >= ATTACK_MIN_S and d <= ATTACK_MAX_S, "attack dure %.3f s" % d)
	assert_true(_triangles(root) <= DUMMY_BUDGET, "mannequin dans son budget")
	root.free()
