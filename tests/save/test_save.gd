# Rôle : tests de Save (T15, T20) — aller-retour complet du joueur et du monde, reprise à la reconnexion (pas de
# second don de départ, quête non répétable toujours faite), cartes inconnues écartées avec avertissement et copie
# .bak, fichiers corrompus renommés .broken, fichier illisible jamais écrasé (LoadResult.ERROR), joueur sauvegardé
# mort, aucun fichier temporaire restant, sauvegarde automatique, conversion JSON.
# Exécution : tests (pair hors-ligne = serveur, session solo sur le monde doublure de tests/net). Dossier de
# sauvegarde propre au processus (user://test_saves_<pid>_t15).
extends "res://tests/net/net_test_base.gd"

const SaveJson := preload("res://systems/save/save_json.gd")

## Propre au processus : plusieurs worktrees testent en même temps sur le même user://.
var _dir: String = "user://test_saves_%d_t15" % OS.get_process_id()
var _old_dir: String


func before_each() -> void:
	super.before_each()
	_old_dir = Save.save_dir
	Save.save_dir = _dir
	_wipe(_dir)
	capture_warnings()
	_register_content()


func after_each() -> void:
	await super.after_each()
	Game._server_time_offset = 0.0
	Save.save_dir = _old_dir
	WorldState.from_dict({})
	_wipe(_dir)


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
	var torch := _card(&"t15_torche", -1, 1)
	torch.use_mode = CardDef.UseMode.EQUIP
	torch.equip_slot = CardDef.Slot.WEAPON
	torch.weapon = WeaponDef.new()
	torch.lifetime_s = 300.0
	torch.lifetime_while_equipped = true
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
	var step := QuestObjective.new()
	step.text = "marcher"
	step.event = &"t15_pas"
	step.count = 5
	var walk := QuestDef.new()
	walk.id = &"t15_marche"
	walk.title = "Marche"
	walk.objectives = [step] as Array[QuestObjective]
	Db.register_test_def(walk)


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
	remove_dir_recursive(ProjectSettings.globalize_path(path))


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


func _player_file() -> String:
	var token := String(Net.get_peer_info(1)["token"])
	return _dir.path_join("players").path_join(token + ".json")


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
	assert_true(FileAccess.file_exists(_dir.path_join("world.json")))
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
	assert_eq(Save.load_player(1), Save.LoadResult.ABSENT, "aucun fichier : nouveau joueur")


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
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	end_expect_errors(1)   # R2 M5 : copie .bak signalée
	var p := _player()
	assert_eq(p.book.count_of(&"t15_ble"), 5, "le reste est chargé")
	assert_eq(p.book.count_of(&"t15_fantome"), 0)
	assert_true(warned(["t15_fantome"]), "avertissement nommant l'identifiant")
	assert_true(FileAccess.file_exists(path + ".bak"), "original copié en .bak avant d'écarter")
	assert_true(FileAccess.get_file_as_string(path + ".bak").contains("t15_fantome"), "la copie garde la carte écartée")
	await _leave()
	assert_false(FileAccess.get_file_as_string(path).contains("t15_fantome"), "la sauvegarde suivante l'a perdue…")
	assert_true(FileAccess.get_file_as_string(path + ".bak").contains("t15_fantome"), "… mais le .bak la garde")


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
	assert_eq(_files(_dir.path_join("players")).filter(func(f: String) -> bool: return f.ends_with(".json.broken")).size(), 1)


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
	var path := _dir.path_join("world.json")
	_write_text(path, "[1, 2")
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	end_expect_errors(1)
	assert_true(FileAccess.file_exists(path + ".broken"))


func test_no_temporary_file_left() -> void:
	assert_eq(Net.start_solo(), OK)
	Save.save_all()
	Save.save_all()
	var files := _files(_dir)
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

# --- T20 (R2 S1, S2, M5, M6 ; R3 10, 22) ----------------------------------------------------------

## Rend impossible la mise à l'écart de path : un dossier non vide occupe path.broken (le renommage échoue).
func _block_broken(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path + ".broken"))
	_write_text((path + ".broken").path_join("garde.txt"), "occupé")


