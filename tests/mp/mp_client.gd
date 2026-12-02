# Rôle : T18 — rôle client du test à deux instances : rejoint le serveur local, puis exécute chaque étape demandée
# par le serveur (_cl_step de mp_autotest.gd) avec le pipeline réel du client (demandes _req_ du jeu, y compris
# falsifiées pour l'étape « forge ») et renvoie ce qu'il observe chez lui (copie du livre, PV répliqués, WorldState,
# animations et arme du joueur hôte).
# Exécution : client (processus lancé par tools/mp_test.ps1). Sortie : lignes « MP_CLIENT … » sur stdout ; code 0 si
# le serveur annonce un scénario réussi et que ce journal n'a aucune erreur.
extends "res://tests/mp/mp_role.gd"

const READY_TIMEOUT_S := 40.0
const HOST_SEEN_TIMEOUT_S := 15.0
const RESULT_TIMEOUT_S := 5.0
const SYNC_TIMEOUT_S := 5.0
const ATTACK_HOLD_S := 0.6
const QUIT_ACK_S := 0.5
const PROJECTILE_CARD := &"caillou"     # contenu réel (test)
const FAR_ORIGIN := Vector3(60.0, 1.6, 0.0)

var _quitting: bool = false


func run(root: Node) -> void:
	_root = root
	_register_homing_card(PROJECTILE_CARD)
	Net.session_ended.connect(_on_session_ended)
	var port := CmdLine.value("--mp-port=").to_int()
	var err := Net.join("127.0.0.1", port)
	if err != OK:
		push_error("mp_client : join 127.0.0.1:%d impossible (%s)" % [port, error_string(err)])
		_root.call(&"finish", 1, "JOIN_FAILED")
		return
	print("MP_CLIENT JOINING port=%d" % port)


func _on_session_ended(reason: String) -> void:
	if _quitting:
		return
	push_error("mp_client : session terminée avant la fin du scénario — %s" % reason)
	_root.call(&"finish", 1, "SESSION_LOST")


## Appelé par mp_autotest.gd à la réception de _cl_step ; renvoie le résultat par _req_step_done.
func on_step(step_id: int, step: String, args: Dictionary) -> void:
	var result: Dictionary = {}
	match step:
		"hello":
			result = await _hello()
		"walk":
			result = await _walk(float(args.get("s", 1.0)))
		"open_book":
			result = await _open_book()
		"throw":
			result = await _throw(int(args.get("target", 0)), int(args.get("count", 1)))
		"wait_monster":
			result = await _wait_monster(args)
		"forge":
			result = await _forge(args)
		"cards":
			result = await _cards(args.get("ids", []), args.get("min", []))
		"gather":
			result = await _gather(StringName(str(args.get("node", ""))))
		"equip":
			result = await _equip(StringName(str(args.get("card", ""))))
		"attack":
			result = await _attack()
		"push_monster":
			result = await _push_monster(int(args.get("target", 0)), float(args.get("s", 3.0)))
		"report":
			result = _root.call(&"seen_report")
			result["errors"] = _log().errors()
		"quit":
			_quitting = true
			_root.rpc_id(1, &"_req_step_done", step_id, {})
			await _wait(QUIT_ACK_S)   # la réponse doit partir avant la déconnexion (Net.leave la couperait)
			var errors: Array[String] = _log().errors()
			var ok := bool(args.get("pass", false)) and errors.is_empty()
			_root.call(&"finish", 0 if ok else 1, "DONE" if ok else "FAIL (serveur pass=%s, %d erreur(s))" % [args.get("pass"), errors.size()])
			return
		_:
			push_error("mp_client : étape inconnue « %s »" % step)
			result = {"error": "unknown_step"}
	print("MP_CLIENT STEP %d %s → %s" % [step_id, step, result])
	_root.rpc_id(1, &"_req_step_done", step_id, result)


# --- Étapes ---------------------------------------------------------------------------------------------

func _hello() -> Dictionary:
	var local_ok := await _until(func() -> bool:
		var p := Game.get_local_player()
		return p != null and p.is_on_floor(), READY_TIMEOUT_S)
	var host_seen := await _until(func() -> bool: return Game.get_player(1) != null, HOST_SEEN_TIMEOUT_S)
	var host := Game.get_player(1)
	return {"peer": Net.local_id(), "local_ok": local_ok, "host_seen": host_seen,
			"host_remote": host != null and not host.is_local()}


