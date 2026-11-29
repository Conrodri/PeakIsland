# Rôle : tests de Game.spawn_entity / get_entity / net_id_of / despawn_entity (T1, G1) — net_setup avant _ready, net_id unique.
# Exécution : tests (pair hors-ligne, serveur).
extends "res://tests/net/net_test_base.gd"


func test_spawn_entity_calls_net_setup_before_ready() -> void:
	assert_eq(Net.start_solo(), OK)
	var xform := Transform3D(Basis(), Vector3(1, 2, 3))
	var node := Game.spawn_entity(FAKE_ENTITY, xform, {"hp": 5, "tags": [&"a"]})
	assert_not_null(node)
	assert_true(node.get_parent() == Game.get_world().get_node("Entities"), "sous World/Entities")
	assert_eq(node.get("setup_calls"), 1)
	assert_true(node.get("setup_before_ready"), "net_setup appelé avant _ready")
	assert_true(node.get("ready_done"))
	var params: Dictionary = node.get("setup_params")
	assert_eq(params.get("hp"), 5)
	assert_eq(params.get("tags"), [&"a"])
	assert_true(int(params.get("net_id", 0)) != 0, "net_id non nul")
	assert_eq((node as Node3D).position, Vector3(1, 2, 3))


func test_net_ids_unique_and_findable() -> void:
	assert_eq(Net.start_solo(), OK)
	var caller_params := {"hp": 1}
	var a := Game.spawn_entity(FAKE_ENTITY, Transform3D.IDENTITY, caller_params)
	var b := Game.spawn_entity(FAKE_ENTITY, Transform3D.IDENTITY, caller_params)
	assert_false(caller_params.has("net_id"), "le dictionnaire de l'appelant n'est pas modifié")
	var id_a: int = (a.get("setup_params") as Dictionary)["net_id"]
	var id_b: int = (b.get("setup_params") as Dictionary)["net_id"]
	assert_true(id_a != 0 and id_b != 0, "net_id non nuls")
	assert_true(id_a != id_b, "net_id distincts")
	assert_true(Game.get_entity(id_a) == a)
	assert_true(Game.get_entity(id_b) == b)
	assert_true(a.name != b.name, "noms de nœuds distincts")
	Game.despawn_entity(a)
	assert_null(Game.get_entity(id_a), "null juste après despawn_entity")
	assert_true(Game.get_entity(id_b) == b)
	await wait_frames(1)
	assert_false(is_instance_valid(a), "nœud libéré")
	assert_null(Game.get_entity(id_a))
	assert_null(Game.get_entity(0))
	assert_null(Game.get_entity(9999))


func test_net_id_of() -> void:
	assert_eq(Net.start_solo(), OK)
	var a := Game.spawn_entity(FAKE_ENTITY, Transform3D.IDENTITY)
	var id_a: int = (a.get("setup_params") as Dictionary)["net_id"]
	assert_eq(Game.net_id_of(a), id_a, "entité créée par spawn_entity : son net_id")
	var stray := Node3D.new()
	add_child(stray)
	assert_eq(Game.net_id_of(stray), 0, "nœud quelconque : 0, sans erreur")
	assert_eq(Game.net_id_of(null), 0, "null : 0, sans erreur")


func test_entities_cleared_on_leave() -> void:
	assert_eq(Net.start_solo(), OK)
	var a := Game.spawn_entity(FAKE_ENTITY, Transform3D.IDENTITY)
	var id_a: int = (a.get("setup_params") as Dictionary)["net_id"]
	Net.leave()
	assert_null(Game.get_entity(id_a))


func test_spawn_entity_rejects_bad_calls() -> void:
	begin_expect_errors()
	assert_null(Game.spawn_entity(FAKE_ENTITY, Transform3D.IDENTITY), "sans monde")
	end_expect_errors(1)
	assert_eq(Net.start_solo(), OK)
	var obj := Node3D.new()
	var stray := Node.new()
	begin_expect_errors()
	assert_null(Game.spawn_entity(FAKE_ENTITY, Transform3D.IDENTITY, {"obj": obj}), "objet refusé")
	assert_null(Game.spawn_entity("res://tests/net/introuvable.tscn", Transform3D.IDENTITY), "scène absente")
	Game.despawn_entity(stray)
	end_expect_errors(3)
	obj.free()
	stray.free()
	assert_eq(Game.get_world().get_node("Entities").get_child_count(), 1, "seul le Spawner reste")