## R2 S1 : fichier joueur présent mais inutilisable (ni lisible ni déplaçable) → LoadResult.ERROR : joueur neuf pour
## la session, prévenu, et son fichier n'est jamais écrasé ; une fois l'obstacle levé, tout reprend normalement.
func test_unusable_player_file_never_overwritten() -> void:
	assert_eq(Net.start_solo(), OK)
	_player().book.add_card(&"t15_ble", 4)
	var path := await _leave()
	_write_text(path, "{ sauvegarde abîmée")
	_block_broken(path)
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	end_expect_errors(1)
	assert_eq(FileAccess.get_file_as_string(path), "{ sauvegarde abîmée", "fichier intact")
	assert_eq(_player().book.count_of(&"t15_depart"), 1, "joueur neuf pour cette session")
	assert_true(toasts.any(func(t: String) -> bool: return t.contains("illisible")), "joueur prévenu : %s" % [toasts])
	_player().book.add_card(&"t15_ble", 9)
	Save.save_all()
	Save.save_player(1)
	await _leave()
	assert_eq(FileAccess.get_file_as_string(path), "{ sauvegarde abîmée", "aucune sauvegarde ne l'a écrasé")
	assert_true(warned([path, "non écrit"]), "écriture refusée journalisée")
	_wipe(path + ".broken")
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	end_expect_errors(1)
	assert_eq(FileAccess.get_file_as_string(path + ".broken"), "{ sauvegarde abîmée", "mis à l'écart une fois possible")
	await _leave()
	assert_true(_read_json(path).has("player"), "les sauvegardes reprennent")


## R2 S1 : idem pour world.json : Save.load_world → ERROR, monde neuf, world.json jamais écrasé.
func test_unusable_world_file_never_overwritten() -> void:
	assert_eq(Net.start_solo(), OK)
	await _leave()
	var path := _dir.path_join("world.json")
	_write_text(path, "[1, 2")
	_block_broken(path)
	begin_expect_errors()
	assert_eq(Net.start_solo(), OK)
	assert_eq(Save.load_world(), Save.LoadResult.ERROR)
	end_expect_errors(2)
	WorldState.set_state(&"t15_porte", {"ouverte": true})
	Save.save_all()
	assert_eq(FileAccess.get_file_as_string(path), "[1, 2", "world.json jamais écrasé")
	assert_true(FileAccess.file_exists(_player_file()), "le joueur, lui, est sauvegardé")
	await _leave()
	assert_eq(FileAccess.get_file_as_string(path), "[1, 2")
	assert_true(warned([path, "non écrit"]))
	_wipe(path + ".broken")


## R2 S2 / R3 10 : déconnecté mort (écran de mort ouvert) → reconnecté au cimetière de last_town, PV pleins, puis
## mort et réapparition toujours possibles (aucun état « en attente » fantôme).
func test_player_saved_dead_comes_back_at_cemetery_full_hp() -> void:
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	var info := DamageInfo.new()
	info.amount = 1.0e6
	p.health.apply_damage(info)
	assert_true(p.health.is_dead(), "précondition : mort")
	await _reconnect()
	p = _player()
	assert_false(p.health.is_dead(), "jamais bloqué mort")
	assert_eq(p.health.hp, p.health.max_hp, "PV pleins")
	var grave := Game.get_world().get_respawn_position(p.last_town, &"cemetery")
	assert_true(Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(grave.x, grave.z)) < 0.5,
			"au cimetière de %s : %s vs %s" % [p.last_town, p.global_position, grave])
	p.health.apply_damage(info)
	p.request_respawn(&"cemetery")
	assert_false(p.health.is_dead(), "nouvelle mort, réapparition normale")


## R2 M6 : livre absent ou invalide → fichier mis à l'écart, joueur neuf (pas un livre vide sur la vraie sauvegarde).
func test_missing_or_invalid_book_quarantined_new_player() -> void:
	for bad: Variant in [null, "pas un livre"]:
		assert_eq(Net.start_solo(), OK)
		_player().book.add_card(&"t15_ble", 3)
		var path := await _leave()
		var d := _read_json(path)
		if bad == null:
			(d["player"] as Dictionary).erase("book")
		else:
			d["player"]["book"] = bad
		_write_text(path, JSON.stringify(d))
		begin_expect_errors()
		assert_eq(Net.start_solo(), OK)
		end_expect_errors(1)
		assert_true(FileAccess.file_exists(path + ".broken"), "mis à l'écart (%s)" % [bad])
		assert_eq(_player().book.count_of(&"t15_depart"), 1, "joueur neuf : cartes de départ")
		assert_eq(_player().book.count_of(&"t15_ble"), 0)
		await _leave()


