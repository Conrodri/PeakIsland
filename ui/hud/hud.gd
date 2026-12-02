# Rôle : racine du HUD ; contient les interfaces (livre, dialogue, commerce, journal, invite, messages, écran de mort) — ARCHI §9.2.
# Se relie seul au joueur local (Game.local_player_ready) ; lit les entrées du livre et de l'attaque (§8.1, §9.4) ;
# seul arbitre d'Échap (ui_cancel) en jeu, dans l'ordre d'ARCHI §8.1 ; ajoute par code le réticule, la mini-carte
# (avec l'indicateur jour/nuit), la grande carte (map_toggle), le journal des quêtes complet (quest_log_toggle), le
# bouton « Menu » et le menu pause (Échap, étape 4 ; ses boutons Livre / Journal / Carte passent par _toggle_panel,
# comme les touches) — l'arbre de hud.tscn reste figé. L'image de la carte (MapData) et les points des sites (MapPoints :
# PNJ, spawners, récolte) se calculent une fois par WorldDef dans une seule tâche de WorkerThreadPool, puis passent à la
# mini-carte et à la grande carte.
# Exécution : client.
extends CanvasLayer

const QuickBarScript := preload("res://ui/hud/quick_bar.gd")
const BookUIScript := preload("res://ui/book/book_ui.gd")
const DeathScreenScript := preload("res://ui/hud/death_screen.gd")
const CrosshairScript := preload("res://ui/hud/crosshair.gd")
const MinimapScript := preload("res://ui/map/minimap.gd")
const MapUIScript := preload("res://ui/map/map_ui.gd")
const QuestLogScript := preload("res://ui/quest_log/quest_log.gd")
const PauseMenuScene := preload("res://ui/pause/pause_menu.tscn")
const PauseMenuScript := preload("res://ui/pause/pause_menu.gd")
const FpsCounterScript := preload("res://ui/hud/fps_counter.gd")
const QuestJournalScript := preload("res://ui/quest_log/quest_journal.gd")
const HudMenuScript := preload("res://ui/hud/hud_menu.gd")

const SLOT_ACTIONS: Array[StringName] = [
	&"card_slot_1", &"card_slot_2", &"card_slot_3", &"card_slot_4", &"card_slot_5",
	&"card_slot_6", &"card_slot_7", &"card_slot_8", &"card_slot_9",
]

@onready var _quick_bar: QuickBarScript = $QuickBar
@onready var _book_ui: BookUIScript = $BookUI
@onready var _death_screen: DeathScreenScript = $DeathScreen
@onready var _options_menu: Control = $OptionsMenu

var _player: Player
var _book: Book
var _health: Health
var _targets: TargetSelector
var _melee: MeleeAttack
var _aim: Callable = Callable()
var _ui_blocking: bool = false
var _crosshair: CrosshairScript
var _minimap: MinimapScript
var _map_ui: MapUIScript
var _pause: PauseMenuScript
var _journal: QuestJournalScript
var _hud_menu: HudMenuScript
var _map_def: WorldDef
var _map_task: int = -1
var _map_built: Array = []          # [MapData, scènes lues] rempli par la tâche (hors de l'objet HUD : le libérer reste possible)


func _ready() -> void:
	_crosshair = CrosshairScript.new()
	_crosshair.name = "Crosshair"
	add_child(_crosshair)
	move_child(_crosshair, 0)
	_minimap = MinimapScript.new()
	_minimap.name = "Minimap"
	add_child(_minimap)
	move_child(_minimap, 1)
	var fps := FpsCounterScript.new()   # réglage « show_fps »
	add_child(fps)
	move_child(fps, 2)
	_map_ui = MapUIScript.new()
	_map_ui.name = "MapUI"
	add_child(_map_ui)
	move_child(_map_ui, _death_screen.get_index())   # sous l'écran de mort et les options
	_journal = QuestJournalScript.new()
	_journal.name = "QuestJournal"
	add_child(_journal)
	move_child(_journal, _death_screen.get_index())
	_hud_menu = HudMenuScript.new()                    # au-dessus des panneaux : cliquable dès que le curseur est libre
	add_child(_hud_menu)
	move_child(_hud_menu, _death_screen.get_index())
	_hud_menu.menu_pressed.connect(_open_menu)
	_hud_menu.hidden_when = _book_ui.is_blocking               # le livre complet occupe tout l'écran
	move_child($QuestLog, _book_ui.get_index())               # résumé des quêtes sous le livre complet, pas dessus
	_pause = PauseMenuScene.instantiate() as PauseMenuScript
	_pause.name = "PauseMenu"
	add_child(_pause)
	move_child(_pause, _death_screen.get_index())    # idem : les Options ouvertes depuis la pause passent dessus
	_pause.bind_options(_options_menu)
	_pause.panel_requested.connect(_toggle_panel)
	_book_ui.attach_quick_bar(_quick_bar)   # livre complet : la barre rapide reste découverte et accepte les dépôts (§9.4)
	_load_map()
	_on_ui_blocking_changed(Events.is_ui_blocking())
	Events.ui_blocking_changed.connect(_on_ui_blocking_changed)
	Game.local_player_ready.connect(_on_local_player_ready)
	Game.player_despawned.connect(_on_player_despawned)
	var p := Game.get_local_player()
	if p != null:
		_on_local_player_ready(p)


