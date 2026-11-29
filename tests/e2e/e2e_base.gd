# Rôle : module d'aide des scénarios de bout en bout (T17) — démarrer une session solo sur le vrai monde, attendre le
# joueur local, donner une carte, poser une entité (PNJ, établi, point de récolte, monstre, zone), avancer le temps,
# parler à un PNJ, récolter, fabriquer, et marquer proprement un scénario « en attente » d'un système encore vide.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur ET joueur local, session Net.start_solo()).
#
# « En attente » : une sonde fonctionnelle (une fois par lancement) vérifie qu'un système n'est plus un squelette :
#   monstres (T12) : un monstre créé par Game.spawn_entity a son MonsterDef et sa Hurtbox de corps ;
#   récolte (T13)  : un GatherNode interrogé émet bien `gathered` ;
#   artisanat (T13): Crafter.can_craft accepte un achat que le joueur peut payer.
# Si une sonde échoue, le scénario affiche « >>> EN ATTENTE de <système> », est compté dans le bilan
# (test_zz_bilan.gd) et ne vérifie RIEN : il n'est donc jamais « vert à tort » dans le bilan. Dès que le système est
# livré, la sonde passe et le scénario s'exécute sans modification (porte G2). E2E_STRICT=1 (variable d'environnement)
# transforme chaque scénario en attente en échec.
extends TestCase

const Ledger := preload("res://tests/e2e/e2e_ledger.gd")

const PROFILE := "user://test_e2e_profile.cfg"
const GROUND_TIMEOUT_FRAMES := 900
const NPC_SCENE := "res://systems/npc/npc.tscn"
const STATION_SCENE := "res://systems/crafting/craft_station.tscn"
const GATHER_SCENE := "res://systems/gathering/gather_node.tscn"

const SYS_MONSTERS := &"monstres (T12)"
const SYS_GATHER := &"récolte (T13)"
const SYS_CRAFT := &"artisanat (T13)"

## Vendeur de chaque magasin (docs/CARDS.md §5.2 et §5.5) : le magasin est le PNJ, son net_id sert de station.
const SHOP_NPC := {
	&"shop_marche": &"basile", &"shop_forge": &"brunhilde", &"shop_port": &"suzon",
	&"shop_taverne": &"gaspard", &"shop_hotel": &"honorine", &"shop_contrebandier": &"le_furet",
}
## Stations fixes (CraftStation) : établis, forge, cuisine, autel (docs/CARDS.md §5.5).
const BENCH_STATIONS: Array[StringName] = [&"baker_bench", &"kitchen", &"forge", &"stonecutter", &"fusion_altar"]
## Emplacements des entités posées près du joueur (décalages en x, devant lui à 1,5 m) : ni chevauchement ni hors de portée.
const SLOT_X: Array[float] = [-1.5, 1.5, -0.8, 0.8, 0.0, -2.0, 2.0, -0.4, 0.4, 1.2]
const SLOT_Z := -1.2

var player: Player
var book: Book
var world: World
var events: Array[Dictionary] = []          # {"event", "peer", "payload"}
var results: Array[Dictionary] = []         # Book.use_result : {"uid", "ok", "reason"}
var craft_results: Array[Dictionary] = []   # Crafter.craft_result : {"recipe", "ok", "reason"}
var _started: bool = false
var _slot_next: int = 0
var _npcs: Dictionary = {}                  # npc_id → NPC
var _stations: Dictionary = {}              # station → CraftStation


func before_each() -> void:
	Net._profile_path = PROFILE
	Net._forget_profile()


func after_each() -> void:
	if Net.is_active():
		Net.leave()
	Net._profile_path = Net.PROFILE_PATH
	Net._forget_profile()
	if FileAccess.file_exists(PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))
	_started = false
	await wait_frames(2)


# --- Session ---------------------------------------------------------------------------------------------------------

