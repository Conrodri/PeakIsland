# Rôle : base commune des tests de visuels animés (joueur, PNJ, monstres) — recherche de l'AnimationPlayer et du
# squelette, pose d'un os, positionnement d'une animation, égalité de valeurs de clés.
# Exécution : lanceur de tests headless. Pas de méthode test_* ici : le lanceur ne collecte que test_*.gd.
extends TestCase


func _players(node: Node, out: Array[AnimationPlayer]) -> void:
	if node is AnimationPlayer:
		out.append(node)
	for child: Node in node.get_children():
		_players(child, out)


func _player(root: Node3D) -> AnimationPlayer:
	var found: Array[AnimationPlayer] = []
	_players(root, found)
	assert_eq(found.size(), 1, "un seul AnimationPlayer : %s" % root.name)
	return root.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _skeleton(root: Node3D) -> Skeleton3D:
	return root.find_child("Skeleton3D", true, false) as Skeleton3D


## Pose d'un os dans le repère du squelette, calculée depuis les poses locales (valable sans image rendue).
## Le modèle importé regarde +Z : le demi-tour posé sur Model fait de −Z l'avant du monde.
func _bone_global(sk: Skeleton3D, bone: int) -> Transform3D:
	var local: Transform3D = Transform3D(Basis(sk.get_bone_pose_rotation(bone)).scaled(sk.get_bone_pose_scale(bone)), sk.get_bone_pose_position(bone))
	var parent: int = sk.get_bone_parent(bone)
	return local if parent < 0 else _bone_global(sk, parent) * local


func _seek(player: AnimationPlayer, anim: String, t: float) -> void:
	player.play(anim)
	player.seek(t, true)


## Deux valeurs de clé (Vector3, Quaternion…) égales ; pour un quaternion, q et −q désignent la même rotation.
func _same(a: Variant, b: Variant) -> bool:
	if a is Quaternion:
		return absf((a as Quaternion).dot(b as Quaternion)) > 0.9999
	if a is Vector3:
		return (a as Vector3).is_equal_approx(b as Vector3)
	return a == b
