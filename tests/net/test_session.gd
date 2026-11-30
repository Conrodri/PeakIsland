# Rôle : tests de session (T1) — solo, hôte, départ, profil, registre des joueurs.
# Exécution : tests (pair hors-ligne, serveur).
extends "res://tests/net/net_test_base.gd"

const TEST_PORT := 24781


func test_start_solo_spawns_local_player() -> void:
	Net.set_player_name("Testeur")
	assert_eq(Net.start_solo(), OK)
	assert_eq(str(started), "[true]", "session_started(true) émis une fois")
	assert_true(Net.is_active())
	assert_true(Net.is_server())
	assert_false(Net.is_dedicated())
	assert_eq(Net.local_id(), 1)
	var world := Game.get_world()
	assert_not_null(world)
	assert_eq(world.get_path(), NodePath("/root/World"))
	var node := world.get_node_or_null("Players/1")
	assert_true(node is Player, "World/Players/1 est un Player")
	var player := Game.get_local_player()
	assert_not_null(player)
	assert_true(player == node)
	assert_eq(player.peer_id, 1)
	assert_true(Game.get_player(1) == player)
	assert_eq(Game.get_players().size(), 1)
	assert_eq(str(spawned), "[1]")
	assert_eq(str(local_ready), "[1]")
	var info := Net.get_peer_info(1)
	assert_eq(info.get("name", ""), "Testeur")
	assert_eq(String(info.get("token", "")).length(), 32)


func test_spawn_sets_last_town_to_spawn_site() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_eq(Game.get_local_player().last_town, TOWN)


func test_second_start_is_refused() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_eq(Net.start_solo(), ERR_ALREADY_IN_USE)
	assert_eq(Net.host(TEST_PORT), ERR_ALREADY_IN_USE)
	assert_eq(Game.get_players().size(), 1)


func test_leave_cleans_everything() -> void:
	assert_eq(Net.start_solo(), OK)
	var world := Game.get_world()
	Net.leave()
	assert_false(Net.is_active())
	assert_eq(ended.size(), 1, "session_ended émis une fois")
	assert_eq(ended[0], "")
	assert_eq(str(despawned), "[1]")
	assert_null(Game.get_world())
	assert_false(world.is_inside_tree(), "monde retiré de l'arbre")
	assert_null(get_tree().root.get_node_or_null("World"))
	assert_null(Game.get_local_player())
	assert_null(Game.get_player(1))
	assert_eq(Game.get_players().size(), 0)
	assert_true(multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "pair hors-ligne rétabli")
	assert_true(Net.is_server())
	assert_eq(Net.local_id(), 1)
	assert_eq(Net.get_peer_info(1), {})
	await wait_frames(1)
	assert_false(is_instance_valid(world), "monde libéré")
	# Une nouvelle session repart de zéro.
	assert_eq(Net.start_solo(), OK)
	assert_not_null(Game.get_local_player())


func test_leave_without_session_is_noop() -> void:
	Net.leave()
	assert_eq(ended.size(), 0)


func test_host_spawns_local_player_then_leave() -> void:
	assert_eq(Net.host(TEST_PORT), OK)
	assert_true(multiplayer.multiplayer_peer is ENetMultiplayerPeer)
	assert_true(Net.is_server())
	assert_eq(Net.local_id(), 1)
	assert_eq(str(started), "[true]")
	assert_not_null(Game.get_local_player())
	Net.leave()
	assert_true(multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	assert_null(Game.get_world())
	assert_eq(str(despawned), "[1]")


func test_join_rejects_bad_parameters() -> void:
	assert_eq(Net.join("  ", Net.DEFAULT_PORT), ERR_INVALID_PARAMETER)
	assert_eq(Net.join("127.0.0.1", 0), ERR_INVALID_PARAMETER)
	assert_false(Net.is_active())
	assert_null(Game.get_world())


func test_profile_token_created_once() -> void:
	assert_true(Net.set_player_name("Alice"))
	var token := String(Net.get_peer_info(1).get("token", ""))   # hors session : {} attendu
	assert_eq(token, "")
	assert_true(FileAccess.file_exists(TEST_PROFILE))
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TEST_PROFILE), OK)
	var saved := String(cfg.get_value("profile", "token", ""))
	assert_eq(saved.length(), 32)
	assert_eq(String(cfg.get_value("profile", "name", "")), "Alice")
	# Relecture depuis le disque : même jeton.
	Net._forget_profile()
	assert_eq(Net.get_player_name(), "Alice")
	assert_eq(Net.start_solo(), OK)
	assert_eq(Net.get_peer_info(1)["token"], saved)


