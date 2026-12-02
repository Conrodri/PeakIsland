# Rôle : T18 — rôle serveur du test à deux instances : héberge (Net.host, monde réel, joueur hôte), conduit le
# scénario, demande au client ses étapes (RPC de pilotage de mp_autotest.gd), vérifie tout côté serveur et sort en 0
# si chaque contrôle passe. Contrôles : connexion et apparition croisée ; usage de carte validé (caillou en VISÉE LIBRE :
# réticule du client posé sur le monstre, rayon caméra envoyé par le client, cible jointe ignorée ; il touche, PV
# répliqués) ; mise à l'échelle des PV quand le second joueur s'engage ; demandes falsifiées refusées et journalisées
# (carte non possédée, target_net_id inconnu ou hors de portée pour une carte AUTOGUIDÉE de test, origine de visée
# lointaine, direction NaN ou nulle, demande au nom d'un autre joueur) ; butin personnel des deux joueurs ; WorldState partagé (point de récolte épuisé vu par les
# deux) ; animations distantes (walk, cast, attack) et arme tenue, dans les deux sens.
# Exécution : serveur hôte (processus lancé par tools/mp_test.ps1). Sortie : lignes « MP_SERVER … » sur stdout.
extends "res://tests/mp/mp_role.gd"

const JOIN_TIMEOUT_S := 60.0
const STEP_TIMEOUT_S := 30.0
const READY_TIMEOUT_S := 40.0
const WALK_S := 1.2
const THROW_GAP_S := 0.75               # > recharge du caillou (0,6 s)
const HIT_TIMEOUT_S := 5.0
const MONSTER_DIST_M := 7.0
const FAR_TARGET_M := 60.0              # au-delà de la portée du caillou (30 m)
const KILL_MAX_ROUNDS := 20
const REGROUP_SIDE_M := 1.5
const FAKE_TARGET_NET_ID := 987654
const NOT_OWNED_UID := 999999
const EPS := 0.01
const CONTACT_SPOT_M := 6.0             # distance de départ monstre ↔ client (phase de contact)
const CONTACT_MARGIN_M := 0.15          # tolérance sur la distance de contact (lissage du joueur distant, pas physiques)
const CHASE_TIMEOUT_S := 12.0
const CHASE_AFTER_HIT_S := 0.6          # on continue de mesurer après le premier coup
const PUSH_S := 3.0                     # le client marche vers le monstre immobile pendant ce temps
const FAR_HOST_M := 30.0                # l'hôte s'éloigne : le monstre ne vise que le client
# Contenu réel utilisé par le scénario (tests : identifiants autorisés).
const MONSTER_ID := &"loup"
const PROJECTILE_CARD := &"caillou"
const WEAPON_CARD := &"hache"
const CURRENCY_CARD := &"jenny"

var _client_peer: int = 0
var _next_step: int = 0
var _results: Dictionary = {}           # step_id → résultat du client
var _checks: Array[Dictionary] = []     # {"name", "ok", "detail"}
var _killed_events: Array[Dictionary] = []
var _host: Player
var _client: Player


func run(root: Node) -> void:
	_root = root
	_register_homing_card(PROJECTILE_CARD)
	Events.game_event.connect(_on_game_event)
	var code := await _scenario()
	_report()
	var failed := _checks.filter(func(c: Dictionary) -> bool: return not c["ok"]).size()
	if code == 0 and failed > 0:
		code = 1
	_root.call(&"finish", code, "PASS %d/%d" % [_checks.size(), _checks.size()] if code == 0
			else "FAIL %d/%d contrôle(s) en échec" % [failed, _checks.size()])


## Appelé par mp_autotest.gd à la réception de _req_step_done.
func on_step_done(sender: int, step_id: int, result: Dictionary) -> void:
	if sender != _client_peer:
		push_warning("mp_server : résultat d'étape du pair %d ignoré (client attendu %d)" % [sender, _client_peer])
		return
	_results[step_id] = result


