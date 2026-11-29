# Rôle : persistance JSON du monde et des joueurs dans user:// (autoload Save) — ARCHI §4.7, §16.
# Exécution : SERVEUR uniquement.
# Fichiers : <save_dir>/world.json ({"v", "world": WorldState, "time_of_day"}) et
# <save_dir>/players/<token>.json ({"v", "player": Player.to_dict, "quests": Quests.to_dict}).
# Écriture atomique (fichier .tmp puis renommage). Fichier illisible ou de version inconnue : renommé .broken,
# push_error avec le chemin, joueur neuf (ou monde neuf). Identifiant de carte inconnu : écarté avec push_warning.
# La conversion JSON (Vector3, StringName, clés non texte) est dans systems/save/save_json.gd.
extends Node

const VERSION := 1
const AUTOSAVE_INTERVAL_S := 60.0
const DEFAULT_SAVE_DIR := "user://saves/default"

const _Json := preload("res://systems/save/save_json.gd")

## Dossier de sauvegarde ; remplaçable (tests).
var save_dir: String = DEFAULT_SAVE_DIR

var _timer: Timer


func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = AUTOSAVE_INTERVAL_S
	_timer.one_shot = false
	_timer.autostart = true
	_timer.timeout.connect(_on_autosave)
	add_child(_timer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and Net.is_active() and Net.is_server():
		save_all()


## SERVEUR, au démarrage de session. Sans fichier : monde neuf.
func load_world() -> void:
	if not Net.is_server():
		push_error("Save.load_world appelé hors serveur")
		return
	var path := _world_path()
	var d := _read_file(path)
	if d.is_empty():
		return
	var world: Variant = d.get("world", {})
	if not world is Dictionary:
		_quarantine(path, "clé 'world' invalide")
		return
	WorldState.from_dict(world as Dictionary)
	if d.has("time_of_day"):
		Game.set_time_of_day(float(d["time_of_day"]))


## SERVEUR. Faux = aucun fichier exploitable → nouveau joueur → cartes de départ.
func load_player(peer_id: int) -> bool:
	if not Net.is_server():
		push_error("Save.load_player(%d) appelé hors serveur" % peer_id)
		return false
	var player := Game.get_player(peer_id)
	if player == null:
		push_error("Save.load_player(%d) : joueur absent" % peer_id)
		return false
	var path := _player_path(peer_id)
	if path == "":
		return false
	var d := _read_file(path)
	if d.is_empty():
		return false
	var pd: Variant = d.get("player")
	if not pd is Dictionary:
		_quarantine(path, "clé 'player' invalide")
		return false
	var data := (pd as Dictionary).duplicate(true)
	_drop_unknown_cards(data, path)
	# Ordre livre → équipement → PV bornés → position : garanti par Player.from_dict.
	player.from_dict(data)
	var quests: Variant = d.get("quests", {})
	if quests is Dictionary:
		Quests.from_dict(peer_id, quests as Dictionary)
	else:
		push_warning("Save.load_player(%d) : clé 'quests' invalide dans %s, quêtes vides" % [peer_id, path])
		Quests.from_dict(peer_id, {})
	return true


## SERVEUR.
func save_player(peer_id: int) -> void:
	if not Net.is_server():
		push_error("Save.save_player(%d) appelé hors serveur" % peer_id)
		return
	var player := Game.get_player(peer_id)
	if player == null:
		push_error("Save.save_player(%d) : joueur absent" % peer_id)
		return
	var path := _player_path(peer_id)
	if path == "":
		return
	_write_file(path, {"v": VERSION, "player": player.to_dict(), "quests": Quests.to_dict(peer_id)})


## Auto toutes les 60 s, à la déconnexion, à la fermeture.
func save_all() -> void:
	if not Net.is_server():
		push_error("Save.save_all appelé hors serveur")
		return
	if not Net.is_active():
		return
	_write_file(_world_path(), {"v": VERSION, "world": WorldState.to_dict(), "time_of_day": Game.time_of_day()})
	for p: Player in Game.get_players():
		save_player(p.peer_id)


# --- Interne --------------------------------------------------------------------------------------

func _on_autosave() -> void:
	if Net.is_active() and Net.is_server():
		save_all()


func _world_path() -> String:
	return save_dir.path_join("world.json")


## "" + push_error si le pair n'a pas de jeton exploitable comme nom de fichier.
func _player_path(peer_id: int) -> String:
	var token := String(Net.get_peer_info(peer_id).get("token", ""))
	if token == "" or not token.is_valid_filename() or token.contains("."):
		push_error("Save : jeton absent ou invalide pour le pair %d, sauvegarde impossible" % peer_id)
		return ""
	return save_dir.path_join("players").path_join(token + ".json")


## Dictionnaire décodé du fichier ; {} si absent (silencieux) ou inexploitable (renommé .broken + push_error).
func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Save : lecture impossible de %s (erreur %d)" % [path, FileAccess.get_open_error()])
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		_quarantine(path, "JSON illisible")
		return {}
	var d := _Json.decode(parsed) as Dictionary
	if int(d.get("v", -1)) != VERSION:
		_quarantine(path, "version inconnue (%s)" % [d.get("v")])
		return {}
	return d


## Renomme path en path.broken (écrase un .broken précédent) et le signale.
func _quarantine(path: String, reason: String) -> void:
	var broken := path + ".broken"
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_broken := ProjectSettings.globalize_path(broken)
	if FileAccess.file_exists(broken):
		DirAccess.remove_absolute(abs_broken)
	var err := DirAccess.rename_absolute(abs_path, abs_broken)
	if err != OK:
		push_error("Save : fichier inexploitable %s (%s) ; renommage en .broken impossible (erreur %d)" % [path, reason, err])
		return
	push_error("Save : fichier inexploitable %s (%s), renommé en %s" % [path, reason, broken])


## Écriture atomique : <path>.tmp complet, puis renommage sur <path>.
func _write_file(path: String, data: Dictionary) -> bool:
	var dir_err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if dir_err != OK:
		push_error("Save : dossier %s impossible à créer (erreur %d)" % [path.get_base_dir(), dir_err])
		return false
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Save : écriture impossible de %s (erreur %d)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify(_Json.encode(data), "\t"))
	var write_err := f.get_error()
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_path := ProjectSettings.globalize_path(path)
	if write_err != OK:
		push_error("Save : écriture incomplète de %s (erreur %d)" % [tmp, write_err])
		DirAccess.remove_absolute(abs_tmp)
		return false
	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK and FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)
		err = DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		push_error("Save : renommage de %s vers %s impossible (erreur %d)" % [tmp, path, err])
		DirAccess.remove_absolute(abs_tmp)
		return false
	return true


