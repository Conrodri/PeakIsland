# Rôle : TargetSelector.get_target_net_id() renvoie l'identifiant attribué par Game.spawn_entity (Game.net_id_of),
# seule source de l'identité réseau d'une entité — ARCHI §4.4, §11.1.
# Exécution : tests (pair hors-ligne, serveur ; session solo complète).
extends "res://tests/net/net_test_base.gd"

const MONSTER_SCENE := "res://systems/monsters/monster_base.tscn"


func test_spawned_monster_net_id_from_game() -> void:
	assert_eq(Net.start_solo(), OK)
	var m := Game.spawn_entity(MONSTER_SCENE, Transform3D(Basis(), Vector3(0, 0, -5))) as Monster
	assert_not_null(m)
	if m == null:
		return
	var id := Game.net_id_of(m)
	assert_eq(m.net_id, id, "Monster.net_id renseigné par net_setup = identifiant de Game")
	assert_true(id != 0, "identifiant attribué par spawn_entity")
	assert_true(Game.get_entity(id) == m)
	var selector := TargetSelector.new()
	add_child(selector)
	selector.select(m)
	assert_true(selector.get_target() == m)
	assert_eq(selector.get_target_net_id(), id, "vrai identifiant réseau, pas Monster.net_id")
	selector.clear()
	assert_eq(selector.get_target_net_id(), 0)