# --- Scénario -----------------------------------------------------------------------------------------

func _scenario() -> int:
	var port: int = CmdLine.value("--mp-port=").to_int()
	if port <= 0:
		port = _free_udp_port()
	if port <= 0:
		push_error("mp_server : aucun port UDP libre")
		return 3
	var err := Net.host(port)
	if err != OK:
		push_error("mp_server : Net.host(%d) impossible (%s)" % [port, error_string(err)])
		return 3
	print("MP_SERVER LISTENING port=%d" % port)
	if not _write_ready_file(port):
		return 3
	_host = await _wait_local_player()
	if _host == null:
		push_error("mp_server : joueur hôte absent ou jamais au sol")
		return 1
	if not await _phase_connect():
		return 1
	await _phase_walk()
	if not await _phase_regroup():
		return 1
	var monster := _spawn_monster_near()
	if monster == null:
		return 1
	var nid := Game.net_id_of(monster)
	if not await _phase_card_use(monster, nid):
		return 1
	await _phase_scaling(monster, nid)
	await _phase_forgery(monster, nid)
	await _phase_kill_and_loot(monster, nid)
	await _phase_world_state()
	await _phase_monster_contact()
	await _phase_weapon_and_attack()
	await _phase_remote_views()
	await _phase_quit()
	var errors: Array[String] = _log().errors()
	_check("journal serveur sans erreur", errors.is_empty(), "; ".join(errors.slice(0, 5)))
	return 0


func _phase_connect() -> bool:
	if not await _until(func() -> bool: return Game.get_players().size() >= 2, JOIN_TIMEOUT_S):
		_check("connexion du client", false, "aucun second joueur après %.0f s" % JOIN_TIMEOUT_S)
		return false
	for p: Player in Game.get_players():
		if p.peer_id != 1:
			_client = p
			_client_peer = p.peer_id
	_check("connexion du client", _client != null and not _client.is_local(), "pair %d" % _client_peer)
	var r := await _step("hello", {}, READY_TIMEOUT_S + 10.0)
	_check("le client voit son joueur local et le joueur hôte (apparition croisée)",
			bool(r.get("local_ok", false)) and bool(r.get("host_seen", false)) and bool(r.get("host_remote", false))
			and int(r.get("peer", 0)) == _client_peer, str(r))
	return bool(r.get("local_ok", false))


## Marche du client (vue ici) puis marche de l'hôte (vue par le client, contrôlée à la fin).
func _phase_walk() -> void:
	var r := await _step("walk", {"s": WALK_S})
	_check("le client a marché", float(r.get("moved", 0.0)) > 1.0, str(r))
	Input.action_press(&"move_forward")
	await _wait(WALK_S)
	Input.action_release(&"move_forward")
	await _wait(0.4)
	_check("anim_state distant « walk » du client vu par le serveur", _root.get(&"seen_anims").has("walk"),
			str(_root.call(&"seen_report")))


## Le client est replacé à côté de l'hôte (téléportation serveur), pour viser le même monstre.
func _phase_regroup() -> bool:
	var world := Game.get_world()
	var side := _host.global_basis.x.normalized()
	var target := world.snap_to_ground(_host.global_position + side * REGROUP_SIDE_M) + Vector3.UP * 0.1
	_client.teleport(target)
	var ok := await _until(func() -> bool: return _client.global_position.distance_to(target) < 1.0, 10.0)
	_check("téléportation serveur du client répliquée", ok, "client %s, cible %s" % [_client.global_position, target])
	await _wait(0.5)
	return ok


func _spawn_monster_near() -> Monster:
	var def := Db.monster(MONSTER_ID)
	if def == null:
		_check("monstre d'essai", false, "MonsterDef « %s » introuvable" % MONSTER_ID)
		return null
	var spot := _clear_spot(MONSTER_DIST_M)
	if spot == Vector3.INF:
		_check("monstre d'essai", false, "aucun emplacement en vue des deux joueurs")
		return null
	var m := _spawn_frozen(def, spot)
	_check("monstre d'essai apparu", m != null, "%s à %s" % [MONSTER_ID, spot])
	return m