## Démarre une session solo sur le vrai monde et attend que le joueur local soit posé sur le terrain chargé.
func start_session() -> bool:
	if Net.start_solo() != OK:
		fail("Net.start_solo() a échoué")
		return false
	await wait_frames(2)
	player = Game.get_local_player()
	world = Game.get_world()
	if player == null or world == null:
		fail("joueur local ou monde absent après Net.start_solo()")
		return false
	var frames := 0
	while not (world.is_loaded_at(player.global_position) and player.is_on_floor()) and frames < GROUND_TIMEOUT_FRAMES:
		await wait_physics_frames(1)
		frames += 1
	assert_true(player.is_on_floor(), "joueur posé au sol après %d images" % frames)
	book = player.book
	await _work_around_eye_height()
	Events.game_event.connect(_on_game_event)
	book.use_result.connect(_on_use_result)
	player.crafter.craft_result.connect(_on_craft_result)
	_started = true
	return true


## CONSTAT D1 (hors périmètre T17, à corriger par le propriétaire de systems/player/) : une fois le CameraRig du joueur
## local actif il est `top_level`, donc `camera_rig.position.y` est une hauteur MONDE et Player.get_eye_position()
## (= global_position + camera_rig.position.y) vaut ~ 2 × l'altitude du sol + 1,6 : l'« œil » serveur flotte à 8 m au-dessus
## du joueur à Blémont, d'où des projectiles qui partent du ciel et des refus `range`. Les scénarios veulent tester le
## jeu, pas ce défaut : tant que l'œil est anormal, on remet le rig dans le repère du joueur (même transformation globale,
## recalculée à chaque image par CameraRig._apply_transform). Sans effet une fois le défaut corrigé.
func _work_around_eye_height() -> void:
	if player.get_eye_position().y - player.global_position.y <= 3.0:
		return
	print("  >>> CONSTAT D1 : Player.get_eye_position() à %.1f m au-dessus du joueur (CameraRig top_level) — contournement actif" %
			(player.get_eye_position().y - player.global_position.y))
	player.camera_rig.top_level = false
	await wait_frames(2)


## Début de tout scénario : vérifie les systèmes requis (sondes), démarre la session. Faux = scénario à abandonner
## (soit « en attente » d'un système, soit session impossible). Un scénario qui ne dépend de rien appelle need(nom, []).
func need(scenario: String, systems: Array[StringName]) -> bool:
	var missing: Array[String] = []
	for s: StringName in systems:
		if not Ledger.ready_systems.has(s):
			if not _started:
				if not await start_session():
					return false
			Ledger.ready_systems[s] = await _probe(s)
		if not bool(Ledger.ready_systems[s]):
			missing.append(String(s))
	if not missing.is_empty():
		Ledger.add_pending(scenario, missing)
		var msg := "EN ATTENTE de %s : scénario « %s » non exécuté" % [", ".join(missing), scenario]
		print("  >>> " + msg)
		if OS.get_environment("E2E_STRICT") == "1":
			fail(msg)
		return false
	if not _started:
		if not await start_session():
			return false
	Ledger.add_active(scenario)
	return true


func _on_game_event(event: StringName, peer_id: int, payload: Dictionary) -> void:
	events.append({"event": event, "peer": peer_id, "payload": payload})


func _on_use_result(uid: int, ok: bool, reason: StringName) -> void:
	results.append({"uid": uid, "ok": ok, "reason": reason})


func _on_craft_result(recipe_id: StringName, ok: bool, reason: StringName) -> void:
	craft_results.append({"recipe": recipe_id, "ok": ok, "reason": reason})


