# Rôle : vérifie les 5 visuels de monstres animés (modèles .glb de T19a, contrat ARCHI §14.4) : un seul AnimationPlayer (celui du
# modèle), animations attendues, attack de 0,7 à 1,2 s avec l'impact à l'image 10 (≈ 0,42 s), boucles propres, retour au repos,
# avant du modèle = −Z, œil du cyclope immobile.
# Exécution : lanceur de tests headless.
extends TestCase

const MONSTERS: Array[String] = ["tree_monster", "cyclops", "wolf", "stone_golem", "wisp", "training_dummy"]
const BASE_ANIMS: Array[String] = ["attack", "hit", "idle", "run"]
const WITH_DEATH: Array[String] = ["tree_monster", "wisp"]
const IMPACT_T: float = 10.0 / 24.0
const IMPACT_TOL: float = 0.05
const EYE_TOL: float = 0.10
const REST_TOL: float = 0.02
const STEP: float = 1.0 / 48.0


func _load(monster: String) -> Node3D:
	var root: Node3D = (load("res://visuals/monsters/%s.tscn" % monster) as PackedScene).instantiate() as Node3D
	add_child(root)
	return root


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


## Écart du squelette à sa pose de repos : somme, os par os, des déplacements, angles et échelles locaux.
func _deviation(sk: Skeleton3D) -> float:
	var d: float = 0.0
	for i: int in range(sk.get_bone_count()):
		var rest: Transform3D = sk.get_bone_rest(i)
		d += (sk.get_bone_pose_position(i) - rest.origin).length()
		d += sk.get_bone_pose_rotation(i).angle_to(rest.basis.get_rotation_quaternion())
		d += (sk.get_bone_pose_scale(i) - rest.basis.get_scale()).length()
	return d


## Pose d'un os dans le repère du squelette, calculée depuis les poses locales (valable sans image rendue).
func _bone_global(sk: Skeleton3D, bone: int) -> Transform3D:
	var local: Transform3D = Transform3D(Basis(sk.get_bone_pose_rotation(bone)).scaled(sk.get_bone_pose_scale(bone)), sk.get_bone_pose_position(bone))
	var parent: int = sk.get_bone_parent(bone)
	return local if parent < 0 else _bone_global(sk, parent) * local


## Portée vers l'avant : z maximal des os dans le repère du squelette (le modèle importé regarde +Z ; le demi-tour est sur Model).
func _reach(sk: Skeleton3D) -> float:
	var best: float = -INF
	for i: int in range(sk.get_bone_count()):
		best = maxf(best, _bone_global(sk, i).origin.z)
	return best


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


func test_one_player_and_expected_animations() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		assert_not_null(player, "AnimationPlayer : %s" % monster)
		assert_not_null(root.get_node_or_null("Model"), "nœud Model : %s" % monster)
		assert_not_null(_skeleton(root), "Skeleton3D importé : %s" % monster)
		assert_eq(root.get_class(), "Node3D", "racine Node3D : %s" % monster)
		assert_null(root.get_script(), "racine sans script : %s" % monster)
		if player != null:
			var names: Array = Array(player.get_animation_list())
			names.sort()
			var expected: Array = BASE_ANIMS.duplicate()
			if monster in WITH_DEATH:
				expected.append("death")
			expected.sort()
			assert_eq(names, expected, "animations : %s" % monster)
		root.queue_free()


func test_attack_duration_and_impact() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		var sk: Skeleton3D = _skeleton(root)
		var length: float = player.get_animation("attack").length
		assert_true(length >= 0.7 and length <= 1.2, "%s : attack dure %.2f s" % [monster, length])
		_seek(player, "attack", 0.0)
		var start: float = _reach(sk)
		var best_t: float = 0.0
		var best: float = -INF
		var t: float = 0.0
		while t <= length + 0.0001:
			_seek(player, "attack", t)
			var reach: float = _reach(sk)
			if reach > best + 0.0001:
				best = reach
				best_t = t
			t += STEP
		assert_true(best - start > 0.1, "%s : le coup porte vers l'avant (%.2f m)" % [monster, best - start])
		assert_true(absf(best_t - IMPACT_T) <= IMPACT_TOL + 0.04, "%s : portée maximale à %.3f s" % [monster, best_t])
		_seek(player, "attack", IMPACT_T)
		assert_true(_reach(sk) >= start + 0.9 * (best - start), "%s : au moment de l'impact, le coup est presque à fond" % monster)
		root.queue_free()