## Caillou du client sur le monstre, visée libre au réticule (cible jointe ignorée) : accepté, PV baissés et répliqués.
func _phase_card_use(m: Monster, nid: int) -> bool:
	_host.book.add_card(PROJECTILE_CARD, 10)
	_client.book.add_card(PROJECTILE_CARD, 10)
	_host.book.set_open(true)
	var r := await _step("open_book")
	_check("livre du client ouvert (demande validée, is_open répliqué)", bool(r.get("open", false)) and _client.book.is_open, str(r))
	var hp0 := m.health.hp
	var count0 := _client.book.count_of(PROJECTILE_CARD)
	r = await _step("throw", {"target": nid, "count": 1})
	var res: Array = r.get("results", [])
	var accepted := res.size() == 1 and bool((res[0] as Dictionary).get("ok", false))
	var hit := await _until(func() -> bool: return m.health.hp < hp0 - EPS, HIT_TIMEOUT_S)
	_check("usage de carte du client validé par le serveur (caillou → monstre)",
			accepted and hit and _client.book.count_of(PROJECTILE_CARD) == count0 - 1,
			"résultat %s, PV %.1f → %.1f, caillou %d → %d" % [res, hp0, m.health.hp, count0, _client.book.count_of(PROJECTILE_CARD)])
	r = await _step("wait_monster", {"target": nid, "hp_max": m.health.hp + EPS})
	_check("PV du monstre répliqués chez le client", bool(r.get("found", false))
			and absf(float(r.get("hp", -1.0)) - m.health.hp) < EPS, "client %s, serveur %.1f" % [r, m.health.hp])
	_check("le monstre a inscrit le client dans sa table de menace", m.get_engaged_peers().size() == 1 and m.get_engaged_peers()[0] == _client_peer,
			str(m.get_engaged_peers()))
	return accepted and hit


## L'hôte s'engage à son tour : PV max × (1 + hp_per_extra_player), vus aussi par le client.
func _phase_scaling(m: Monster, nid: int) -> void:
	var expected := m.def.max_hp * (1.0 + m.def.hp_per_extra_player)
	var r := await _host_use(_host.book.uid_for_card(PROJECTILE_CARD), nid, m)
	var scaled := await _until(func() -> bool: return m.health.max_hp > m.def.max_hp + EPS, HIT_TIMEOUT_S)
	_check("PV max du monstre augmentés quand le second joueur s'engage (serveur)",
			bool(r.get("ok", false)) and scaled and absf(m.health.max_hp - expected) < EPS,
			"usage hôte %s, PV max %.1f (attendu %.1f), engagés %s" % [r, m.health.max_hp, expected, m.get_engaged_peers()])
	var c := await _step("wait_monster", {"target": nid, "max_hp_min": expected - EPS})
	_check("PV max augmentés vus par le client", absf(float(c.get("max_hp", -1.0)) - expected) < EPS, str(c))