## Écarte (push_warning nommant l'identifiant) les piles et favoris dont la carte est inconnue de Db.
## Db.card() journalise une erreur pour un identifiant inconnu : on teste donc contre la liste des cartes.
func _drop_unknown_cards(player_data: Dictionary, path: String) -> void:
	var book: Variant = player_data.get("book")
	if not book is Dictionary:
		return
	var known: Dictionary = {}
	for c: CardDef in Db.all_cards():
		if c != null:
			known[c.id] = true
	var b := book as Dictionary
	var stacks: Variant = b.get("stacks", [])
	if stacks is Array:
		var kept: Array = []
		for raw: Variant in stacks:
			if raw is Dictionary:
				var cid := StringName(str((raw as Dictionary).get("card_id", "")))
				if not known.has(cid):
					push_warning("Save : carte inconnue '%s' écartée (%s)" % [cid, path])
					continue
			kept.append(raw)
		b["stacks"] = kept
	var favs: Variant = b.get("favorites", [])
	if favs is Array:
		var kept_favs: Array = []
		for f: Variant in favs:
			var fid := StringName(str(f))
			if fid != &"" and not known.has(fid):
				push_warning("Save : favori inconnu '%s' écarté (%s)" % [fid, path])
				kept_favs.append("")
			else:
				kept_favs.append(f)
		b["favorites"] = kept_favs