## R3 22 : un .tmp orphelin (écriture interrompue) est ignoré à la lecture et remplacé à l'écriture suivante.
func test_orphan_tmp_ignored_and_replaced() -> void:
	assert_eq(Net.start_solo(), OK)
	_player().book.add_card(&"t15_ble", 6)
	var path := await _leave()
	_write_text(path + ".tmp", "{ écriture interrompue")
	_write_text(_dir.path_join("world.json.tmp"), "[")
	assert_eq(Net.start_solo(), OK)
	assert_eq(_player().book.count_of(&"t15_ble"), 6, "le vrai fichier est lu, le .tmp ignoré")
	Save.save_all()
	for f: String in _files(_dir):
		assert_false(f.ends_with(".tmp"), "fichier temporaire restant : %s" % f)


## R3 22 : sauvegarde automatique (minuterie de 60 s répétée) : tout est écrit en session, rien hors session.
func test_autosave_timer_saves_everything() -> void:
	var timer := Save._timer
	assert_not_null(timer)
	assert_eq(timer.wait_time, Save.AUTOSAVE_INTERVAL_S)
	assert_false(timer.one_shot, "répétée")
	assert_false(timer.is_stopped(), "démarrée")
	assert_eq(Net.start_solo(), OK)
	_player().book.add_card(&"t15_ble", 2)
	assert_false(FileAccess.file_exists(_player_file()), "précondition : rien d'écrit")
	timer.timeout.emit()
	assert_true(FileAccess.file_exists(_player_file()), "joueur écrit")
	assert_true(FileAccess.file_exists(_dir.path_join("world.json")), "monde écrit")
	await _leave()
	_wipe(_dir)
	timer.timeout.emit()
	assert_true(_files(_dir).is_empty(), "hors session : aucune écriture")


