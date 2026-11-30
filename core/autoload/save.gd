# Rôle : persistance JSON du monde et des joueurs dans user:// (autoload Save) — ARCHI §4.7, §16.
# Exécution : SERVEUR uniquement.
# Fichiers : <save_dir>/world.json ({"v", "world": WorldState, "time_of_day"}) et
# <save_dir>/players/<token>.json ({"v", "player": Player.to_dict, "quests": Quests.to_dict}).
# Écriture atomique (fichier .tmp puis renommage). Lecture en trois issues (LoadResult) : ABSENT (aucun fichier, ou
# fichier inexploitable — JSON, version, livre — mis à l'écart en .broken avec push_error) → joueur ou monde neuf ;
# OK ; ERROR (fichier présent mais impossible à ouvrir ou à mettre à l'écart) → push_error, le fichier est verrouillé :
# plus aucune écriture dessus pendant la session, la vraie sauvegarde n'est jamais écrasée. Carte inconnue : écartée
# avec push_warning, original copié en .bak (push_error).
# La conversion JSON (Vector3, StringName, clés non texte) est dans systems/save/save_json.gd.
extends Node

const VERSION := 1
const AUTOSAVE_INTERVAL_S := 60.0
const DEFAULT_SAVE_DIR := "user://saves/default"

const _Json := preload("res://systems/save/save_json.gd")

## Dossier de sauvegarde ; remplaçable (tests).
var save_dir: String = DEFAULT_SAVE_DIR

## Issue d'une lecture de sauvegarde.
enum LoadResult { ABSENT, OK, ERROR }

var _timer: Timer
var _locked: Dictionary = {}   # chemin → raison : fichier présent mais inutilisable, jamais écrasé (vidé à la relecture)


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


## SERVEUR, au démarrage de session. ABSENT : monde neuf. ERROR : monde neuf, world.json verrouillé (jamais écrasé).
func load_world() -> LoadResult:
	if not Net.is_server():
		push_error("Save.load_world appelé hors serveur")
		return LoadResult.ERROR
	var path := _world_path()
	var r := _read_file(path)
	if r["result"] != LoadResult.OK:
		return r["result"]
	var d: Dictionary = r["data"]
	var world: Variant = d.get("world", {})
	if not world is Dictionary:
		return _quarantine(path, "clé 'world' invalide")
	WorldState.from_dict(world as Dictionary)
	if d.has("time_of_day"):
		Game.set_time_of_day(float(d["time_of_day"]))
	return LoadResult.OK


## SERVEUR. OK = joueur chargé. ABSENT = aucun fichier exploitable (un fichier inexploitable — JSON, version, livre
## absent ou invalide — est mis à l'écart en .broken) → nouveau joueur → cartes de départ. ERROR = fichier présent
## mais illisible (ou jeton inutilisable) : nouveau joueur pour cette session, rien n'est écrit sur son fichier.
func load_player(peer_id: int) -> LoadResult:
	if not Net.is_server():
		push_error("Save.load_player(%d) appelé hors serveur" % peer_id)
		return LoadResult.ERROR
	var player := Game.get_player(peer_id)
	if player == null:
		push_error("Save.load_player(%d) : joueur absent" % peer_id)
		return LoadResult.ERROR
	var path := _player_path(peer_id)
	if path == "":
		return LoadResult.ERROR
	var r := _read_file(path)
	if r["result"] != LoadResult.OK:
		return r["result"]
	var d: Dictionary = r["data"]
	var pd: Variant = d.get("player")
	if not pd is Dictionary:
		return _quarantine(path, "clé 'player' invalide")
	if not (pd as Dictionary).get("book") is Dictionary:
		return _quarantine(path, "livre absent ou invalide")
	var data := (pd as Dictionary).duplicate(true)
	var dropped := _drop_unknown_cards(data, path)
	if dropped > 0:
		_backup(path, "%d carte(s) ou favori(s) inconnu(s) écarté(s)" % dropped)
	# Ordre livre → équipement → PV bornés → position : garanti par Player.from_dict.
	player.from_dict(data)
	var quests: Variant = d.get("quests", {})
	if quests is Dictionary:
		Quests.from_dict(peer_id, quests as Dictionary)
	else:
		push_warning("Save.load_player(%d) : clé 'quests' invalide dans %s, quêtes vides" % [peer_id, path])
		Quests.from_dict(peer_id, {})
	return LoadResult.OK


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


