# Rôle : vérifie les visuels animés du joueur (ARCHI §8.3) et des 6 PNJ (§13), modèles .glb de T19b : un seul AnimationPlayer
# (celui du modèle), bonnes animations et durées, geste à 0,125 s, hand_r (BoneAttachment3D sur l'os hand_r) qui suit le bras
# vers l'avant (−Z), boucles propres, mort couchée, PNJ en idle seul.
# Exécution : lanceur de tests headless.
extends TestCase

const NPCS: Array[String] = ["npc_tavernkeeper", "npc_villager", "npc_adventurer", "npc_smuggler", "npc_cook", "npc_vendor"]
const PLAYER_ANIMS: Array[String] = ["idle", "walk", "sprint", "jump", "cast", "attack", "death"]
const GESTURE_T: float = 0.125
const GESTURE_TOL: float = 0.05
const STEP: float = 0.005


func _load(path: String) -> Node3D:
	var root: Node3D = (load("res://visuals/characters/%s.tscn" % path) as PackedScene).instantiate() as Node3D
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


## Pose d'un os dans le repère du squelette, calculée depuis les poses locales (valable sans image rendue).
## Le modèle importé regarde +Z : le demi-tour posé sur Model fait de −Z l'avant du monde.
func _bone_global(sk: Skeleton3D, bone: int) -> Transform3D:
	var local: Transform3D = Transform3D(Basis(sk.get_bone_pose_rotation(bone)).scaled(sk.get_bone_pose_scale(bone)), sk.get_bone_pose_position(bone))
	var parent: int = sk.get_bone_parent(bone)
	return local if parent < 0 else _bone_global(sk, parent) * local


func _seek(player: AnimationPlayer, anim: String, t: float) -> void:
	player.play(anim)
	player.seek(t, true)


func _same(a: Variant, b: Variant) -> bool:
	if a is Quaternion:
		return absf((a as Quaternion).dot(b as Quaternion)) > 0.9999
	if a is Vector3:
		return (a as Vector3).is_equal_approx(b as Vector3)
	return a == b


func _closed(anim: Animation, label: String) -> void:
	assert_true(anim.get_track_count() > 0, "%s a des pistes" % label)
	for i: int in range(anim.get_track_count()):
		var last: int = anim.track_get_key_count(i) - 1
		assert_true(_same(anim.track_get_key_value(i, 0), anim.track_get_key_value(i, last)),
				"%s piste %d : première et dernière clés différentes" % [label, i])


func test_player_animations() -> void:
	var root: Node3D = _load("player")
	var player: AnimationPlayer = _player(root)
	assert_null(root.get_script(), "racine sans script")
	assert_not_null(root.get_node_or_null("Model"), "nœud Model")
	var names: Array = Array(player.get_animation_list())
	names.sort()
	var expected: Array = PLAYER_ANIMS.duplicate()
	expected.sort()
	assert_eq(names, expected, "les 7 animations")
	assert_eq(player.get_animation("cast").length, 0.5, "cast dure 0,5 s")
	assert_eq(player.get_animation("attack").length, 0.5, "attack dure 0,5 s")
	assert_eq(player.get_animation("idle").length, 1.0, "idle dure 1 s")
	assert_true(absf(player.get_animation("walk").length - 0.67) < 0.01, "walk dure 0,67 s")
	assert_eq(player.get_animation("sprint").length, 0.5, "sprint dure 0,5 s")
	assert_eq(player.get_animation("jump").length, 0.25, "jump dure 0,25 s")
	assert_eq(player.get_animation("death").length, 0.75, "death dure 0,75 s")
	root.queue_free()


