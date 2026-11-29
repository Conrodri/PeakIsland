# Rôle : base commune des tests de T12 (monstres) — session solo sur le monde de test, joueur 1 figé, aides pour
# faire apparaître des monstres réels (Game.spawn_entity), ajouter un second joueur, porter des coups.
# Exécution : tests (pair hors-ligne, serveur). Pas de méthode test_* ici : le lanceur ne collecte que test_*.gd.
extends "res://tests/net/net_test_base.gd"

const PLAYER_SCENE := "res://systems/player/player.tscn"
const FAR_M := 200.0          # distance qui rend l'IA inactive (> 80 m)

var player: Player


func before_each() -> void:
	super.before_each()
	assert_eq(Net.start_solo(), OK)
	player = Game.get_player(1)
	assert_not_null(player, "joueur 1 présent")
	player.set_physics_process(false)   # le joueur reste où le test le met


## Point au sol (terrain réel du monde de test).
func ground(x: float, z: float) -> Vector3:
	return Game.get_world().snap_to_ground(Vector3(x, 0.0, z))


func place(p: Player, x: float, z: float) -> void:
	p.global_position = ground(x, z)


func spawn_monster(monster_id: StringName, x: float, z: float) -> Monster:
	var def := Db.monster(monster_id)
	assert_not_null(def, "MonsterDef réel « %s »" % monster_id)
	var m := Game.spawn_entity(def.scene_path, Transform3D(Basis(), ground(x, z)), {"monster_id": monster_id}) as Monster
	assert_not_null(m, "monstre « %s » créé" % monster_id)
	return m


func add_player(peer: int) -> Player:
	var p := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	p.name = str(peer)
	# Pair d'essai connu du serveur, comme après _req_hello (la sauvegarde de fin de session lit son jeton).
	Net._peers[peer] = {"name": "essai%d" % peer, "token": "t12peer%d" % peer}
	Game.get_world().get_node("Players").add_child(p)
	Game._register_player(p)
	p.set_physics_process(false)
	return p


func make_info(amount: float, tags: Array[StringName], peer: int) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = amount
	info.tags = tags
	info.source_peer = peer
	return info


## Coup sur la Hurtbox de zone body ; renvoie les dégâts appliqués.
func hit_body(m: Monster, amount: float, tags: Array[StringName], peer: int) -> float:
	return m.get_body_hurtbox().receive_hit(make_info(amount, tags, peer))


## Coup sur une Hurtbox nommée (ex. « Eye »).
func hit_node(m: Monster, node_name: String, amount: float, tags: Array[StringName], peer: int) -> float:
	var hb := m.get_node(node_name) as Hurtbox
	assert_not_null(hb, "Hurtbox %s" % node_name)
	return hb.receive_hit(make_info(amount, tags, peer))


func killed_events() -> Array[Dictionary]:
	return events_named(&"monster_killed")