func _unhandled_input(event: InputEvent) -> void:
	if _handle_input(event):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _map_task >= 0 and WorkerThreadPool.is_task_completed(_map_task):
		_finish_map_task()


func _exit_tree() -> void:
	if _map_task >= 0:
		_finish_map_task()


# --- Carte ---------------------------------------------------------------------------------------

## Carte du WorldDef courant : déjà calculée (cache) ou calculée hors du fil principal (~1 à 3 s pour l'île).
func _load_map() -> void:
	set_process(false)
	_map_def = Db.world()
	if _map_def == null:
		push_error("HUD : WorldDef introuvable, carte et mini-carte vides")
		return
	var data := MapData.cached(_map_def)
	if data != null:
		_set_map_data(data)
		return
	_map_built = []
	_map_task = WorkerThreadPool.add_task(Callable(get_script(), &"_build_map").bind(_map_def, _map_built), false, "map_image")
	set_process(true)


## Statique : la tâche ne s'exécute pas sur l'objet HUD (un objet en cours d'appel dans un fil ne peut être libéré).
## Image d'abord, puis les PNJ / spawners / points de récolte lus dans les scènes de sites (même tâche, un seul fil).
## Les scènes lues sont rendues dans out[1] : leur dernière référence tombe sur le fil principal (_finish_map_task),
## jamais dans la tâche (libérer matériaux et maillages hors du fil principal concourt avec le serveur de rendu).
static func _build_map(def: WorldDef, out: Array) -> void:
	var data := MapData.build(def)
	var scenes: Array[PackedScene] = []
	if data != null:
		data.points = MapPoints.scan(def, scenes)
	out.append(data)
	out.append(scenes)


func _finish_map_task() -> void:
	WorkerThreadPool.wait_for_task_completion(_map_task)
	_map_task = -1
	set_process(false)
	var data: MapData = _map_built[0] if not _map_built.is_empty() else null
	_map_built = []   # scènes des sites relâchées ici, sur le fil principal
	if data == null:
		push_error("HUD : calcul de la carte échoué")
		return
	MapData.store_cache(_map_def, data)
	_set_map_data(data)


func _set_map_data(data: MapData) -> void:
	_minimap.set_map_data(data)
	_map_ui.set_map_data(data)
	($QuestLog as QuestLogScript).set_map_data(data)


func _track_on_maps(node: Node3D, heading: Callable) -> void:
	_minimap.track(node, heading)
	_map_ui.track(node, heading)


# --- Liaison au joueur local ---------------------------------------------------------------------

func _on_local_player_ready(p: Player) -> void:
	if p == null:
		push_error("HUD : local_player_ready reçu avec un joueur nul")
		return
	if not p.is_node_ready():
		await p.ready
	_player = p
	_bind_parts(p.book, p.equipment, p.health, p.target_selector, p.melee, p.get_aim, p.request_respawn)
	var rig := p.camera_rig
	_track_on_maps(p, func() -> float: return rig.yaw)


func _on_player_despawned(peer_id: int) -> void:
	if _player != null and is_instance_valid(_player) and peer_id == _player.peer_id:
		_player = null
		_bind_parts(null, null, null, null, null, Callable(), Callable())
		_track_on_maps(null, Callable())


## Relie le HUD aux composants du joueur local (séparés pour que les tests passent des doublures).
func _bind_parts(book: Book, equipment: Equipment, health: Health, targets: TargetSelector, melee: MeleeAttack,
		aim: Callable, respawn: Callable) -> void:
	if _book != null and _book.open_changed.is_connected(_on_book_open_changed):
		_book.open_changed.disconnect(_on_book_open_changed)
	_book = book
	_health = health
	_targets = targets
	_melee = melee
	_aim = aim
	if _book != null:
		_book.open_changed.connect(_on_book_open_changed)
	_quick_bar.bind(book, equipment, health)
	_book_ui.bind(book, equipment)
	_death_screen.bind(respawn)
	_crosshair.set_combat(_book != null and _book.is_open)


func _on_book_open_changed(open: bool) -> void:
	_crosshair.set_combat(open)


