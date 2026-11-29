# Rôle : tests de session (T1) — solo, hôte, départ, profil, registre des joueurs.
# Exécution : tests (pair hors-ligne, serveur).
extends "res://tests/net/net_test_base.gd"

const TEST_PORT := 24781


func test_start_solo_spawns_local_player() -> void:
	Net._set_profile_name("Testeur")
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
	assert_true(Net._set_profile_name("Alice"))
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
	assert_eq(Net._get_profile_name(), "Alice")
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