## Demandes falsifiées du client : toutes refusées, journalisées par le serveur, rien de consommé.
func _phase_forgery(m: Monster, nid: int) -> void:
	var def := Db.monster(MONSTER_ID)
	var far_spot := _far_spot(FAR_TARGET_M)
	var far := _spawn_frozen(def, far_spot)
	var far_nid := Game.net_id_of(far)
	await _wait(1.0)   # recharge écoulée : chaque refus vient de la falsification, pas de la recharge
	var client_count0 := _client.book.count_of(PROJECTILE_CARD)
	var host_count0 := _host.book.count_of(PROJECTILE_CARD)
	var hp0 := m.health.hp
	_client.book.add_card(HOMING_CARD, 3)
	var homing0 := _client.book.count_of(HOMING_CARD)
	var r := await _step("forge", {"fake_target": FAKE_TARGET_NET_ID, "far_target": far_nid, "not_owned_uid": NOT_OWNED_UID})
	await _wait(0.5)
	var cp := "joueur %d" % _client_peer
	_check("carte non possédée refusée (missing) et journalisée",
			r.get("not_owned") == "missing" and _warned(["Book._req_use : refus « missing »", cp, "uid %d" % NOT_OWNED_UID]),
			"raison %s" % r.get("not_owned"))
	_check("carte autoguidée : target_net_id inconnu refusé (no_target) et journalisé",
			r.get("fake_target") == "no_target" and _warned(["refus « no_target »", cp, "cible %d" % FAKE_TARGET_NET_ID]),
			"raison %s" % r.get("fake_target"))
	_check("carte autoguidée : target_net_id d'un monstre hors de portée refusé (range) et journalisé",
			r.get("far_target") == "range" and _warned(["refus « range »", cp, "cible %d" % far_nid]),
			"raison %s, net_id %d à %.0f m" % [r.get("far_target"), far_nid, far_spot.distance_to(_client.global_position)])
	_check("origine de visée lointaine refusée (range) et journalisée",
			r.get("far_origin") == "range" and _warned(["refus « range »", cp, "cible 0"]),
			"raison %s" % r.get("far_origin"))
	_check("direction de visée NaN refusée (bad_dir) et journalisée",
			r.get("nan_dir") == "bad_dir" and _warned(["refus « bad_dir »", cp]), "raison %s" % r.get("nan_dir"))
	_check("direction nulle refusée (bad_dir) même avec une cible jointe",
			r.get("zero_dir") == "bad_dir", "raison %s" % r.get("zero_dir"))
	_check("usage de carte au nom de l'hôte refusé et journalisé",
			_warned(["Book._req_use : demande du pair %d refusée (propriétaire 1)" % _client_peer]), "")
	_check("coup d'arme au nom de l'hôte refusé et journalisé",
			_warned(["MeleeAttack : coup refusé (not_owner) pour le pair %d" % _client_peer]), "")
	_check("demandes falsifiées : rien consommé, aucun dégât",
			_client.book.count_of(PROJECTILE_CARD) == client_count0 and _host.book.count_of(PROJECTILE_CARD) == host_count0
			and int(r.get("count_before", -1)) == int(r.get("count_after", -2)) and absf(m.health.hp - hp0) < EPS
			and _client.book.count_of(HOMING_CARD) == homing0
			and int(r.get("homing_before", -1)) == int(r.get("homing_after", -2)),
			"client serveur %d → %d, client local %s → %s, hôte %d → %d, PV %.1f → %.1f" % [client_count0,
			_client.book.count_of(PROJECTILE_CARD), r.get("count_before"), r.get("count_after"), host_count0,
			_host.book.count_of(PROJECTILE_CARD), hp0, m.health.hp])
	if far != null:
		Game.despawn_entity(far)