func test_loops_are_clean() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		for name: String in ["idle", "run"]:
			var anim: Animation = player.get_animation(name)
			assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "%s/%s boucle (réglage d'import)" % [monster, name])
			assert_true(anim.get_track_count() > 0, "%s/%s a des pistes" % [monster, name])
			for i: int in range(anim.get_track_count()):
				var last: int = anim.track_get_key_count(i) - 1
				assert_true(_same(anim.track_get_key_value(i, 0), anim.track_get_key_value(i, last)),
						"%s/%s piste %d : première et dernière clés différentes" % [monster, name, i])
		root.queue_free()


func test_pose_returns_to_rest() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		var sk: Skeleton3D = _skeleton(root)
		for name: String in ["attack", "hit"]:
			_seek(player, name, player.get_animation(name).length)
			assert_true(_deviation(sk) < REST_TOL, "%s/%s : squelette hors repos à la fin (%.3f)" % [monster, name, _deviation(sk)])
		# idle boucle : sa fin retrouve son début.
		_seek(player, "idle", 0.0)
		var first: float = _deviation(sk)
		_seek(player, "idle", player.get_animation("idle").length)
		assert_true(absf(_deviation(sk) - first) < REST_TOL, "%s/idle : fin différente du début" % monster)
		if monster in WITH_DEATH:
			_seek(player, "death", player.get_animation("death").length)
			assert_true(_deviation(sk) > 0.5, "%s/death : doit finir loin du repos (%.3f)" % [monster, _deviation(sk)])
		root.queue_free()


func test_hit_is_brief() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var length: float = _player(root).get_animation("hit").length
		assert_true(length > 0.0 and length <= 0.5, "%s : hit dure %.2f s" % [monster, length])
		root.queue_free()


## Avant gameplay = −Z : la tête est devant le corps (loup) ; le modèle importé regarde +Z, le demi-tour est posé sur Model.
func test_wolf_faces_minus_z() -> void:
	var root: Node3D = _load("wolf")
	var sk: Skeleton3D = _skeleton(root)
	var head: Vector3 = sk.global_transform * _bone_global(sk, sk.find_bone("tete")).origin
	var body: Vector3 = sk.global_transform * _bone_global(sk, sk.find_bone("corps")).origin
	assert_true(head.z < body.z - 0.3, "loup : la tête (z=%.2f) est devant le corps (z=%.2f), avant = −Z" % [head.z, body.z])
	root.queue_free()


## Le repère zone_eye (Marker3D, enfant direct de la racine) reste au centre de l'œil du modèle et l'œil ne bouge pas.
func test_cyclops_eye_stays_put() -> void:
	var root: Node3D = _load("cyclops")
	var player: AnimationPlayer = _player(root)
	var sk: Skeleton3D = _skeleton(root)
	var eye: Marker3D = root.get_node("zone_eye") as Marker3D
	assert_not_null(eye, "zone_eye est un Marker3D")
	assert_eq(eye.get_parent(), root, "zone_eye enfant direct de la racine")
	assert_eq(eye.position, Vector3(0, 3.2, -0.9), "zone_eye à sa place (la zone de touche Eye de systems/ est au même point)")
	assert_eq(root.find_child("zone_eye", true, false), eye, "find_child(zone_eye) renvoie le Marker3D, pas l'objet vide du .glb")
	# Repère d'œil du modèle (objet vide zone_eye du .glb) : même point que le marqueur.
	var model_eye: Node3D = (root.get_node("Model") as Node).find_child("zone_eye", true, false) as Node3D
	assert_not_null(model_eye, "repère zone_eye dans le .glb")
	if model_eye != null:
		assert_true((model_eye.global_position - eye.global_position).length() < 0.05, "marqueur = repère du modèle")
	# L'œil est porté par l'os tete : sa position (repère de la racine) ne dérive pas pendant les animations.
	var head: int = sk.find_bone("tete")
	var eye_in_head: Vector3 = _bone_global(sk, head).affine_inverse() * (sk.global_transform.affine_inverse() * eye.global_position)
	for name: String in ["idle", "run", "attack", "hit"]:
		var length: float = player.get_animation(name).length
		var worst: float = 0.0
		var t: float = 0.0
		while t <= length + 0.0001:
			_seek(player, name, t)
			var now: Vector3 = sk.global_transform * (_bone_global(sk, head) * eye_in_head)
			worst = maxf(worst, (now - eye.global_position).length())
			t += STEP
		assert_true(worst <= EYE_TOL, "cyclope/%s : l'œil bouge de %.3f m" % [name, worst])
	root.queue_free()
