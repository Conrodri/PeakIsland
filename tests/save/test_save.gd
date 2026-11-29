# Rôle : tests de Save (T15) — aller-retour complet du joueur et du monde, reprise à la reconnexion (pas de second
# don de départ, quête non répétable toujours faite), cartes inconnues écartées avec avertissement, fichiers
# corrompus renommés .broken, aucun fichier temporaire restant, conversion JSON.
# Exécution : tests (pair hors-ligne = serveur, session solo sur le monde doublure de tests/net). Dossier de
# sauvegarde remplacé par user://test_saves.
extends "res://tests/net/net_test_base.gd"

const SAVE_DIR := "user://test_saves"
const SaveJson := preload("res://systems/save/save_json.gd")

var _old_dir: String
var _catcher: WarningCatcher


## Capture les push_warning (le lanceur ne compte que les erreurs).
class WarningCatcher extends Logger:
	var _mutex := Mutex.new()
	var _messages: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_messages.append("%s %s" % [code, rationale])
		_mutex.unlock()

	func messages() -> Array[String]:
		_mutex.lock()
		var out := _messages.duplicate()
		_mutex.unlock()
		return out


func before_each() -> void:
	super.before_each()
	_old_dir = Save.save_dir
	Save.save_dir = SAVE_DIR
	_wipe(SAVE_DIR)
	_catcher = WarningCatcher.new()
	OS.add_logger(_catcher)
	_register_content()


func after_each() -> void:
	OS.remove_logger(_catcher)
	await super.after_each()
	Save.save_dir = _old_dir
	WorldState.from_dict({})
	_wipe(SAVE_DIR)


# --- Contenu d'essai ------------------------------------------------------------------------------

func _register_content() -> void:
	var def := make_world_def()
	for entry: Array in [[&"t15_depart", 1]]:
		var ca := CardAmount.new()
		ca.card_id = entry[0]
		ca.count = entry[1]
		def.starting_cards.append(ca)
	Db.register_test_def(def)
	_card(&"t15_depart", -1, 1)
	_card(&"t15_page", 1500, 1)
	_card(&"t15_ble", -1, 99)
	var charged := _card(&"t15_potion", -1, 1)
	charged.use_mode = CardDef.UseMode.INSTANT
	charged.charges = 3
	var fresh := _card(&"t15_fraiche", -1, 1)
	fresh.lifetime_s = 1.0e6
	var helm := _card(&"t15_casque", -1, 1)
	helm.use_mode = CardDef.UseMode.EQUIP
	helm.equip_slot = CardDef.Slot.HEAD
	helm.stat_mods = {&"max_hp": 20.0}
	var prize := _card(&"t15_prime", -1, 1)
	prize.stack_max = 5
	var obj := QuestObjective.new()
	obj.text = "creuser"
	obj.event = &"t15_dig"
	obj.count = 1
	var give := GiveCardAction.new()
	give.card_id = &"t15_prime"
	give.count = 1
	var q := QuestDef.new()
	q.id = &"t15_tresor"
	q.title = "Trésor"
	q.objectives = [obj] as Array[QuestObjective]
	q.rewards = [give] as Array[Action]
	Db.register_test_def(q)


func _card(id: StringName, number: int, stack_max: int) -> CardDef:
	var c := CardDef.new()
	c.id = id
	c.number = number
	c.display_name = String(id)
	c.stack_max = stack_max
	Db.register_test_def(c)
	return c


# --- Aides ----------------------------------------------------------------------------------------