## Les deux joueurs frappent jusqu'à la mort : chacun reçoit son propre butin (monnaie), chez lui.
func _phase_kill_and_loot(m: Monster, nid: int) -> void:
	var host_cur0 := _host.book.count_of(CURRENCY_CARD)
	var client_cur0 := _client.book.count_of(CURRENCY_CARD)
	_killed_events.clear()
	var rounds := 0
	while is_instance_valid(m) and not m.health.is_dead() and rounds < KILL_MAX_ROUNDS:
		rounds += 1
		await _host_use(_host.book.uid_for_card(PROJECTILE_CARD), nid, m)
		await _step("throw", {"target": nid, "count": 1})
		await _wait(THROW_GAP_S)
	await _wait(0.5)
	var dead := not is_instance_valid(m) or m.health.is_dead()
	_check("monstre tué à deux", dead, "%d manche(s)" % rounds)
	var host_cur := _host.book.count_of(CURRENCY_CARD)
	var client_cur := _client.book.count_of(CURRENCY_CARD)
	var peers: Array[int] = []
	for e: Dictionary in _killed_events:
		peers.append(int(e["peer"]))
	print("MP_SERVER INFO monster_killed %s" % [_killed_events])
	_check("monster_killed émis pour chaque bénéficiaire", peers.has(1) and peers.has(_client_peer), str(_killed_events))
	_check("butin personnel de l'hôte", host_cur > host_cur0, "%s %d → %d" % [CURRENCY_CARD, host_cur0, host_cur])
	_check("butin personnel du client (serveur)", client_cur > client_cur0, "%s %d → %d" % [CURRENCY_CARD, client_cur0, client_cur])
	var r := await _step("cards", {"ids": [String(CURRENCY_CARD)], "min": [client_cur]})
	var counts: Dictionary = r.get("counts", {})
	_check("butin personnel reçu dans le livre du client (copie locale)", int(counts.get(String(CURRENCY_CARD), -1)) == client_cur,
			"client %s, serveur %d" % [counts, client_cur])


## Point de récolte épuisé par le client : état WorldState identique des deux côtés ; l'hôte est ensuite refusé.
func _phase_world_state() -> void:
	var node := _nearest_gather_node()
	if node == null:
		_check("point de récolte disponible", false, "aucun GatherNode à mains nues, instantané, épuisable")
		return
	var target := Game.get_world().snap_to_ground(node.global_position) + Vector3.UP * 0.1
	_client.teleport(target)
	var near := await _until(func() -> bool: return _client.global_position.distance_to(node.global_position) <= node.max_distance, 10.0)
	_check("client amené au point de récolte", near, "%s à %.1f m" % [node.net_id, _client.global_position.distance_to(node.global_position)])
	await _wait(0.3)
	var r := await _step("gather", {"node": String(node.net_id)})
	var server_state: Variant = WorldState.get_state(node.net_id)
	_check("récolte du client validée : point épuisé côté serveur", node.is_exhausted(), "état %s" % [server_state])
	_check("épuisement vu par le client (WorldState partagé, visuel caché)", bool(r.get("found", false))
			and bool(r.get("exhausted", false)) and bool(r.get("visual_hidden", false))
			and server_state != null and absf(float(r.get("state", -1.0)) - float(server_state)) < EPS,
			"client %s, serveur %s" % [r, server_state])
	_host.global_position = target
	_host.sync_position = target
	await _wait(0.2)
	_host.interactor._req_interact.rpc_id(1, node.net_id)
	_check("l'hôte ne peut pas récolter le point épuisé (refus journalisé)",
			_warned(["refusée au joueur 1", String(node.net_id), "can_interact faux"]), "")