func events_of(event: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if e["event"] == event:
			out.append(e["payload"])
	return out


# --- Sondes (un système est-il encore un squelette ?) ----------------------------------------------------------------

func _probe(system: StringName) -> bool:
	match system:
		SYS_MONSTERS:
			return _probe_monsters()
		SYS_CRAFT:
			return _probe_craft()
		SYS_GATHER:
			return await _probe_gather()
	push_error("E2E : système inconnu « %s »" % system)
	return false


func _probe_monsters() -> bool:
	var def := Db.monster(&"loup")
	if def == null:
		return false
	var probe := Game.spawn_entity(def.scene_path, Transform3D(Basis(), player.global_position + Vector3(0.0, 40.0, 0.0)),
			{"monster_id": &"loup"}) as Monster
	if probe == null:
		return false
	probe.set_physics_process(false)
	probe.set_process(false)
	var ok := probe.def != null and probe.get_body_hurtbox() != null
	Game.despawn_entity(probe)
	return ok


func _probe_craft() -> bool:
	var recipe := Db.recipe(&"achat_shop_marche_faux")
	return recipe != null and player.crafter.can_craft(recipe)


func _probe_gather() -> bool:
	var node := spawn_gather(&"e2e_sonde", &"", 0.0, 60.0)
	var before := events_of(&"gathered").size()
	player.interactor._server_interact(node.net_id)
	var waited := 0.0
	while events_of(&"gathered").size() == before and waited < 1.0:
		await wait_seconds(0.1)
		waited += 0.1
	var ok := events_of(&"gathered").size() > before
	node.queue_free()
	return ok


# --- Cartes ----------------------------------------------------------------------------------------------------------

## Donne des cartes par le livre du joueur (serveur). Renvoie le nombre réellement ajouté.
func give(card_id: StringName, count: int = 1, source: StringName = &"action") -> int:
	return book.add_card(card_id, count, source)


func open_book(open: bool = true) -> void:
	book.set_open(open)


## Usage d'une carte par le pipeline réel (Book.request_use → serveur). aim : point visé (Vector3) ou null = droit
## devant ; target : cible sélectionnée (verrouillage). Renvoie la raison (&"" = succès), ou &"<aucun>".
func use_card(card_id: StringName, aim: Variant = null, target: Node = null) -> StringName:
	var uid := book.uid_for_card(card_id)
	var origin := player.get_eye_position()
	var dir: Vector3 = -player.global_basis.z
	if aim is Vector3:
		dir = ((aim as Vector3) - origin).normalized()
	var target_id := Game.net_id_of(target) if target != null else 0
	var before := results.size()
	book.request_use(uid, origin, dir, target_id)
	if results.size() != before + 1:
		fail("use_result non émis pour la carte « %s » (uid %d)" % [card_id, uid])
		return &"<aucun>"
	return results[-1]["reason"]


## Équipe une carte (livre ouvert, usage de la carte d'équipement) ; la donne d'abord si le joueur ne l'a pas.
func equip(card_id: StringName) -> void:
	if not book.has_card(card_id):
		give(card_id)
	open_book(true)
	assert_eq(use_card(card_id), &"", "équiper « %s »" % card_id)
	assert_true(player.equipment.is_equipped(book.uid_for_card(card_id)), "« %s » équipée" % card_id)


## Attend la fin des projectiles en vol (hors danger tombant : voir wait_until).
func wait_projectiles(timeout_s: float = 4.0) -> void:
	var waited := 0.0
	while _projectile_count() > 0 and waited < timeout_s:
		await wait_physics_frames(3)
		waited += 0.05


func _projectile_count() -> int:
	var n := 0
	for c: Node in world.get_node("Entities").get_children():
		if c is Projectile and not c.is_queued_for_deletion():
			n += 1
	return n


## Attend qu'une condition devienne vraie (sondée toutes les 0,1 s). Renvoie son état final.
func wait_until(cond: Callable, timeout_s: float) -> bool:
	var waited := 0.0
	while not bool(cond.call()) and waited < timeout_s:
		await wait_seconds(0.1)
		waited += 0.1
	return bool(cond.call())


## Le joueur reçoit un coup mortel de l'environnement (source_peer 0).
func kill_player() -> void:
	var info := DamageInfo.new()
	info.amount = player.health.max_hp * 10.0
	info.source_peer = 0
	player.health.apply_damage(info)


## Le joueur subit des dégâts sans mourir (environnement).
func hurt_player(amount: float) -> void:
	var info := DamageInfo.new()
	info.amount = amount
	info.source_peer = 0
	player.health.apply_damage(info)


## Photographie du livre : carte → nombre d'exemplaires.
func snapshot_cards() -> Dictionary:
	var out: Dictionary = {}
	for s: CardStack in book.get_stacks():
		out[s.card_id] = int(out.get(s.card_id, 0)) + s.count
	return out


# --- Temps et lieux ---------------------------------------------------------------------------------------------------

## Règle l'heure du monde : nuit ou plein jour (un scénario dure moins de 20 s : l'horloge ne franchit aucune limite).
func set_night(night: bool) -> void:
	var def := Db.world()
	Game.set_time_of_day(1.0 - def.night_fraction * 0.5 if night else 0.1)


## Point au sol à (dx, dz) du joueur.
func ground_near(dx: float, dz: float) -> Vector3:
	return world.snap_to_ground(player.global_position + Vector3(dx, 0.0, dz))


## Zone nommée posée dans le monde (équivalent d'un AreaTag de scène de site).
func place_area(area_id: StringName, pos: Vector3, radius: float) -> AreaTag:
	var tag := AreaTag.new()
	tag.area_id = area_id
	tag.radius = radius
	tag.name = "E2E_Area_%s" % area_id
	world.add_child(tag)
	tag.global_position = pos
	return tag


# --- Entités posées ----------------------------------------------------------------------------------------------------

func _next_slot() -> Vector3:
	var x: float = SLOT_X[_slot_next % SLOT_X.size()]
	_slot_next += 1
	return player.global_position + Vector3(x, 0.0, SLOT_Z)


## PNJ réel (npc.tscn + NPCDef) posé près du joueur ; le même PNJ n'est posé qu'une fois par session.
func npc(npc_id: StringName) -> NPC:
	if _npcs.has(npc_id):
		return _npcs[npc_id]
	var n := (load(NPC_SCENE) as PackedScene).instantiate() as NPC
	n.npc_id = npc_id
	n.name = "E2E_NPC_%s" % npc_id
	world.add_child(n)
	n.global_position = _next_slot()
	_npcs[npc_id] = n
	return n


## PNJ à une distance donnée (sans le mémoriser) : sert aux refus « hors de portée ».
func npc_far(npc_id: StringName, distance_m: float) -> NPC:
	var n := (load(NPC_SCENE) as PackedScene).instantiate() as NPC
	n.npc_id = npc_id
	n.name = "E2E_NPC_loin_%s" % npc_id
	world.add_child(n)
	n.global_position = player.global_position + Vector3(0.0, 0.0, -distance_m)
	return n


## Établi, forge, cuisine ou autel (craft_station.tscn) posé près du joueur.
func bench(station: StringName) -> CraftStation:
	if _stations.has(station):
		return _stations[station]
	var s := (load(STATION_SCENE) as PackedScene).instantiate() as CraftStation
	s.station = station
	s.name = "E2E_Station_%s" % station
	world.add_child(s)
	s.global_position = _next_slot()
	_stations[station] = s
	return s


## Le lieu d'une station : un PNJ vendeur pour un magasin, un CraftStation sinon.
func station_node(station: StringName) -> Interactable:
	if SHOP_NPC.has(station):
		return npc(SHOP_NPC[station])
	return bench(station)


## Point de récolte (gather_node.tscn) configuré en code d'après docs/CARDS.md §5.4 ; durées réduites par les scénarios.
func spawn_gather(kind: StringName, tool_tag: StringName = &"", duration_s: float = 0.0, respawn_s: float = 60.0,
		conditions: Array[Condition] = []) -> GatherNode:
	var g := (load(GATHER_SCENE) as PackedScene).instantiate() as GatherNode
	g.kind = kind
	g.required_tool_tag = tool_tag
	g.duration_s = duration_s
	g.respawn_s = respawn_s
	g.conditions = conditions
	g.name = "E2E_Gather_%s_%d" % [kind, _slot_next]
	world.add_child(g)
	g.global_position = _next_slot()
	return g


## Monstre réel (MonsterDef + scène du contenu) créé par Game.spawn_entity au sol, tourné vers le joueur.
## frozen : l'IA est coupée (le scénario teste des règles de dégâts et de butin, pas le comportement : voir tests T12).
func spawn_monster(monster_id: StringName, pos: Vector3, frozen: bool = true) -> Monster:
	var def := Db.monster(monster_id)
	if def == null:
		fail("MonsterDef « %s » introuvable" % monster_id)
		return null
	var xform := Transform3D(Basis(), pos)
	var look_at_pos := Vector3(player.global_position.x, pos.y, player.global_position.z)
	if look_at_pos.distance_to(pos) > 0.1:
		xform = xform.looking_at(look_at_pos, Vector3.UP)
	var m := Game.spawn_entity(def.scene_path, xform, {"monster_id": monster_id}) as Monster
	if m == null:
		fail("Game.spawn_entity(« %s ») n'a pas créé de Monster" % monster_id)
		return null
	if frozen:
		freeze(m)
	await wait_physics_frames(2)   # les zones de touche entrent dans l'espace physique
	return m


## Point d'apparition nocturne des feux follets (équivalent du MonsterSpawner `only_night` posé dans un cimetière de site).
func place_wisp_spawner() -> MonsterSpawner:
	var sp := MonsterSpawner.new()
	sp.monster_id = &"feu_follet"
	sp.count = 1
	sp.radius = 2.0
	sp.only_night = true
	sp.name = "E2E_Spawner_feu_follet"
	world.add_child(sp)
	sp.global_position = world.snap_to_ground(player.global_position + Vector3(6.0, 0.0, -8.0))
	return sp


## Coupe l'IA d'un monstre (rien ne bouge, rien n'attaque) ; ses PV, ses zones et son butin restent réels.
func freeze(m: Monster) -> void:
	m.set_physics_process(false)
	m.set_process(false)
	m.velocity = Vector3.ZERO


## Monstres vivants d'un identifiant, dans le monde.
func monsters_of(monster_id: StringName) -> Array[Monster]:
	var out: Array[Monster] = []
	for c: Node in world.get_node("Entities").get_children():
		var m := c as Monster
		if m != null and m.def != null and m.def.id == monster_id and not m.is_queued_for_deletion():
			out.append(m)
	return out


## Hurtbox d'une zone donnée d'un monstre, null si absente.
func zone_of(m: Monster, zone: StringName) -> Hurtbox:
	for n: Node in m.find_children("*", "Hurtbox", true, false):
		var hb := n as Hurtbox
		if hb != null and hb.zone == zone:
			return hb
	return null


## Coup du joueur sur une zone d'un monstre par la Hurtbox réelle (même chemin que projectile et mêlée) : utilisé quand
## le scénario teste le BUTIN et non le geste. tags = tags du coup fatal (ex. [&"axe", &"melee"]).
func strike(m: Monster, tags: Array[StringName], zone: StringName = &"body") -> bool:
	var hb := zone_of(m, zone)
	if hb == null:
		fail("zone « %s » absente du monstre « %s »" % [zone, m.def.id if m.def != null else m.name])
		return false
	var info := DamageInfo.new()
	info.amount = 100000.0
	info.tags = tags
	info.source_peer = player.peer_id
	info.position = hb.global_position
	hb.receive_hit(info)
	return true


## Les `Health.damaged` d'un monstre : [{"zone", "applied"}].
func watch_damage(m: Monster) -> Array[Dictionary]:
	var log_: Array[Dictionary] = []
	m.health.damaged.connect(func(info: DamageInfo, applied: float) -> void:
		log_.append({"zone": info.zone, "applied": applied}))
	return log_


# --- Dialogues, récoltes, fabrication -----------------------------------------------------------------------------------

## Parle au PNJ (touche E validée par le serveur), puis suit son dialogue réel, par les seuls choix dont les conditions
## sont remplies, jusqu'au premier choix pour lequel pick(choice: DialogueChoice) -> bool est vrai, et le choisit.
## Vrai si le serveur a accepté tous les choix du chemin.
func dialogue_pick(speaker: NPC, pick: Callable) -> bool:
	var def := speaker.get_def()
	var dlg: DialogueDef = Db.dialogue(def.dialogue_id) if def != null else null
	if dlg == null:
		fail("dialogue de « %s » introuvable" % speaker.npc_id)
		return false
	if not player.interactor._server_interact(speaker.net_id):
		fail("interaction avec « %s » refusée par le serveur" % speaker.npc_id)
		return false
	var queue: Array = [[dlg.start, []]]
	var seen: Dictionary = {dlg.start: true}
	var path: Array = []
	var found := false
	while not queue.is_empty() and not found:
		var item: Array = queue.pop_front()
		var node_id: StringName = item[0]
		var node := dlg.get_node_by_id(node_id)
		if node == null:
			continue
		for i in range(node.choices.size()):
			var choice: DialogueChoice = node.choices[i]
			if choice == null or not Condition.all_met(choice.conditions, player):
				continue
			var steps: Array = (item[1] as Array).duplicate()
			steps.append([node.id, i])
			if bool(pick.call(choice)):
				path = steps
				found = true
				break
			if choice.next != &"" and not seen.has(choice.next):
				seen[choice.next] = true
				queue.append([choice.next, steps])
	if not found:
		fail("aucun choix de « %s » ne correspond (parmi ceux accessibles)" % speaker.npc_id)
		return false
	for step: Array in path:
		var step_node: StringName = step[0]
		var step_index: int = step[1]
		if not player.interactor._server_dialogue_choice(speaker.net_id, step_node, step_index):
			fail("choix %d du nœud « %s » refusé par le serveur" % [step_index, step_node])
			return false
	return true


## Le choix porte-t-il une action de cette classe (script) ? Sert de filtre à dialogue_pick.
static func choice_has_action(choice: DialogueChoice, action_script: Script) -> bool:
	for a: Action in choice.actions:
		if a != null and a.get_script() == action_script:
			return true
	return false


## Récolte : demande d'interaction (touche E) validée par le serveur, puis attente de l'événement `gathered`
## (durée de récolte comprise). Vrai si le serveur a émis `gathered`.
func gather(node: GatherNode, patience_s: float = 1.5) -> bool:
	var before := events_of(&"gathered").size()
	player.interactor._server_interact(node.net_id)
	var waited := 0.0
	var limit := node.duration_s + patience_s
	while events_of(&"gathered").size() == before and waited < limit:
		await wait_seconds(0.1)
		waited += 0.1
	return events_of(&"gathered").size() > before


## Fabrication / achat / vente / fusion : demande du joueur au Crafter, résultat lu sur craft_result.
## Renvoie {"ok": bool, "reason": StringName}.
func craft(recipe_id: StringName, station: Interactable) -> Dictionary:
	var before := craft_results.size()
	var vendor := station as NPC
	if vendor != null:
		# Vrai parcours : parler au vendeur, suivre son dialogue jusqu'au choix qui ouvre CE magasin, puis acheter.
		var rdef := Db.recipe(recipe_id)
		var shop: StringName = rdef.station if rdef != null else &""
		var opened := dialogue_pick(vendor, func(c: DialogueChoice) -> bool:
			for a: Action in c.actions:
				var t := a as OpenTradeAction
				if t != null and t.station_id == shop:
					return true
			return false)
		if not opened:
			return {"ok": false, "reason": &"<dialogue>"}
	player.crafter.request_craft(recipe_id, station.net_id)
	var frames := 0
	while craft_results.size() == before and frames < 60:
		await wait_frames(1)
		frames += 1
	if craft_results.size() == before:
		fail("aucun craft_result pour la recette « %s »" % recipe_id)
		return {"ok": false, "reason": &"<aucun>"}
	if vendor != null:
		player.interactor.end_dialogue()
	return {"ok": craft_results[-1]["ok"], "reason": craft_results[-1]["reason"]}


## Recette (parmi les stations données, par ordre d'identifiant) dont la sortie contient cette carte ; null sinon.
func find_recipe_for(card_id: StringName, stations: Array) -> RecipeDef:
	var best: RecipeDef = null
	for st: StringName in stations:
		for r: RecipeDef in Db.recipes_for(st):
			for o: CardAmount in r.outputs:
				if o.card_id == card_id and (best == null or String(r.id) < String(best.id)):
					best = r
	return best


## Stations de magasin (achat, vente, troc) et d'établi.
func shop_stations() -> Array:
	return SHOP_NPC.keys()


## Prépare le livre et le monde pour une recette : entrées, outil (carte portant chaque tag), heure imposée.
func provision(recipe: RecipeDef) -> void:
	for i: CardAmount in recipe.inputs:
		give(i.card_id, i.count)
	for tag: StringName in recipe.tool_tags:
		if not book.has_tag(tag):
			var tool_card := _card_with_tag(tag)
			if tool_card == &"":
				fail("aucune carte ne porte le tag d'outil « %s » (recette %s)" % [tag, recipe.id])
			else:
				give(tool_card)
	for c: Condition in recipe.conditions:
		var ctx := c as ContextCondition
		if ctx != null and ctx.time == ContextCondition.TimeOfDay.NIGHT:
			set_night(true)
		elif ctx != null and ctx.time == ContextCondition.TimeOfDay.DAY:
			set_night(false)


func _card_with_tag(tag: StringName) -> StringName:
	var best := &""
	for c: CardDef in Db.all_cards():
		if c.tags.has(tag) and (best == &"" or String(c.id) < String(best)):
			best = c.id
	return best


## Obtient une carte par la voie d'artisanat/commerce prévue : recette parmi stations, fournitures, fabrication.
## Vrai si le Crafter l'a acceptée et si la carte a bien été reçue (nombre de la sortie).
func obtain_by_recipe(card_id: StringName, stations: Array, scenario: String, route: StringName) -> bool:
	var recipe := find_recipe_for(card_id, stations)
	if recipe == null:
		fail("aucune recette ne donne « %s » aux stations %s" % [card_id, stations])
		return false
	provision(recipe)
	var gained := 0
	for o: CardAmount in recipe.outputs:
		if o.card_id == card_id:
			gained = o.count
	var before := book.count_of(card_id)
	var r := await craft(recipe.id, station_node(recipe.station))
	var ok: bool = r["ok"]
	assert_true(ok, "recette « %s » → « %s » acceptée (raison %s)" % [recipe.id, card_id, r["reason"]])
	assert_eq(book.count_of(card_id), before + gained, "« %s » reçue par « %s »" % [card_id, recipe.id])
	if ok and book.count_of(card_id) >= before + gained:
		Ledger.cover(card_id, route, scenario)
		return true
	return false


## Vérifie qu'une carte est dans le livre et la déclare obtenue par cette voie (traçabilité, scénario k).
func cover_if_present(card_id: StringName, route: StringName, scenario: String) -> void:
	assert_true(book.has_card(card_id), "« %s » obtenue par la voie « %s »" % [card_id, route])
	if book.has_card(card_id):
		Ledger.cover(card_id, route, scenario)