func test_gesture_peaks_at_frame_3() -> void:
	var root: Node3D = _load("player")
	var player: AnimationPlayer = _player(root)
	var sk: Skeleton3D = _skeleton(root)
	var hand: int = sk.find_bone("hand_r")
	assert_true(hand >= 0, "os hand_r")
	for name: String in ["cast", "attack"]:
		_seek(player, name, 0.0)
		var start: float = _bone_global(sk, hand).origin.z
		var best_t: float = 0.0
		var best: float = -INF
		var t: float = 0.0
		while t <= 0.5 + 0.0001:
			_seek(player, name, t)
			var z: float = _bone_global(sk, hand).origin.z
			if z > best + 0.0001:
				best = z
				best_t = t
			t += STEP
		assert_true(absf(best_t - GESTURE_T) <= GESTURE_TOL, "%s : main la plus avancée à %.3f s" % [name, best_t])
		assert_true(best - start > 0.3, "%s : geste visible, main avancée de %.2f m" % [name, best - start])
	root.queue_free()


func test_hand_follows_the_arm() -> void:
	var root: Node3D = _load("player")
	var player: AnimationPlayer = _player(root)
	var sk: Skeleton3D = _skeleton(root)
	var hand: Node3D = root.find_child("hand_r", true, false) as Node3D
	assert_not_null(hand, "hand_r présent")
	if hand == null:
		root.queue_free()
		return
	assert_eq(hand.get_class(), "BoneAttachment3D", "hand_r est un BoneAttachment3D")
	assert_eq(hand.get_parent(), sk, "hand_r sous le Skeleton3D du modèle")
	assert_eq((hand as BoneAttachment3D).bone_name, "hand_r", "attaché à l'os hand_r")
	assert_eq(root.find_children("hand_r", "", true, false).size(), 1, "un seul hand_r")
	_seek(player, "attack", 0.0)
	await wait_frames(2)
	var rest_pos: Vector3 = hand.global_position
	_seek(player, "attack", GESTURE_T)
	await wait_frames(2)
	var moved: float = (hand.global_position - rest_pos).length()
	assert_true(moved > 0.5, "hand_r déplacé pendant attack (%.2f m)" % moved)
	assert_true(hand.global_position.z < rest_pos.z - 0.3, "la main part vers l'avant (−Z)")
	var bone_pos: Vector3 = sk.global_transform * _bone_global(sk, sk.find_bone("hand_r")).origin
	assert_true((hand.global_position - bone_pos).length() < 0.01, "hand_r colle à l'os")
	root.queue_free()


func test_loops_and_returns() -> void:
	var root: Node3D = _load("player")
	var player: AnimationPlayer = _player(root)
	for name: String in ["idle", "walk", "sprint"]:
		var anim: Animation = player.get_animation(name)
		assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "%s boucle (réglage d'import)" % name)
		_closed(anim, "player/" + name)
	for name: String in ["cast", "attack"]:
		var anim: Animation = player.get_animation(name)
		assert_eq(anim.loop_mode, Animation.LOOP_NONE, "%s joué une fois" % name)
		_closed(anim, "player/" + name)
	root.queue_free()


## death : le joueur finit couché, la tête presque au sol (le modèle debout a la tête à ~1,7 m).
func test_death_lies_down() -> void:
	var root: Node3D = _load("player")
	var player: AnimationPlayer = _player(root)
	var sk: Skeleton3D = _skeleton(root)
	var head: int = sk.find_bone("head")
	_seek(player, "idle", 0.0)
	var standing: float = (sk.global_transform * _bone_global(sk, head).origin).y
	_seek(player, "death", 0.75)
	var fallen: float = (sk.global_transform * _bone_global(sk, head).origin).y
	assert_true(standing > 1.4, "debout : tête à %.2f m" % standing)
	assert_true(fallen < 0.5, "mort : tête à %.2f m du sol" % fallen)
	root.queue_free()


func test_npc_idle_only() -> void:
	for npc: String in NPCS:
		var root: Node3D = _load(npc)
		var player: AnimationPlayer = _player(root)
		assert_null(root.get_script(), "racine sans script : %s" % npc)
		assert_not_null(root.get_node_or_null("Model"), "nœud Model : %s" % npc)
		assert_eq(Array(player.get_animation_list()), ["idle"], "idle seule : %s" % npc)
		var anim: Animation = player.get_animation("idle")
		assert_eq(anim.length, 1.0, "idle dure 1 s : %s" % npc)
		assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "idle boucle (réglage d'import) : %s" % npc)
		_closed(anim, npc + "/idle")
		root.queue_free()