## Collision joueur ↔ monstre avec un vrai client : (1) un monstre agressif qui poursuit le client s'arrête au contact
## sans le traverser et le frappe quand même ; (2) le client qui avance vers un monstre immobile est bloqué par lui,
## sans recalage ni refus de l'anti-téléport serveur.
func _phase_monster_contact() -> void:
	var def := Db.monster(MONSTER_ID)
	var world := Game.get_world()
	# L'hôte s'éloigne (hors de portée d'aggro) : le monstre ne vise que le client.
	var home := world.snap_to_ground(_client.global_position + Vector3(FAR_HOST_M, 0.0, 0.0)) + Vector3.UP * 0.1
	_host.teleport(home)
	await _until(func() -> bool: return _host.global_position.distance_to(home) < 1.0, 10.0)
	await _wait(0.3)
	var spot := _contact_spot(_client.global_position)
	if def == null or spot == Vector3.INF:
		_check("collision monstre : emplacement et définition", false, "def %s, spot %s" % [def, spot])
		return
	# (1) Poursuite : vrai monstre à IA.
	var m := Game.spawn_entity(def.scene_path, Transform3D(Basis(), spot), {"monster_id": def.id, "spawner_id": ""}) as Monster
	if m == null:
		_check("collision monstre : apparition", false, "")
		return
	var contact := m.contact_distance()
	var hp0 := _client.health.hp
	var min_d := INF
	var end := Time.get_ticks_msec() + int(CHASE_TIMEOUT_S * 1000.0)
	var hit_at := -1
	while Time.get_ticks_msec() < end and is_instance_valid(m):
		await get_tree().process_frame
		var d := Vector2(m.global_position.x - _client.global_position.x, m.global_position.z - _client.global_position.z).length()
		min_d = minf(min_d, d)
		if hit_at < 0 and _client.health.hp < hp0 - EPS:
			hit_at = Time.get_ticks_msec()
		if hit_at >= 0 and Time.get_ticks_msec() - hit_at > int(CHASE_AFTER_HIT_S * 1000.0):
			break
	_check("monstre qui poursuit le client : s'arrête au contact sans le traverser",
			min_d < INF and min_d >= contact - CONTACT_MARGIN_M and min_d <= contact + 0.8,
			"distance horizontale min %.2f m, contact %.2f m" % [min_d, contact])
	_check("monstre au contact : frappe quand même le client", hit_at >= 0,
			"PV client %.1f → %.1f" % [hp0, _client.health.hp])
	if is_instance_valid(m):
		Game.despawn_entity(m)
	# (2) Le client pousse contre un monstre immobile.
	var frozen := _spawn_frozen(def, _contact_spot(_client.global_position))
	if frozen == null:
		_check("collision monstre : monstre immobile", false, "")
		return
	var nid := Game.net_id_of(frozen)
	var sum_r := Player.BODY_RADIUS_M + frozen.body_radius()
	var r := await _step("push_monster", {"target": nid, "s": PUSH_S})
	await _wait(0.3)
	var srv_d := Vector2(frozen.global_position.x - _client.global_position.x, frozen.global_position.z - _client.global_position.z).length()
	_check("client qui avance vers un monstre : bloqué au contact (côté client)",
			bool(r.get("found", false)) and float(r.get("moved", 0.0)) > 1.0
			and float(r.get("min_d", 0.0)) >= sum_r - CONTACT_MARGIN_M and float(r.get("final_d", 99.0)) <= sum_r + 0.8,
			"%s, rayons %.2f" % [r, sum_r])
	_check("client bloqué par le monstre : position serveur cohérente (pas de traversée)",
			srv_d >= sum_r - CONTACT_MARGIN_M and srv_d <= sum_r + 0.8, "distance serveur %.2f m, rayons %.2f" % [srv_d, sum_r])
	_check("client bloqué par le monstre : aucun refus ni recalage anti-téléport",
			not _warned(["déplacement refusé du joueur %d" % _client_peer]), "")
	if is_instance_valid(frozen):
		Game.despawn_entity(frozen)
	# L'hôte revient près du client pour la suite du scénario.
	var back := world.snap_to_ground(_client.global_position + Vector3(REGROUP_SIDE_M, 0.0, 0.0)) + Vector3.UP * 0.1
	_host.teleport(back)
	await _until(func() -> bool: return _host.global_position.distance_to(back) < 1.0, 10.0)
	await _wait(0.3)


## Point au sol à CONTACT_SPOT_M de from, en vue (couche WORLD) du client, à peu près à sa hauteur ; Vector3.INF sinon.
func _contact_spot(from: Vector3) -> Vector3:
	var world := Game.get_world()
	for i in 16:
		var a := TAU * float(i) / 16.0
		var p := world.snap_to_ground(from + Vector3(sin(a), 0.0, cos(a)) * CONTACT_SPOT_M)
		if _clear(_client.get_eye_position(), p + Vector3.UP * 0.6) and absf(p.y - from.y) < 1.5:
			return p
	return Vector3.INF