func _on_ui_blocking_changed(blocking: bool) -> void:
	_ui_blocking = blocking
	_crosshair.visible = not blocking


# --- Entrées -------------------------------------------------------------------------------------

## Traite une entrée du joueur local ; vrai si elle est consommée.
func _handle_input(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	if event.is_action_pressed(&"ui_cancel"):
		_on_cancel()
		return true
	if _book == null or _death_screen.is_open() or (_health != null and _health.is_dead()):
		return false
	for action: StringName in [&"map_toggle", &"quest_log_toggle", &"book_browse"]:
		if event.is_action_pressed(action):
			return _toggle_panel(action)
	if _ui_blocking or _book_ui.is_blocking():
		return false                                 # curseur libre : entrées de jeu coupées
	if event.is_action_pressed(&"book_toggle"):
		_book.request_set_open(not _book.is_open)
		return true
	if _book.is_open:
		for i in range(SLOT_ACTIONS.size()):
			if event.is_action_pressed(SLOT_ACTIONS[i]):
				_book.use_slot(i)
				return true
		if event.is_action_pressed(&"card_use"):
			_book.use_slot(_book.selected_slot)
			return true
		if event.is_action_pressed(&"card_next"):
			_book.select_step(1)
			return true
		if event.is_action_pressed(&"card_prev"):
			_book.select_step(-1)
			return true
		return false
	if event.is_action_pressed(&"attack"):
		_attack()
		return true
	return false


## Ouvre ou ferme le panneau d'une action — touche ou bouton du menu pause, même chemin. Carte et journal : refusés
## (entrée consommée) si un autre panneau à curseur libre est ouvert ; livre complet : refusé (non consommé) par-dessus
## la carte, le journal ou les Options. Menu pause ouvert (non masqué par les Options) : le panneau s'ouvre, puis la
## pause se ferme — la source &"pause" n'est rendue qu'après, le curseur ne repasse pas au jeu entre les deux.
func _toggle_panel(action: StringName) -> bool:
	if _book == null or _death_screen.is_open() or (_health != null and _health.is_dead()):
		return false
	var from_hub := _pause.is_open() and not _pause.is_suspended()
	var can_open := from_hub or not (_ui_blocking or _book_ui.is_blocking())
	var opened := false
	match action:
		&"map_toggle":
			if _map_ui.is_open():
				_map_ui.close()
			elif can_open:
				_map_ui.open()
				opened = true
		&"quest_log_toggle":
			if _journal.is_open():
				_journal.close()
			elif can_open:
				_journal.open()
				opened = true
		&"book_browse":
			if _map_ui.is_open() or _journal.is_open() or bool(_options_menu.call(&"is_open")):
				return false
			_book_ui.toggle_browse()
			opened = _book_ui.is_browsing()
		_:
			push_error("HUD._toggle_panel : action de panneau inconnue « %s »" % action)
			return false
	if from_hub and opened:
		_pause.close()
	return true


## Bouton « Menu » du HUD (cliquable quand le curseur est libre) : ferme le panneau ouvert et ouvre le menu pause, sans
## rendre le curseur au jeu entre les deux (source &"hud_menu" tenue le temps du passage).
func _open_menu() -> void:
	if _death_screen.is_open() or _pause.is_open():
		return
	var busy := _ui_blocking or _book_ui.is_blocking()
	Events.set_ui_blocking(&"hud_menu", true)
	if busy:
		Events.ui_close_requested.emit()
	_pause.open()
	Events.set_ui_blocking(&"hud_menu", false)


func _attack() -> void:
	if _melee == null:
		push_warning("HUD : attaque demandée sans MeleeAttack lié")
		return
	var aim: Dictionary = _aim.call() if _aim.is_valid() else {}
	if not aim.has("dir"):
		push_warning("HUD : visée indisponible (Player.get_aim sans « dir »), attaque ignorée")
		return
	var target_id := _targets.get_target_net_id() if _targets != null else 0
	_melee.request_attack(aim["dir"], target_id)


## Arbitre d'Échap, ARCHI §8.1 : (1) panneau à curseur libre (dont la grande carte et le journal) → ui_close_requested ;
## (2) cible → abandon ; (3) livre ouvert → fermeture ; (4) sinon → menu pause. L'écran de mort ne se ferme pas sur Échap. Le menu pause est
## un panneau à curseur libre : Échap le referme par l'étape (1).
func _on_cancel() -> void:
	if _death_screen.is_open():
		return
	if _ui_blocking or _book_ui.is_blocking():
		Events.ui_close_requested.emit()
		return
	if _targets != null and _targets.get_target() != null:
		_targets.clear()
		return
	if _book != null and _book.is_open:
		_book.request_set_open(false)
		return
	_pause.open()