func test_server_validates_hello() -> void:
	assert_eq(Net.start_solo(), OK)
	# Le pair 1 est déjà présenté : une seconde présentation est ignorée (avertissement, aucun nouveau joueur).
	Net._req_hello("Autre", "0123456789abcdef0123456789abcdef")
	assert_eq(Game.get_players().size(), 1)
	assert_eq(spawned.size(), 1)
	assert_eq(Net._clean_name("  \tAl\u0001ice  ", 5), "Alice")
	assert_eq(Net._clean_name("   ", 5), "Joueur 5")
	assert_eq(Net._clean_name("x".repeat(60), 5).length(), Net.MAX_NAME_LENGTH)
	assert_false(Net._valid_token("zz"))
	assert_false(Net._valid_token("g123456789abcdef0123456789abcdef"))
	assert_true(Net._valid_token("0123456789abcdef0123456789ABCDEF"))


const TOK_A := "0123456789abcdef0123456789abcdef"
const TOK_B := "fedcba9876543210fedcba9876543210"


## Pairs fictifs : les abonnés de peer_joined (Game, WorldState…) enverraient des RPC à un pair inexistant ;
## on les détache le temps de l'appel.
func _register_isolated(peer_id: int, player_name: String, token: String) -> String:
	var saved: Array[Callable] = []
	for c: Dictionary in Net.peer_joined.get_connections():
		var cb: Callable = c["callable"]
		if cb.get_object() != self:
			saved.append(cb)
			Net.peer_joined.disconnect(cb)
	var result := Net._register_peer(peer_id, player_name, token)
	for restore: Callable in saved:
		Net.peer_joined.connect(restore)
	return result


func test_register_peer_before_session_is_refused() -> void:
	var joined: Array[int] = []
	var cb := func(id: int, _i: Dictionary) -> void: joined.append(id)
	Net.peer_joined.connect(cb)
	assert_eq(Net._register_peer(7, "Zoe", TOK_A), "")
	Net.peer_joined.disconnect(cb)
	assert_eq(joined.size(), 0, "aucun pair enregistré hors session")
	assert_eq(Net.get_peer_info(7), {})


func test_register_peer_empty_name_gets_default() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_eq(_register_isolated(7, "   ", TOK_A), "")
	assert_eq(Net.get_peer_info(7)["name"], "Joueur 7")


func test_register_peer_invalid_token_refused() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_true(_register_isolated(7, "Zoe", "pas-un-jeton") != "")
	assert_true(_register_isolated(8, "Zoe", "") != "")
	assert_eq(Net.get_peer_info(7), {})
	assert_eq(Net.get_peer_info(8), {})


func test_register_peer_same_token_refused() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_eq(_register_isolated(7, "Zoe", TOK_A), "")
	assert_true(_register_isolated(8, "Usurpateur", TOK_A) != "", "même jeton : refusé")
	assert_true(_register_isolated(9, "Usurpateur", TOK_A.to_upper()) != "", "même jeton, autre casse : refusé")
	assert_eq(Net.get_peer_info(7)["name"], "Zoe")
	assert_eq(Net.get_peer_info(8), {})
	assert_eq(Net.get_peer_info(9), {})
	assert_eq(_register_isolated(10, "Autre", TOK_B), "", "jeton différent : accepté")


func test_world_state_cleared_between_sessions() -> void:
	assert_eq(Net.start_solo(), OK)
	WorldState.set_state(&"Ble/1", {"cut": true})
	assert_true(WorldState.get_state(&"Ble/1") != null)
	Net.leave()
	assert_null(WorldState.get_state(&"Ble/1"), "vidé à la fermeture")
	WorldState.from_dict({"Ble/2": 1})   # état résiduel simulé avant ré-hébergement
	assert_eq(Net.start_solo(), OK)
	assert_null(WorldState.get_state(&"Ble/2"), "vidé à l'ouverture")