## Arme équipée par chacun (held_visual sous HandAnchor), puis un coup d'arme de chacun (anim_state « attack »).
func _phase_weapon_and_attack() -> void:
	_host.book.add_card(WEAPON_CARD, 1)
	_client.book.add_card(WEAPON_CARD, 1)
	var r := await _host_use(_host.book.uid_for_card(WEAPON_CARD), 0)
	_check("l'hôte équipe son arme", bool(r.get("ok", false)) and _host.equipment.weapon_card_id == WEAPON_CARD, str(r))
	var c := await _step("equip", {"card": String(WEAPON_CARD)})
	_check("le client équipe son arme (validée par le serveur)", bool(c.get("ok", false))
			and _client.equipment.weapon_card_id == WEAPON_CARD, "client %s, serveur %s" % [c, _client.equipment.weapon_card_id])
	await _wait(0.3)
	_host.melee.request_attack(-_host.global_basis.z, 0)
	await _wait(0.6)
	await _step("attack")
	await _wait(0.3)


## Animations et arme du joueur distant, vues par chacun des deux pairs.
func _phase_remote_views() -> void:
	var held_path := Db.card(WEAPON_CARD).held_visual.resource_path
	var mine: Dictionary = _root.call(&"seen_report")
	var r := await _step("report")
	var theirs_anims: Array = r.get("anims", [])
	var theirs_held: Array = r.get("held", [])
	var mine_anims: Array = mine["anims"]
	var mine_held: Array = mine["held"]
	for a: String in ["walk", "cast", "attack"]:
		_check("anim_state distant « %s » de l'hôte vu par le client" % a, theirs_anims.has(a), str(theirs_anims))
		_check("anim_state distant « %s » du client vu par le serveur" % a, mine_anims.has(a), str(mine_anims))
	_check("arme tenue par l'hôte visible chez le client", theirs_held.has(held_path), "%s, attendu %s" % [theirs_held, held_path])
	_check("arme tenue par le client visible chez le serveur", mine_held.has(held_path), "%s, attendu %s" % [mine_held, held_path])
	var cerrs: Array = r.get("errors", [])
	_check("journal client sans erreur", cerrs.is_empty(), str(cerrs.slice(0, 5)))


func _phase_quit() -> void:
	var all_ok := _checks.all(func(c: Dictionary) -> bool: return c["ok"])
	await _step("quit", {"pass": all_ok})
	var gone := await _until(func() -> bool: return Game.get_players().size() == 1, 10.0)
	_check("départ du client répliqué", gone, "%d joueur(s)" % Game.get_players().size())


# --- Outils du scénario ---------------------------------------------------------------------------------

## Demande une étape au client et attend son résultat ({"error": …} si délai dépassé).
func _step(step: String, args: Dictionary = {}, timeout_s: float = STEP_TIMEOUT_S) -> Dictionary:
	_next_step += 1
	var id := _next_step
	print("MP_SERVER STEP %d %s %s" % [id, step, args])
	_root.rpc_id(_client_peer, &"_cl_step", id, step, args)
	var ok := await _until(func() -> bool: return _results.has(id), timeout_s)
	if not ok:
		push_error("mp_server : étape « %s » sans réponse du client après %.0f s" % [step, timeout_s])
		return {"error": "timeout"}
	var r: Dictionary = _results[id]
	_results.erase(id)
	print("MP_SERVER STEP %d %s → %s" % [id, step, r])
	return r


## Usage d'une carte par l'hôte (pipeline réel : _req_use local) ; {"ok", "reason"}. aim_at : monstre sur lequel le
## réticule de l'hôte est d'abord posé (visée libre) ; null = visée courante.
func _host_use(uid: int, target_net_id: int, aim_at: Monster = null) -> Dictionary:
	var got: Array[Dictionary] = []
	var cb := func(u: int, ok: bool, reason: StringName) -> void:
		got.append({"uid": u, "ok": ok, "reason": String(reason)})
	_host.book.use_result.connect(cb)
	var aim := _host.get_aim()
	if is_instance_valid(aim_at):
		aim = await _aim_reticle(_host, aim_at.get_aim_point())
	_host.book.request_use(uid, aim.get("origin", _host.get_eye_position()), aim.get("dir", Vector3.FORWARD), target_net_id)
	_host.book.use_result.disconnect(cb)
	return got[0] if not got.is_empty() else {"ok": false, "reason": "<aucun résultat>"}