## R3 22 : save_all écrit chaque joueur dans son fichier, et chacun se recharge depuis le sien.
func test_save_all_writes_every_player() -> void:
	assert_eq(Net.start_solo(), OK)
	var p2 := (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	p2.name = "2"
	Net._peers[2] = {"name": "deux", "token": "t15deux"}
	Game.get_world().get_node("Players").add_child(p2)
	Game._register_player(p2)
	p2.set_physics_process(false)
	_player().book.add_card(&"t15_ble", 1)
	begin_expect_errors()   # le pair 2 n'existe pas en session hors-ligne : les RPC de son livre échouent
	p2.book.add_card(&"t15_ble", 7)
	Save.save_all()
	var f2 := _dir.path_join("players").path_join("t15deux.json")
	assert_true(FileAccess.file_exists(_player_file()), "joueur 1 écrit")
	assert_true(FileAccess.file_exists(f2), "joueur 2 écrit")
	p2.book.remove_card(&"t15_ble", 7)
	assert_eq(Save.load_player(2), Save.LoadResult.OK)
	end_expect_errors(0)
	assert_eq(p2.book.count_of(&"t15_ble"), 7, "joueur 2 rechargé depuis son fichier")
	assert_eq(_player().book.count_of(&"t15_ble"), 1, "joueur 1 inchangé")


## R3 22 : progression partielle d'un objectif (3/5) conservée à la reconnexion.
func test_partial_objective_progress_survives() -> void:
	assert_eq(Net.start_solo(), OK)
	assert_true(Quests.start_quest(1, &"t15_marche"))
	for i in range(3):
		Events.emit_game(&"t15_pas", 1, {})
	assert_eq(Quests.get_progress(1, &"t15_marche"), [3] as Array[int])
	await _reconnect()
	assert_eq(Quests.get_progress(1, &"t15_marche"), [3] as Array[int], "3/5 conservé")
	assert_eq(Quests.get_state(1, &"t15_marche"), &"active")
	for i in range(2):
		Events.emit_game(&"t15_pas", 1, {})
	assert_eq(Quests.get_state(1, &"t15_marche"), &"done", "terminée après les 2 pas restants")


## R2 S3 / R3 22 : rest_site et last_town d'un site supprimé du contenu : écartés avec avertissement.
func test_deleted_sites_dropped_on_load() -> void:
	assert_eq(Net.start_solo(), OK)
	_player().rest_site = TOWN2
	var path := await _leave()
	var d := _read_json(path)
	d["player"]["rest_site"] = "t15_ville_rasee"
	d["player"]["last_town"] = "t15_port_englouti"
	_write_text(path, JSON.stringify(d))
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	assert_eq(p.rest_site, &"", "plus de taverne de repos")
	assert_eq(p.last_town, TOWN, "dernière ville = ville d'apparition")
	assert_true(warned(["rest_site", "t15_ville_rasee"]))
	assert_true(warned(["last_town", "t15_port_englouti"]))


## Torche (ne brûle qu'en main) : celle en main est sauvegardée avec son temps restant (instantané) et le temps
## passé hors ligne ne compte pas ; celle rangée reste figée. Les deux rechargées telles quelles.
func test_torch_time_survives_reconnection_without_offline_burn() -> void:
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	p.book.add_card(&"t15_torche", 2)
	var uids: Array[int] = []
	for st: CardStack in p.book.get_stacks():
		if st.card_id == &"t15_torche":
			uids.append(st.uid)
	uids.sort()
	assert_true(p.equipment.toggle(uids[0]))
	Game._server_time_offset += 100.0
	var path := await _leave()
	var saved := JSON.stringify(_read_json(path))
	assert_true(saved.contains("left_s"), "nouveau format : temps restant écrit")
	Game._server_time_offset += 3600.0                 # une heure hors ligne
	assert_eq(Net.start_solo(), OK)
	p = _player()
	var now := Game.server_time()
	assert_true(p.equipment.is_equipped(uids[0]), "torche toujours en main")
	var lit := p.book.get_stack(uids[0])
	assert_false(lit.is_paused(), "rallumée au chargement")
	assert_true(absf(lit.time_left(now) - 200.0) < 1.0, "200 s restantes, heure hors ligne non comptée (%s)" % lit.time_left(now))
	var stowed := p.book.get_stack(uids[1])
	assert_true(stowed.is_paused(), "torche rangée : figée")
	assert_eq(stowed.time_left(now), 300.0)


## Ancienne sauvegarde (sans left_s, torche décomptée depuis l'obtention) : au chargement, le temps restant est
## calculé à cet instant et figé (torche rangée) ; une torche déjà consumée n'a jamais un temps négatif : elle
## disparaît à la minuterie suivante.
func test_old_save_torch_keeps_time_left_at_load() -> void:
	assert_eq(Net.start_solo(), OK)
	_player().book.add_card(&"t15_ble", 2)
	var path := await _leave()
	var d := _read_json(path)
	var now := Game.server_time()
	var stacks: Array = d["player"]["book"]["stacks"]
	stacks.append({"uid": 801, "card_id": "t15_torche", "count": 1, "charges_left": 0, "expires_at": now + 150.0, "in_page": false})
	stacks.append({"uid": 802, "card_id": "t15_torche", "count": 1, "charges_left": 0, "expires_at": now - 20.0, "in_page": false})
	_write_text(path, JSON.stringify(d))
	assert_eq(Net.start_solo(), OK)
	var p := _player()
	var kept := p.book.get_stack(801)
	assert_not_null(kept, "ancienne torche chargée")
	if kept != null:
		assert_true(kept.is_paused(), "figée (rangée)")
		assert_true(absf(kept.left_s - 150.0) < 2.0, "temps restant calculé au chargement (%s)" % kept.left_s)
	var burnt := p.book.get_stack(802)
	if burnt != null:
		assert_false(burnt.is_paused(), "consumée : aucun temps figé")
		assert_eq(burnt.time_left(Game.server_time()), 0.0, "jamais négatif")
	Game._server_time_offset += 1000.0
	p.book._check_expired()
	assert_null(p.book.get_stack(802), "la consumée disparaît")
	assert_not_null(p.book.get_stack(801), "la rangée reste, même 1000 s plus tard")
	assert_eq(p.book.count_of(&"t15_ble"), 2, "le reste du livre est intact")
