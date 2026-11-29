# Rôle : client headless lancé par tests/integration/test_multiplayer.gd (porte G1) — rejoint l'hôte local,
# attend son joueur, le fait marcher 1,5 s vers l'avant, vérifie qu'il voit le joueur de l'hôte, puis quitte.
# Arguments utilisateur : --mp-port=<n> (et --profile=<nom> pour un profil distinct de l'hôte).
# Exécution : client (processus séparé). Résultats sur la sortie standard, préfixe « MP_CLIENT ».
extends Node

const READY_TIMEOUT_S := 30.0
const WALK_S := 1.5
const HOST_SEEN_TIMEOUT_S := 10.0


func _ready() -> void:
	# Sauvegardes propres à ce processus (user:// partagé par les instances et les worktrees) ; un client
	# n'écrit rien, mais aucune instance ne doit pouvoir toucher les sauvegardes d'une autre.
	Save.save_dir = "user://test_saves_mpclient_%d" % OS.get_process_id()
	_run.call_deferred()


func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""


func _finish(code: int, text: String) -> void:
	print("MP_CLIENT %s" % text)
	if Net.is_active():
		Net.leave()
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(code)


func _run() -> void:
	var port := _arg("--mp-port=").to_int()
	var err := Net.join("127.0.0.1", port)
	if err != OK:
		push_error("mp_client : join impossible (%s)" % error_string(err))
		await _finish(1, "JOIN_FAILED")
		return
	var waited := 0.0
	var me: Player = null
	while waited < READY_TIMEOUT_S:
		me = Game.get_local_player()
		if me != null and me.is_on_floor():
			break
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	if me == null or not me.is_on_floor():
		push_error("mp_client : joueur local absent ou jamais au sol après %.0f s" % READY_TIMEOUT_S)
		await _finish(1, "NO_LOCAL_PLAYER")
		return
	print("MP_CLIENT READY peer=%d pos=%s" % [me.peer_id, me.global_position])
	var start := me.global_position
	Input.action_press(&"move_forward")
	await get_tree().create_timer(WALK_S).timeout
	Input.action_release(&"move_forward")
	await get_tree().create_timer(0.3).timeout
	print("MP_CLIENT MOVED %.2f m pos=%s" % [Vector2(me.global_position.x - start.x, me.global_position.z - start.z).length(), me.global_position])
	waited = 0.0
	var host: Player = null
	while waited < HOST_SEEN_TIMEOUT_S:
		host = Game.get_player(1)
		if host != null:
			break
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	if host == null:
		push_error("mp_client : joueur de l'hôte jamais répliqué")
		await _finish(1, "HOST_NOT_SEEN")
		return
	print("MP_CLIENT HOST_SEEN pos=%s" % host.global_position)
	# Laisse le temps à l'hôte de constater la position finale avant de partir.
	await get_tree().create_timer(2.0).timeout
	await _finish(0, "DONE")