## Monstre réel sans IA (aucun déplacement ni attaque : le scénario reste déterministe) ; menace, mise à l'échelle,
## mort et butin restent ceux du jeu.
func _spawn_frozen(def: MonsterDef, spot: Vector3) -> Monster:
	var node := Game.spawn_entity(def.scene_path, Transform3D(Basis(), spot), {"monster_id": def.id, "spawner_id": ""})
	var m := node as Monster
	if m == null:
		push_error("mp_server : apparition du monstre %s impossible" % def.id)
		return null
	m.set(&"_ai_ready", false)
	return m


## Point au sol à dist m de l'hôte, en vue (couche WORLD) des yeux des deux joueurs ; Vector3.INF sinon.
func _clear_spot(dist: float) -> Vector3:
	var world := Game.get_world()
	for i in 16:
		var a := TAU * float(i) / 16.0
		var p := world.snap_to_ground(_host.global_position + Vector3(sin(a), 0.0, cos(a)) * dist)
		var aim := p + Vector3.UP * 0.6
		if _clear(_host.get_eye_position(), aim) and _clear(_client.get_eye_position(), aim):
			return p
	return Vector3.INF


func _far_spot(dist: float) -> Vector3:
	return Game.get_world().snap_to_ground(_host.global_position + Vector3(dist, 0.0, 0.0))


func _clear(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return _host.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Point de récolte à mains nues, instantané, épuisable et disponible, le plus proche de l'hôte.
func _nearest_gather_node() -> GatherNode:
	var best: GatherNode = null
	var best_d := INF
	for n: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var g := n as GatherNode
		if g == null or g.required_tool_tag != &"" or not g.conditions.is_empty() or g.duration_s > 0.0 \
				or g.respawn_s <= 0.0 or g.is_exhausted():
			continue
		var d := g.global_position.distance_to(_host.global_position)
		if d < best_d:
			best_d = d
			best = g
	return best


func _wait_local_player() -> Player:
	var ok := await _until(func() -> bool:
		var p := Game.get_local_player()
		return p != null and p.is_on_floor(), READY_TIMEOUT_S)
	return Game.get_local_player() if ok else null


func _warned(parts: Array[String]) -> bool:
	return _log().has_warning(parts)


func _on_game_event(event: StringName, peer_id: int, payload: Dictionary) -> void:
	if event == &"monster_killed":
		_killed_events.append({"peer": peer_id, "share": payload.get("share", 0.0), "killer": payload.get("killer", false)})


func _check(check_name: String, ok: bool, detail: String = "") -> void:
	_checks.append({"name": check_name, "ok": ok, "detail": detail})
	print("MP_SERVER CHECK %s %s%s" % ["ok   " if ok else "ÉCHEC", check_name, "" if detail == "" or ok else " — " + detail])


func _report() -> void:
	var failed := 0
	for c: Dictionary in _checks:
		if not c["ok"]:
			failed += 1
	print("MP_SERVER RÉSUMÉ %d contrôle(s), %d échec(s)" % [_checks.size(), failed])


func _write_ready_file(port: int) -> bool:
	var path: String = CmdLine.value("--ready-file=")
	if path == "":
		return true
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("mp_server : fichier de disponibilité %s impossible à écrire (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(str(port))
	f.close()
	return true


## Port UDP libre attribué par le système (liaison au port 0) ; 0 si aucun.
func _free_udp_port() -> int:
	var udp := PacketPeerUDP.new()
	if udp.bind(0, "*") != OK:
		return 0
	var p := udp.get_local_port()
	udp.close()
	return p