func _wipe(path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(path)
	var dir := DirAccess.open(abs_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_wipe(path.path_join(sub))
	for f in dir.get_files():
		DirAccess.remove_absolute(abs_path.path_join(f))
	DirAccess.remove_absolute(abs_path)


func _files(path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(ProjectSettings.globalize_path(path))
	if dir == null:
		return out
	for sub in dir.get_directories():
		for f in _files(path.path_join(sub)):
			out.append(sub + "/" + f)
	for f in dir.get_files():
		out.append(f)
	return out


## Forme canonique comparable (passe par JSON : entiers et flottants intégraux deviennent identiques).
func _norm(v: Variant) -> String:
	var text := JSON.stringify(SaveJson.encode(v), "", true)
	return JSON.stringify(JSON.parse_string(text), "", true)


func _player() -> Player:
	return Game.get_local_player()


## Redémarre une session solo avec le même profil (même jeton), sans effacer les sauvegardes.
func _reconnect() -> void:
	await _leave()
	assert_eq(Net.start_solo(), OK)


## Termine la session (save_all à la sortie) ; renvoie le chemin du fichier du joueur.
func _leave() -> String:
	var path := _player_file()
	Net.leave()
	await wait_frames(2)
	return path


func _warned(fragments: Array[String]) -> bool:
	for m: String in _catcher.messages():
		var all := true
		for f: String in fragments:
			if not m.contains(f):
				all = false
				break
		if all:
			return true
	return false


func _player_file() -> String:
	var token := String(Net.get_peer_info(1)["token"])
	return SAVE_DIR.path_join("players").path_join(token + ".json")


func _read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


# --- Tests ----------------------------------------------------------------------------------------

func test_full_round_trip_is_identical() -> void:
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	p.book.add_card(&"t15_page")
	p.book.add_card(&"t15_potion")
	p.book.add_card(&"t15_fraiche")
	p.book.add_card(&"t15_ble", 7)
	p.book.add_card(&"t15_casque")
	assert_true(p.equipment.toggle(p.book.uid_for_card(&"t15_casque")))
	assert_true(p.book._set_favorite(3, &"t15_potion"))
	p.book.completed = true
	p.rest_site = &"t1_ville_deux"
	p.last_town = &"t1_camp"
	p.global_position = Vector3(12.5, 3.25, -40.0)
	p.health.hp = p.health.max_hp - 7.0
	Quests.start_quest(1, &"t15_tresor")
	Events.emit_game(&"t15_dig", 1, {})
	WorldState.set_state(&"t15_porte", {"ouverte": true, "pos": Vector3(1, 2, 3)})
	Game.set_time_of_day(0.37)
	var before_player := _norm(p.to_dict())
	var before_quests := _norm(Quests.to_dict(1))
	var before_world := _norm(WorldState.to_dict())
	assert_true(before_player.contains("t15_casque"), "précondition : livre rempli")
	assert_eq(Quests.get_state(1, &"t15_tresor"), &"done")
	Save.save_all()
	assert_true(FileAccess.file_exists(_player_file()))
	assert_true(FileAccess.file_exists(SAVE_DIR.path_join("world.json")))
	# Reconnexion : on efface tout ce qui pourrait survivre en mémoire.
	Net.leave()
	await wait_frames(2)
	WorldState.from_dict({})
	assert_eq(Net.start_solo(), OK)
	p = _player()
	assert_eq(_norm(p.to_dict()), before_player, "joueur identique")
	assert_eq(_norm(Quests.to_dict(1)), before_quests, "quêtes identiques")
	assert_eq(_norm(WorldState.to_dict()), before_world, "monde identique")
	assert_eq(WorldState.get_state(&"t15_porte")["pos"], Vector3(1, 2, 3), "Vector3 conservé")
	assert_true(absf(Game.time_of_day() - 0.37) < 0.02, "heure du jour restaurée : %f" % Game.time_of_day())
	assert_true(p.book.completed)
	assert_eq(p.book.get_favorites()[3], &"t15_potion", "favoris identiques")
	assert_true(p.book.get_stack(p.book.uid_for_card(&"t15_page")).in_page, "page numérotée conservée")
	assert_true(p.equipment.is_equipped(p.book.uid_for_card(&"t15_casque")), "équipement conservé")
	assert_eq(p.rest_site, &"t1_ville_deux")
	assert_eq(p.last_town, &"t1_camp")
	assert_eq(p.book.get_stack(p.book.uid_for_card(&"t15_potion")).charges_left, 3)
	assert_true(p.book.get_stack(p.book.uid_for_card(&"t15_fraiche")).expires_at > 0.0, "expiration conservée")


func test_reconnection_does_not_regive_starting_cards_nor_redo_quest() -> void:
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	assert_eq(p.book.count_of(&"t15_depart"), 1, "première connexion : carte de départ donnée")
	Quests.start_quest(1, &"t15_tresor")
	Events.emit_game(&"t15_dig", 1, {})
	assert_eq(Quests.get_state(1, &"t15_tresor"), &"done")
	assert_eq(p.book.count_of(&"t15_prime"), 1)
	await _reconnect()
	p = _player()
	assert_eq(p.book.count_of(&"t15_depart"), 1, "reconnexion : pas de second don de départ")
	assert_eq(Quests.get_state(1, &"t15_tresor"), &"done", "quête non répétable toujours faite")
	assert_false(Quests.start_quest(1, &"t15_tresor"), "pas de nouveau départ de la quête")
	Events.emit_game(&"t15_dig", 1, {})
	assert_eq(p.book.count_of(&"t15_prime"), 1, "pas de seconde récompense")
	await _reconnect()
	assert_eq(_player().book.count_of(&"t15_depart"), 1, "deuxième reconnexion : toujours une seule carte")


func test_load_player_false_without_file() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_true(FileAccess.file_exists(_player_file()) == false)
	assert_false(Save.load_player(1), "aucun fichier : nouveau joueur")


func test_disconnect_saves_player() -> void:
	assert_eq(Net.start_solo(), OK)
	_player().book.add_card(&"t15_ble", 4)
	Game._on_peer_left(1)
	assert_true(FileAccess.file_exists(_player_file()), "déconnexion : fichier écrit")
	var saved := _read_json(_player_file())
	assert_eq(int(saved["v"]), 1)


func test_unknown_card_dropped_with_warning_rest_loaded() -> void:
	assert_eq(Net.start_solo(), OK)
	_player().book.add_card(&"t15_ble", 5)
	var path := await _leave()
	var d := _read_json(path)
	var stacks: Array = d["player"]["book"]["stacks"]
	stacks.append({"uid": 900, "card_id": "t15_fantome", "count": 1, "charges_left": 0, "expires_at": 0.0, "in_page": false})
	d["player"]["book"]["favorites"] = ["t15_fantome"]
	_write_text(path, JSON.stringify(d))
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	assert_eq(p.book.count_of(&"t15_ble"), 5, "le reste est chargé")
	assert_eq(p.book.count_of(&"t15_fantome"), 0)
	assert_true(_warned(["t15_fantome"]), "avertissement nommant l'identifiant")


func test_corrupt_file_renamed_broken_and_new_player() -> void:
	assert_eq(Net.start_solo(), OK)
	var path := await _leave()
	_write_text(path, "{ ceci n'est pas du json")
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	var n := end_expect_errors(1)
	assert_true(n >= 1)
	assert_true(FileAccess.file_exists(path + ".broken"), "fichier renommé en .broken")
	assert_eq(_player().book.count_of(&"t15_depart"), 1, "joueur neuf : cartes de départ")
	assert_eq(_files(SAVE_DIR.path_join("players")).filter(func(f: String) -> bool: return f.ends_with(".json.broken")).size(), 1)


func test_unknown_version_renamed_broken() -> void:
	assert_eq(Net.start_solo(), OK)
	var path := await _leave()
	var d := _read_json(path)
	d["v"] = 99
	_write_text(path, JSON.stringify(d))
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	end_expect_errors(1)
	assert_true(FileAccess.file_exists(path + ".broken"))
	assert_eq(_player().book.count_of(&"t15_depart"), 1)


func test_corrupt_world_file_renamed_broken() -> void:
	assert_eq(Net.start_solo(), OK)
	await _leave()
	var path := SAVE_DIR.path_join("world.json")
	_write_text(path, "[1, 2")
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	end_expect_errors(1)
	assert_true(FileAccess.file_exists(path + ".broken"))


func test_no_temporary_file_left() -> void:
	assert_eq(Net.start_solo(), OK)
	Save.save_all()
	Save.save_all()
	var files := _files(SAVE_DIR)
	assert_true(files.size() >= 2, "world.json et un joueur : %s" % [files])
	for f: String in files:
		assert_false(f.ends_with(".tmp"), "fichier temporaire restant : %s" % f)


func test_json_conversion() -> void:
	var src := {"pos": Vector3(1.5, -2, 3), "id": &"abc", "list": [&"x", 3, 2.5, "s", true, null],
			"by_int": {1: "a", 2: Vector3.ONE}, "nested": {"k": &"v"}}
	var text := JSON.stringify(SaveJson.encode(src))
	var back := SaveJson.decode(JSON.parse_string(text)) as Dictionary
	assert_eq(back["pos"], Vector3(1.5, -2, 3))
	assert_eq(typeof(back["id"]), TYPE_STRING_NAME)
	assert_eq(back["id"], &"abc")
	var list := back["list"] as Array
	assert_eq(typeof(list[0]), TYPE_STRING_NAME)
	assert_eq(typeof(list[1]), TYPE_INT)
	assert_eq(list[2], 2.5)
	assert_eq(list[5], null)
	assert_eq((back["by_int"] as Dictionary)[1], "a")
	assert_eq((back["by_int"] as Dictionary)[2], Vector3.ONE)
	assert_eq((back["nested"] as Dictionary)["k"], &"v")


## JSON rend les flottants entiers en entiers : PV, position et heure doivent revenir justes, entiers ou non.
func test_integer_valued_floats_survive_round_trip() -> void:
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	p.global_position = Vector3(100.0, 0.0, -40.0)
	var hp_int := floorf(p.health.max_hp)
	p.health.hp = hp_int
	Game.set_time_of_day(0.0)
	Save.save_all()
	Net.leave()
	await wait_frames(2)
	assert_eq(Net.start_solo(), OK)
	p = _player()
	assert_eq(p.global_position, Vector3(100.0, 0.0, -40.0), "position entière")
	assert_eq(typeof(p.health.hp), TYPE_FLOAT)
	assert_eq(p.health.hp, hp_int, "PV entiers")
	assert_eq(typeof(Game.time_of_day()), TYPE_FLOAT)
	# Dictionnaire brut décodé : JSON a rendu des int, Player.from_dict doit relire des float.
	var d := SaveJson.decode(JSON.parse_string(JSON.stringify(SaveJson.encode(
			{"position": [7.0, 2.5, -3.0], "hp": 33.0})))) as Dictionary
	assert_eq(typeof((d["position"] as Array)[0]), TYPE_INT, "précondition : JSON a rendu un entier")
	p.from_dict(d)
	assert_eq(p.global_position, Vector3(7.0, 2.5, -3.0))
	assert_eq(p.health.hp, minf(33.0, p.health.max_hp))
	assert_eq(typeof(p.health.hp), TYPE_FLOAT)
	Game.set_time_of_day(0.5)
	Save.save_all()
	Net.leave()
	await wait_frames(2)
	assert_eq(Net.start_solo(), OK)
	Save.load_world()
	assert_true(absf(Game.time_of_day() - 0.5) < 0.02, "heure non entière : %f" % Game.time_of_day())