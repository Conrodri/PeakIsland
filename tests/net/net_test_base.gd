# Rôle : base commune des tests de T1 (session, entités, horloge, contexte) — monde de test construit en code,
# profil isolé, enregistrement des signaux de Net, Game et Events, nettoyage de session après chaque test.
# Exécution : tests (pair hors-ligne, serveur). Pas de méthode test_* ici : le lanceur ne collecte que test_*.gd.
extends TestCase

const TEST_PROFILE := "user://test_net_profile.cfg"
const TEST_SAVE_DIR := "user://test_saves"   # les sessions de test ne touchent jamais aux vraies sauvegardes
const FAKE_WORLD := "res://tests/net/fake_world.tscn"
const FAKE_ENTITY := "res://tests/net/fake_entity.tscn"
const TOWN := &"t1_ville_depart"
const TOWN2 := &"t1_ville_deux"
const CAMP := &"t1_camp"
const DAY_LENGTH := 100.0
const NIGHT_FRACTION := 0.3

var started: Array[bool] = []
var ended: Array[String] = []
var spawned: Array[int] = []
var despawned: Array[int] = []
var local_ready: Array[int] = []
var game_events: Array[Dictionary] = []
var toasts: Array[String] = []
var trades: Array[Array] = []


func before_each() -> void:
	Net._profile_path = TEST_PROFILE
	Net._forget_profile()
	Save.save_dir = TEST_SAVE_DIR
	Db.register_test_def(make_world_def())
	Net.session_started.connect(_on_started)
	Net.session_ended.connect(_on_ended)
	Game.player_spawned.connect(_on_spawned)
	Game.player_despawned.connect(_on_despawned)
	Game.local_player_ready.connect(_on_local_ready)
	Events.game_event.connect(_on_game_event)
	Events.toast.connect(_on_toast)
	Events.trade_open_requested.connect(_on_trade)


func after_each() -> void:
	if Net.is_active():
		Net.leave()
	Game._world_scene_path = Game.WORLD_SCENE_PATH
	Net._profile_path = Net.PROFILE_PATH
	Net._forget_profile()
	if FileAccess.file_exists(TEST_PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE))
	await wait_frames(2)   # libération effective du monde mis en file
	_remove_dir_recursive(ProjectSettings.globalize_path(TEST_SAVE_DIR))
	Save.save_dir = Save.DEFAULT_SAVE_DIR


func _remove_dir_recursive(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	for sub: String in DirAccess.get_directories_at(abs_path):
		_remove_dir_recursive(abs_path.path_join(sub))
	for f: String in DirAccess.get_files_at(abs_path):
		DirAccess.remove_absolute(abs_path.path_join(f))
	DirAccess.remove_absolute(abs_path)


func make_world_def() -> WorldDef:
	var def := WorldDef.new()
	def.seed = 7
	def.spawn_site = TOWN
	def.day_length_s = DAY_LENGTH
	def.night_fraction = NIGHT_FRACTION
	var biome := BiomeDef.new()
	biome.id = &"t1_biome"
	biome.chunk_rect = Rect2i(0, 0, 4, 4)
	biome.sites.append(make_site(TOWN, Vector2(60, 60), true))
	biome.sites.append(make_site(TOWN2, Vector2(200, 60), true))
	biome.sites.append(make_site(CAMP, Vector2(120, 200), false))
	def.biomes.append(biome)
	return def


func make_site(id: StringName, pos: Vector2, town: bool) -> SiteDef:
	var s := SiteDef.new()
	s.id = id
	s.display_name = String(id)
	s.position = pos
	s.is_town = town
	return s


func events_named(event: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in game_events:
		if e["event"] == event:
			out.append(e)
	return out


func _on_started(is_server: bool) -> void:
	started.append(is_server)


func _on_ended(reason: String) -> void:
	ended.append(reason)


func _on_spawned(player: Player) -> void:
	spawned.append(player.peer_id)


func _on_despawned(peer_id: int) -> void:
	despawned.append(peer_id)


func _on_local_ready(player: Player) -> void:
	local_ready.append(player.peer_id)


func _on_game_event(event: StringName, peer_id: int, payload: Dictionary) -> void:
	game_events.append({"event": event, "peer": peer_id, "payload": payload})


func _on_toast(text: String) -> void:
	toasts.append(text)


func _on_trade(station_id: StringName, station_net_id: StringName) -> void:
	trades.append([station_id, station_net_id])
