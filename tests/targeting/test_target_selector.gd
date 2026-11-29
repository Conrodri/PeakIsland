# Rôle : tests du TargetSelector avec des monstres d'essai (nœuds portant le contrat de Monster) — ARCHI §11.1.
extends TestCase

class FakeHealth extends Health:
	var dead: bool = false

	func is_dead() -> bool:
		return dead


class FakeMonster extends Monster:
	func get_aim_point() -> Vector3:
		return global_position + Vector3(0.0, 1.0, 0.0)


var _cam: Camera3D
var _selector: TargetSelector
var _next_id: int = 1


func before_each() -> void:
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.make_current()                         # à l'origine, regarde vers −Z
	_selector = TargetSelector.new()
	add_child(_selector)


func _monster(pos: Vector3, aimed_at_me: bool = false) -> FakeMonster:
	var m := FakeMonster.new()
	var h := FakeHealth.new()
	h.name = "Health"
	m.add_child(h)
	m.set_meta(Game.NET_ID_META, _next_id)   # identifiant que Game.spawn_entity aurait attribué (Game.net_id_of)
	_next_id += 1
	m.target_peer = Net.local_id() if aimed_at_me else 0
	add_child(m)
	m.global_position = pos - Vector3(0.0, 1.0, 0.0)   # aim point = pos
	return m


func test_tab_picks_monster_aiming_at_me_then_nearest() -> void:
	var near := _monster(Vector3(0.0, 1.0, -5.0))
	var far_aggro := _monster(Vector3(0.0, 1.0, -20.0), true)
	var mid := _monster(Vector3(0.0, 1.0, -10.0))
	_selector.select_next()
	assert_eq(_selector.get_target(), far_aggro, "le monstre qui vise le joueur d'abord")
	_selector.select_next()
	assert_eq(_selector.get_target(), near, "puis le plus proche")
	_selector.select_next()
	assert_eq(_selector.get_target(), mid)
	_selector.select_next()
	assert_eq(_selector.get_target(), far_aggro, "boucle")


func test_shift_tab_goes_backwards() -> void:
	var a := _monster(Vector3(0.0, 1.0, -5.0))
	var b := _monster(Vector3(0.0, 1.0, -10.0))
	var c := _monster(Vector3(0.0, 1.0, -15.0))
	_selector.select(a)
	_selector.select_next(-1)
	assert_eq(_selector.get_target(), c, "retour arrière depuis le premier = dernier")
	_selector.select_next(-1)
	assert_eq(_selector.get_target(), b)
	_selector.clear()
	_selector.select_next(-1)
	assert_eq(_selector.get_target(), c, "sans cible, Maj+Tab prend le dernier")


func test_out_of_cone_and_out_of_range_ignored() -> void:
	var ok := _monster(Vector3(0.0, 1.0, -8.0))
	_monster(Vector3(0.0, 1.0, 8.0))               # derrière
	_monster(Vector3(0.0, 1.0, -31.0))             # trop loin
	_monster(Vector3(-20.0, 1.0, -5.0))            # hors du cône (≈ 76° > 60°)
	var list := _selector.get_candidates()
	assert_eq(list.size(), 1)
	assert_eq(list[0], ok)


func test_dead_monster_not_candidate() -> void:
	var m := _monster(Vector3(0.0, 1.0, -5.0))
	(m.health as FakeHealth).dead = true
	assert_eq(_selector.get_candidates().size(), 0)
	_selector.select_next()
	assert_null(_selector.get_target())


func test_target_death_emits_null() -> void:
	var m := _monster(Vector3(0.0, 1.0, -5.0))
	_selector.select(m)
	var got: Array = []
	_selector.target_changed.connect(func(t: Monster) -> void: got.append(t))
	var relayed: Array = []
	Events.target_changed.connect(func(t: Node3D) -> void: relayed.append(t))
	m.health.died.emit(DamageInfo.new())
	assert_eq(got.size(), 1)
	assert_null(got[0])
	assert_eq(relayed.size(), 1)
	assert_null(_selector.get_target())


func test_target_removed_emits_null() -> void:
	var m := _monster(Vector3(0.0, 1.0, -5.0))
	_selector.select(m)
	var got: Array = []
	_selector.target_changed.connect(func(t: Monster) -> void: got.append(t))
	m.free()
	assert_eq(got.size(), 1)
	assert_null(got[0])
	assert_eq(_selector.get_target_net_id(), 0)


func test_clear_resets_net_id() -> void:
	var m := _monster(Vector3(0.0, 1.0, -5.0))
	_selector.select(m)
	var id := int(m.get_meta(Game.NET_ID_META))
	assert_true(id != 0)
	assert_eq(_selector.get_target_net_id(), id)
	_selector.clear()
	assert_eq(_selector.get_target_net_id(), 0)
	assert_null(_selector.get_target())


func test_target_lost_beyond_one_and_half_range() -> void:
	var m := _monster(Vector3(0.0, 1.0, -10.0))
	_selector.select(m)
	m.global_position = Vector3(0.0, 0.0, -44.0)   # < 45 m : gardée
	_selector._process(0.0)
	assert_eq(_selector.get_target(), m)
	m.global_position = Vector3(0.0, 0.0, -46.0)
	_selector._process(0.0)
	assert_null(_selector.get_target())


func test_ring_follows_target() -> void:
	var m := _monster(Vector3(0.0, 1.0, -5.0))
	_selector.select(m)
	assert_not_null(m.get_node_or_null(NodePath(String(TargetSelector.RING_NAME))))
	_selector.clear()
	await wait_frames(2)
	assert_null(m.get_node_or_null(NodePath(String(TargetSelector.RING_NAME))))
