# Rôle : porte G1 — réplication réelle entre deux processus : ce lanceur héberge (Net.host, vrai monde), un
# client headless (tests/integration/mp_client.tscn) rejoint, marche, voit l'hôte et quitte. Vérifie que le
# joueur du client apparaît chez l'hôte, que sa position se réplique (OwnerSync), et qu'aucun des deux
# journaux ne contient d'erreur.
# Exécution : tests (ce processus = serveur hôte ; le client est un second processus Godot).
extends TestCase

# Profils et journal propres à ce processus : user:// est partagé par les worktrees qui testent en parallèle.
var _host_profile: String = "user://test_g1_mp_host_%d.cfg" % OS.get_process_id()
var _client_profile: String = "g1mpclient%d" % OS.get_process_id()   # → user://profile_g1mpclient<pid>.cfg chez le client
const CLIENT_SCENE := "res://tests/integration/mp_client.tscn"
const JOIN_TIMEOUT_S := 40.0
const MOVE_TIMEOUT_S := 20.0
const EXIT_TIMEOUT_S := 20.0
const MIN_MOVE_M := 3.0                                # 1,5 s de marche à 5 m/s ≈ 7,5 m

var _pid: int = -1
var _port: int = 0
var _client_log: String


func before_each() -> void:
	Net._profile_path = _host_profile
	Net._forget_profile()
	_client_log = ProjectSettings.globalize_path("user://test_g1_mp_client_%d.log" % OS.get_process_id())
	if FileAccess.file_exists(_client_log):
		DirAccess.remove_absolute(_client_log)


func after_each() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	if Net.is_active():
		Net.leave()
	Net._profile_path = Net.PROFILE_PATH
	Net._forget_profile()
	for path: String in [_host_profile, "user://profile_%s.cfg" % _client_profile, _client_log]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await wait_frames(2)


func _wait_until(cond: Callable, timeout_s: float) -> bool:
	var t := 0.0
	while not bool(cond.call()) and t < timeout_s:
		await wait_seconds(0.1)
		t += 0.1
	return bool(cond.call())


## Port UDP libre attribué par le système (liaison au port 0) : plusieurs worktrees testent en parallèle sur ce
## poste ; un port fixe déjà pris fait échouer ENet (« Couldn't create an ENet host »). 0 si aucun.
static func free_udp_port() -> int:
	var udp := PacketPeerUDP.new()
	if udp.bind(0, "*") != OK:
		return 0
	var port := udp.get_local_port()
	udp.close()
	return port


func test_host_and_client_replicate_player_position() -> void:
	_port = free_udp_port()
	assert_true(_port > 0, "port UDP libre trouvé")
	if _port <= 0:
		return
	assert_eq(Net.host(_port), OK, "hôte ouvert sur le port %d" % _port)
	var args := PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", _client_log,
		CLIENT_SCENE, "--", "--mp-port=%d" % _port, "--profile=%s" % _client_profile])
	_pid = OS.create_process(OS.get_executable_path(), args)
	assert_true(_pid > 0, "client lancé")
	var joined := await _wait_until(func() -> bool: return Game.get_players().size() >= 2, JOIN_TIMEOUT_S)
	assert_true(joined, "le joueur du client apparaît chez l'hôte")
	var client: Player = null
	for p: Player in Game.get_players():
		if p.peer_id != 1:
			client = p
	if client == null:
		return
	assert_false(client.is_local(), "joueur distant côté hôte")
	var spawn := client.global_position
	var moved := await _wait_until(func() -> bool:
		return is_instance_valid(client) and Vector2(client.global_position.x - spawn.x, client.global_position.z - spawn.z).length() >= MIN_MOVE_M,
		MOVE_TIMEOUT_S)
	assert_true(moved, "la marche du client se réplique chez l'hôte (OwnerSync)")
	var exited := await _wait_until(func() -> bool: return not OS.is_process_running(_pid), EXIT_TIMEOUT_S)
	assert_true(exited, "le client a fini son scénario")
	assert_true(await _wait_until(func() -> bool: return Game.get_players().size() == 1, 5.0), "départ du client répliqué")
	var text := FileAccess.get_file_as_string(_client_log)
	assert_true(text.contains("MP_CLIENT DONE"), "scénario client complet :\n%s" % _tail(text))
	assert_true(text.contains("MP_CLIENT HOST_SEEN"), "le client voit le joueur de l'hôte")
	for line in text.split("\n"):
		if line.contains("ERROR") or line.contains("SCRIPT ERROR"):
			fail("journal du client : %s" % line)


func _tail(text: String) -> String:
	var lines := text.split("\n")
	return "\n".join(lines.slice(maxi(0, lines.size() - 25)))