func _walk(s: float) -> Dictionary:
	var me := Game.get_local_player()
	var start := me.global_position
	Input.action_press(&"move_forward")
	await _wait(s)
	Input.action_release(&"move_forward")
	await _wait(0.4)
	return {"moved": Vector2(me.global_position.x - start.x, me.global_position.z - start.z).length()}


func _open_book() -> Dictionary:
	var me := Game.get_local_player()
	me.book.request_set_open(true)
	var open := await _until(func() -> bool: return me.book.is_open, SYNC_TIMEOUT_S)
	return {"open": open}


## Caillou en VISÉE LIBRE : le réticule du client est posé sur le centre du corps du monstre (sa copie répliquée) et
## c'est ce rayon caméra qui part dans la demande ; la cible est aussi jointe (comme une sélection Tab) : le serveur doit
## l'ignorer pour une carte en visée libre.
func _throw(target: int, count: int) -> Dictionary:
	var me := Game.get_local_player()
	var results: Array[Dictionary] = []
	var m := Game.get_entity(target) as Monster
	for i in count:
		var uid := me.book.uid_for_card(PROJECTILE_CARD)
		var aim := me.get_aim()
		if m != null:
			aim = await _aim_reticle(me, m.get_aim_point())
		results.append(await _use(uid, aim["origin"], aim["dir"], target))
	return {"results": results, "count_after": me.book.count_of(PROJECTILE_CARD)}


## Attend que la copie locale du monstre atteigne les PV voulus (hp_max, max_hp_min facultatifs).
func _wait_monster(args: Dictionary) -> Dictionary:
	var nid := int(args.get("target", 0))
	var ok := await _until(func() -> bool:
		var m := Game.get_entity(nid) as Monster
		if m == null:
			return false
		if args.has("hp_max") and m.health.hp > float(args["hp_max"]):
			return false
		if args.has("max_hp_min") and m.health.max_hp < float(args["max_hp_min"]):
			return false
		return true, SYNC_TIMEOUT_S)
	var mon := Game.get_entity(nid) as Monster
	if mon == null:
		return {"found": false}
	return {"found": true, "reached": ok, "hp": mon.health.hp, "max_hp": mon.health.max_hp}


## Demandes falsifiées envoyées par les RPC réels du jeu : chacune doit être refusée par le serveur.
func _forge(args: Dictionary) -> Dictionary:
	var me := Game.get_local_player()
	var host := Game.get_player(1)
	var uid := me.book.uid_for_card(PROJECTILE_CARD)
	var aim := me.get_aim()
	var origin: Vector3 = aim["origin"]
	var dir: Vector3 = aim["dir"]
	await _until(func() -> bool: return me.book.has_card(HOMING_CARD), SYNC_TIMEOUT_S)
	var homing_uid := me.book.uid_for_card(HOMING_CARD)
	var before := me.book.count_of(PROJECTILE_CARD)
	var homing_before := me.book.count_of(HOMING_CARD)
	var out := {"count_before": before, "homing_before": homing_before}
	out["not_owned"] = (await _use(int(args["not_owned_uid"]), origin, dir, 0))["reason"]
	# Cible jointe : seule une carte autoguidée la suit, donc seule elle la fait valider (existence, portée, vue).
	out["fake_target"] = (await _use(homing_uid, origin, dir, int(args["fake_target"])))["reason"]
	out["far_target"] = (await _use(homing_uid, origin, dir, int(args["far_target"])))["reason"]
	out["far_origin"] = (await _use(uid, me.global_position + FAR_ORIGIN, dir, 0))["reason"]
	out["nan_dir"] = (await _use(uid, origin, Vector3(NAN, 0.0, -1.0), 0))["reason"]
	out["zero_dir"] = (await _use(homing_uid, origin, Vector3.ZERO, int(args["far_target"])))["reason"]
	# Au nom de l'hôte : le livre et la mêlée de son joueur, appelés depuis ce client (aucune réponse attendue).
	if host != null:
		host.book._req_use.rpc_id(1, 1, host.global_position + Vector3.UP, dir, 0)
		host.melee._req_attack.rpc_id(1, dir, 0)
	await _wait(0.5)
	out["count_after"] = me.book.count_of(PROJECTILE_CARD)
	out["homing_after"] = me.book.count_of(HOMING_CARD)
	return out


