# Rôle : vérifie les animations en primitives des 5 monstres (contrat ARCHI §14.4) : un seul AnimationPlayer, les 5 animations,
# attack de 0,7 à 1,2 s avec l'impact à 0,4 s, boucles propres, retour au repos, œil du cyclope immobile.
# Exécution : lanceur de tests headless.
extends TestCase

const MONSTERS: Array[String] = ["tree_monster", "cyclops", "wolf", "stone_golem", "wisp"]
const ANIMS: Array[String] = ["idle", "run", "attack", "hit", "death"]
const IMPACT_T: float = 0.4
const IMPACT_TOL: float = 0.05
const EYE_TOL: float = 0.10
const STEP: float = 0.01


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


## Écart de Model à son repos : distance + angle + écart d'échelle (sert à repérer la pose extrême).
func _deviation(model: Node3D, rest: Transform3D) -> float:
	var d: float = (model.transform.origin - rest.origin).length()
	d += model.transform.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion())
	var s: Vector3 = (model.scale - rest.basis.get_scale()).abs()
	return d + s.x + s.y + s.z


func _seek(player: AnimationPlayer, anim: String, t: float) -> void:
	player.play(anim)
	player.seek(t, true)


func test_one_player_and_five_animations() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		assert_not_null(player, "AnimationPlayer : %s" % monster)
		assert_not_null(root.get_node_or_null("Model"), "nœud Model : %s" % monster)
		assert_null(root.get_script(), "racine sans script : %s" % monster)
		if player != null:
			var names: Array = Array(player.get_animation_list())
			names.sort()
			var expected: Array = ANIMS.duplicate()
			expected.sort()
			assert_eq(names, expected, "animations : %s" % monster)
		root.queue_free()


func test_attack_duration_and_impact() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		var model: Node3D = root.get_node("Model") as Node3D
		var rest: Transform3D = model.transform
		var length: float = player.get_animation("attack").length
		assert_true(length >= 0.7 and length <= 1.2, "%s : attack dure %.2f s" % [monster, length])
		var best_t: float = 0.0
		var best: float = -1.0
		var t: float = 0.0
		while t <= length + 0.0001:
			_seek(player, "attack", t)
			var dev: float = _deviation(model, rest)
			if dev > best + 0.0001:
				best = dev
				best_t = t
			t += STEP
		assert_true(absf(best_t - IMPACT_T) <= IMPACT_TOL, "%s : pose extrême à %.2f s" % [monster, best_t])
		root.queue_free()


func test_loops_are_clean() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		for name: String in ["idle", "run"]:
			var anim: Animation = player.get_animation(name)
			assert_true(anim.loop_mode != Animation.LOOP_NONE, "%s/%s boucle" % [monster, name])
			assert_true(anim.get_track_count() > 0, "%s/%s a des pistes" % [monster, name])
			for i: int in range(anim.get_track_count()):
				var last: int = anim.track_get_key_count(i) - 1
				var first_v: Vector3 = anim.track_get_key_value(i, 0)
				var last_v: Vector3 = anim.track_get_key_value(i, last)
				assert_true(first_v.is_equal_approx(last_v), "%s/%s piste %d : première et dernière clés différentes" % [monster, name, i])
				assert_eq(anim.track_get_key_time(i, last), anim.length, "%s/%s : dernière clé à la fin" % [monster, name])
		root.queue_free()


func test_model_returns_to_rest() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var player: AnimationPlayer = _player(root)
		var model: Node3D = root.get_node("Model") as Node3D
		var rest: Transform3D = model.transform
		for name: String in ["idle", "attack", "hit"]:
			_seek(player, name, player.get_animation(name).length)
			assert_true(_deviation(model, rest) < 0.001, "%s/%s : Model déplacé à la fin" % [monster, name])
		_seek(player, "death", player.get_animation("death").length)
		assert_true(_deviation(model, rest) > 0.1, "%s/death : Model doit finir déplacé" % monster)
		root.queue_free()


func test_cyclops_eye_stays_put() -> void:
	var root: Node3D = _load("cyclops")
	var player: AnimationPlayer = _player(root)
	var model: Node3D = root.get_node("Model") as Node3D
	var eye: Marker3D = root.get_node("zone_eye") as Marker3D
	var rest: Transform3D = model.transform
	var eye_in_model: Vector3 = rest.affine_inverse() * eye.position
	for name: String in ["idle", "run", "attack", "hit"]:
		var length: float = player.get_animation(name).length
		var worst: float = 0.0
		var t: float = 0.0
		while t <= length + 0.0001:
			_seek(player, name, t)
			worst = maxf(worst, (model.transform * eye_in_model - eye.position).length())
			t += STEP
		assert_true(worst <= EYE_TOL, "cyclope/%s : l'œil bouge de %.3f m" % [name, worst])
	assert_eq(eye.position, Vector3(0, 3.2, -0.9), "zone_eye à sa place")
	assert_eq(eye.get_parent(), root, "zone_eye enfant direct de la racine")
	root.queue_free()


func test_hit_is_brief() -> void:
	for monster: String in MONSTERS:
		var root: Node3D = _load(monster)
		var length: float = _player(root).get_animation("hit").length
		assert_true(length > 0.0 and length <= 0.5, "%s : hit dure %.2f s" % [monster, length])
		root.queue_free()