## {"result": LoadResult, "data": dictionnaire décodé (OK seulement)}. Absent : ABSENT, silencieux. Impossible à
## ouvrir : ERROR (verrouillé). JSON ou version inexploitable : mis à l'écart (_quarantine).
func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_locked.erase(path)
		return {"result": LoadResult.ABSENT}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_lock(path, "lecture impossible (erreur %d)" % FileAccess.get_open_error())
		return {"result": LoadResult.ERROR}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return {"result": _quarantine(path, "JSON illisible")}
	var d := _Json.decode(parsed) as Dictionary
	if int(d.get("v", -1)) != VERSION:
		return {"result": _quarantine(path, "version inconnue (%s)" % [d.get("v")])}
	_locked.erase(path)
	return {"result": LoadResult.OK, "data": d}


## Renomme path en path.broken (écrase un .broken précédent) et le signale : ABSENT (départ à neuf, l'original est
## gardé à côté). Renommage impossible : ERROR et path verrouillé (garder l'original intact prime sur la session).
func _quarantine(path: String, reason: String) -> LoadResult:
	var broken := path + ".broken"
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_broken := ProjectSettings.globalize_path(broken)
	if FileAccess.file_exists(broken):
		DirAccess.remove_absolute(abs_broken)
	var err := DirAccess.rename_absolute(abs_path, abs_broken)
	if err != OK:
		_lock(path, "fichier inexploitable (%s), renommage en .broken impossible (erreur %d)" % [reason, err])
		return LoadResult.ERROR
	_locked.erase(path)
	push_error("Save : fichier inexploitable %s (%s), renommé en %s" % [path, reason, broken])
	return LoadResult.ABSENT


## Fichier présent mais inutilisable : plus aucune écriture dessus jusqu'à une relecture réussie.
func _lock(path: String, reason: String) -> void:
	_locked[path] = reason
	push_error("Save : %s : %s ; fichier conservé tel quel, aucune sauvegarde ne l'écrasera pendant cette session" % [path, reason])


## Copie l'original en <path>.bak (écrase un .bak précédent) avant que la prochaine sauvegarde ne perde les données
## écartées, et le signale. Copie impossible : path verrouillé.
func _backup(path: String, reason: String) -> void:
	var bak := path + ".bak"
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bak))
	if err != OK:
		_lock(path, "%s, copie en .bak impossible (erreur %d)" % [reason, err])
		return
	push_error("Save : %s dans %s ; original copié en %s" % [reason, path, bak])


## Écriture atomique : <path>.tmp complet, puis renommage sur <path>. Refusée (push_warning) si path est verrouillé.
func _write_file(path: String, data: Dictionary) -> bool:
	if _locked.has(path):
		push_warning("Save : %s non écrit (%s)" % [path, _locked[path]])
		return false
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


## Écarte (push_warning nommant l'identifiant) les piles et favoris dont la carte est inconnue de Db ; renvoie leur
## nombre. Db.card() journalise une erreur pour un identifiant inconnu : on teste donc contre la liste des cartes.
func _drop_unknown_cards(player_data: Dictionary, path: String) -> int:
	var dropped := 0
	var book: Variant = player_data.get("book")
	if not book is Dictionary:
		return 0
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
					dropped += 1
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
				dropped += 1
				kept_favs.append("")
			else:
				kept_favs.append(f)
		b["favorites"] = kept_favs
	return dropped