## Quantités de cartes dans la copie locale du livre ; attend au plus SYNC_TIMEOUT_S les minimums donnés.
func _cards(ids: Array, mins: Array) -> Dictionary:
	var me := Game.get_local_player()
	await _until(func() -> bool:
		for i in ids.size():
			if i < mins.size() and me.book.count_of(StringName(str(ids[i]))) < int(mins[i]):
				return false
		return true, SYNC_TIMEOUT_S)
	var counts := {}
	for id: Variant in ids:
		counts[str(id)] = me.book.count_of(StringName(str(id)))
	return {"counts": counts}


## Demande de récolte (RPC réel de l'Interactor) puis attente de l'épuisement vu par ce client.
func _gather(node_id: StringName) -> Dictionary:
	var me := Game.get_local_player()
	var node := WorldState.find(node_id) as GatherNode
	if node == null:
		push_error("mp_client : point de récolte « %s » inconnu chez le client" % node_id)
		return {"found": false}
	await _until(func() -> bool: return me.global_position.distance_to(node.global_position) <= node.max_distance, SYNC_TIMEOUT_S)
	me.interactor._req_interact.rpc_id(1, node_id)
	var exhausted := await _until(func() -> bool: return node.is_exhausted(), SYNC_TIMEOUT_S)
	var hidden := true
	for c: Node in node.get_children():
		if c is Node3D and (c as Node3D).visible:
			hidden = false
	return {"found": true, "exhausted": exhausted, "visual_hidden": hidden, "state": WorldState.get_state(node_id, -1.0)}


func _equip(card: StringName) -> Dictionary:
	var me := Game.get_local_player()
	await _until(func() -> bool: return me.book.has_card(card), SYNC_TIMEOUT_S)
	var aim := me.get_aim()
	var r := await _use(me.book.uid_for_card(card), aim["origin"], aim["dir"], 0)
	var equipped := await _until(func() -> bool: return me.equipment.weapon_card_id == card, SYNC_TIMEOUT_S)
	return {"ok": bool(r["ok"]) and equipped, "reason": r["reason"], "weapon": String(me.equipment.weapon_card_id)}


func _attack() -> Dictionary:
	var me := Game.get_local_player()
	me.melee.request_attack(-me.global_basis.z, 0)
	await _wait(ATTACK_HOLD_S)
	return {}


## Marche vers le monstre (corps répliqué) pendant s secondes en gardant le cap sur lui ; mesure les distances
## horizontales à lui (le joueur est bloqué par son corps, côté client).
func _push_monster(nid: int, s: float) -> Dictionary:
	var me := Game.get_local_player()
	var m := Game.get_entity(nid) as Monster
	if m == null:
		return {"found": false}
	var start := me.global_position
	var min_d := INF
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	Input.action_press(&"move_forward")
	while Time.get_ticks_msec() < end:
		var to := m.global_position - me.global_position
		me.camera_rig.yaw = atan2(-to.x, -to.z)
		await get_tree().process_frame
		min_d = minf(min_d, Vector2(to.x, to.z).length())
	Input.action_release(&"move_forward")
	await _wait(0.3)
	var final_to := m.global_position - me.global_position
	return {"found": true, "moved": Vector2(me.global_position.x - start.x, me.global_position.z - start.z).length(),
			"min_d": min_d, "final_d": Vector2(final_to.x, final_to.z).length()}


# --- Outils ---------------------------------------------------------------------------------------------

## Demande d'usage (Book.request_use = RPC _req_use réel) et attente de la réponse du serveur.
func _use(uid: int, origin: Vector3, dir: Vector3, target: int) -> Dictionary:
	var me := Game.get_local_player()
	var got: Array[Dictionary] = []
	var cb := func(u: int, ok: bool, reason: StringName) -> void:
		if u == uid:
			got.append({"ok": ok, "reason": String(reason)})
	me.book.use_result.connect(cb)
	me.book.request_use(uid, origin, dir, target)
	var answered := await _until(func() -> bool: return not got.is_empty(), RESULT_TIMEOUT_S)
	me.book.use_result.disconnect(cb)
	if not answered:
		push_error("mp_client : aucune réponse du serveur à l'usage de l'uid %d" % uid)
		return {"ok": false, "reason": "<aucune réponse>"}
	return got[0]


