# Rôle : moteur de quêtes visibles et cachées, piloté par le bus d'événements (autoload Quests) — ARCHI §4.6, §6.
# Exécution : SERVEUR (moteur, état par joueur) ; get_local_log côté CLIENT (journal des quêtes visibles du
# joueur local, reçu par _cl_log). Une quête cachée ne quitte jamais le serveur.
extends Node

const QuestFilter := preload("res://systems/quests/quest_filter.gd")

const STATE_NONE := &"none"
const STATE_ACTIVE := &"active"
const STATE_DONE := &"done"
const PENDING_TEXT := "Quête « %s » accomplie : récompense en attente, faites de la place dans le livre."
const PENDING_HIDDEN_TEXT := "Une récompense vous attend : faites de la place dans le livre."

signal quest_started(peer_id: int, quest_id: StringName)
signal quest_progressed(peer_id: int, quest_id: StringName, objective: int, value: int)
signal quest_completed(peer_id: int, quest_id: StringName)


## État d'une quête pour un joueur (serveur).
class QuestRecord:
	extends RefCounted
	var state: StringName = &"active"
	var progress: Array[int] = []


# SERVEUR : peer_id → { quest_id: QuestRecord }. Une quête absente vaut &"none".
var _states: Dictionary = {}
# SERVEUR : "peer:quest" des quêtes dont les récompenses s'exécutent (anti-réentrance, une récompense par achèvement).
var _locked: Dictionary = {}
# SERVEUR : "peer:quest" des quêtes aux objectifs atteints dont les récompenses n'ont pas pu être remises (le joueur
# a été prévenu ; réessayées à chacun de ses événements).
var _pending: Dictionary = {}
# CLIENT : dernier journal reçu (quêtes visibles du joueur local).
var _local_log: Array[Dictionary] = []

# TESTS : doublures facultatives de Game.get_player(peer_id) et Game.get_context(peer_id).
var _player_source: Callable = Callable()
var _context_source: Callable = Callable()


func _ready() -> void:
	Events.game_event.connect(_on_game_event)
	Game.player_spawned.connect(_on_player_spawned)
	Net.session_ended.connect(_on_session_ended)


# --- SERVEUR ---

## Démarre quest_id pour peer_id. Faux si inconnue, déjà active ou terminée, ou prérequis non remplis.
func start_quest(peer_id: int, quest_id: StringName) -> bool:
	if not Net.is_server():
		push_error("Quests.start_quest(%d, '%s') appelé hors serveur" % [peer_id, quest_id])
		return false
	var q := Db.quest(quest_id)
	if q == null:
		return false
	var st := _ensure_peer(peer_id)
	if st.has(quest_id):
		return false
	if not q.prerequisites.is_empty():
		var player := _player_for(peer_id)
		if player == null:
			push_warning("Quests.start_quest : joueur %d introuvable, prérequis de '%s' non évaluables" % [peer_id, quest_id])
			return false
		if not Condition.all_met(q.prerequisites, player):
			return false
	_activate(peer_id, q)
	return true


## &"none" | &"active" | &"done"
func get_state(peer_id: int, quest_id: StringName) -> StringName:
	if not Net.is_server():
		push_error("Quests.get_state(%d, '%s') appelé hors serveur" % [peer_id, quest_id])
		return STATE_NONE
	var rec := _ensure_peer(peer_id).get(quest_id) as QuestRecord
	return rec.state if rec != null else STATE_NONE


func get_progress(peer_id: int, quest_id: StringName) -> Array[int]:
	if not Net.is_server():
		push_error("Quests.get_progress(%d, '%s') appelé hors serveur" % [peer_id, quest_id])
		return []
	var rec := _ensure_peer(peer_id).get(quest_id) as QuestRecord
	if rec == null:
		return []
	return rec.progress.duplicate()


## {"quests": {quest_id: {"state": "active"|"done", "progress": [int]}}} — sérialisable en JSON.
func to_dict(peer_id: int) -> Dictionary:
	if not Net.is_server():
		push_error("Quests.to_dict(%d) appelé hors serveur" % peer_id)
		return {}
	var out: Dictionary = {}
	var st: Dictionary = _states.get(peer_id, {})
	for qid: StringName in st:
		var rec := st[qid] as QuestRecord
		out[String(qid)] = {"state": String(rec.state), "progress": rec.progress.duplicate()}
	return {"quests": out}


## Remplace l'état de peer_id ; identifiants inconnus ou entrées invalides écartés avec push_warning.
func from_dict(peer_id: int, d: Dictionary) -> void:
	if not Net.is_server():
		push_error("Quests.from_dict(%d) appelé hors serveur" % peer_id)
		return
	var known: Dictionary = {}
	for q: QuestDef in Db.all_quests():
		if q != null:
			known[q.id] = q
	var st: Dictionary = {}
	_states[peer_id] = st
	for key: String in _pending.keys():
		if key.begins_with("%d:" % peer_id):
			_pending.erase(key)
	var saved: Variant = d.get("quests", {})
	if not saved is Dictionary:
		push_warning("Quests.from_dict(%d) : clé 'quests' invalide (%s), état vide" % [peer_id, type_string(typeof(saved))])
		saved = {}
	for key: Variant in saved:
		var qid := StringName(str(key))
		if not known.has(qid):
			push_warning("Quests.from_dict(%d) : quête inconnue '%s' écartée" % [peer_id, qid])
			continue
		var rec := _record_from(peer_id, known[qid] as QuestDef, saved[key])
		if rec != null:
			st[qid] = rec
	_activate_auto_start(peer_id)
	_sync_log(peer_id)


func forget(peer_id: int) -> void:
	_states.erase(peer_id)
	_forget_keys(peer_id)


func _forget_keys(peer_id: int) -> void:
	var prefix := "%d:" % peer_id
	for key: String in _locked.keys():
		if key.begins_with(prefix):
			_locked.erase(key)
	for key: String in _pending.keys():
		if key.begins_with(prefix):
			_pending.erase(key)


# --- CLIENT : journal des quêtes VISIBLES du joueur local (les cachées ne quittent jamais le serveur) ---

## [{id, title, description, state, objectives:[{text, value, count}]}]
func get_local_log() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _local_log:
		out.append(entry.duplicate(true))
	return out


## Serveur → propriétaire : journal complet de ses quêtes visibles.
@rpc("authority", "call_local", "reliable")
func _cl_log(entries: Array) -> void:
	_local_log.clear()
	for entry: Variant in entries:
		if not entry is Dictionary:
			push_error("Quests._cl_log : entrée de journal invalide (%s)" % type_string(typeof(entry)))
			continue
		_local_log.append(entry as Dictionary)
	Events.quest_log_changed.emit()


# --- Interne : moteur (SERVEUR) ---

func _on_game_event(event: StringName, peer_id: int, payload: Dictionary) -> void:
	if not Net.is_server():
		return
	if peer_id <= 0:
		push_warning("Quests : événement '%s' sans joueur (peer_id %d) ignoré" % [event, peer_id])
		return
	var st := _ensure_peer(peer_id)
	_retry_pending(peer_id, true)
	var candidates: Array[QuestDef] = []
	for q: QuestDef in Db.all_quests():
		if q == null:
			continue
		var rec := st.get(q.id) as QuestRecord
		var eligible := (rec != null and rec.state == STATE_ACTIVE) or (rec == null and q.auto_start)
		if eligible and _listens_to(q, event):
			candidates.append(q)
	if candidates.is_empty():
		return
	var player := _player_for(peer_id)
	if player == null:
		push_warning("Quests : événement '%s' pour le joueur %d introuvable, ignoré" % [event, peer_id])
		return
	var merged := QuestFilter.merge_context(payload, _context_for(peer_id))
	for q: QuestDef in candidates:
		if _locked.has(_lock_key(peer_id, q.id)):
			continue
		if not st.has(q.id):
			if not Condition.all_met(q.prerequisites, player):
				continue
			_activate(peer_id, q)
		var rec := st.get(q.id) as QuestRecord
		if rec == null or rec.state != STATE_ACTIVE:
			continue
		_advance(peer_id, q, rec, event, merged, player)


func _advance(peer_id: int, q: QuestDef, rec: QuestRecord, event: StringName, merged: Dictionary, player: Player) -> void:
	var changed := false
	for i in range(q.objectives.size()):
		var obj := q.objectives[i]
		if obj == null:
			push_error("Quests : objectif %d nul dans la quête '%s'" % [i, q.id])
			continue
		if obj.event != event or rec.progress[i] >= obj.count:
			continue
		if not QuestFilter.matches(obj.filters, merged):
			continue
		if not Condition.all_met(obj.conditions, player):
			continue
		rec.progress[i] += 1
		changed = true
		quest_progressed.emit(peer_id, q.id, i, rec.progress[i])
	if not changed:
		return
	if _all_reached(q, rec):
		_complete(peer_id, q, rec, player)
	elif not q.hidden:
		_sync_log(peer_id)


## Remet les récompenses (toutes ou aucune, Action.execute_all) puis termine la quête (DONE, ou progression remise
## à zéro si répétable). Si une récompense ne peut pas avoir lieu (livre plein…), rien n'est remis : la quête reste
## ACTIVE, objectifs atteints = « récompense en attente », réessayée à chaque événement du joueur et à son
## apparition (_retry_pending) ; le joueur est prévenu une fois. La quête est verrouillée pendant la remise : un
## événement émis par une récompense ne peut ni la refaire progresser ni la récompenser une seconde fois.
## Vrai si la quête est terminée.
func _complete(peer_id: int, q: QuestDef, rec: QuestRecord, player: Player) -> bool:
	var key := _lock_key(peer_id, q.id)
	if _locked.has(key):
		return false
	var context := "récompenses de la quête '%s' (joueur %d)" % [q.id, peer_id]
	if not Action.all_can_execute(q.rewards, player, context):
		if not _pending.has(key):
			_pending[key] = true
			push_warning("Quests : %s impossibles pour l'instant, récompense en attente" % context)
			_notify_pending(peer_id, q)
		return false
	_pending.erase(key)
	_locked[key] = true
	if not Action.execute_all(q.rewards, player, context):
		push_error("Quests : %s échouées après leur pré-vérification, quête non terminée (réessayable)" % context)
		_locked.erase(key)
		return false
	if q.repeatable:
		rec.progress = _zeros(q.objectives.size())
	else:
		rec.state = STATE_DONE
	quest_completed.emit(peer_id, q.id)
	Events.emit_game(&"quest_completed", peer_id, {"quest_id": q.id})
	_locked.erase(key)
	if not q.hidden:
		_sync_log(peer_id)
	return true


## Termine les quêtes ACTIVES de peer_id dont tous les objectifs sont atteints : récompense en attente, ou
## sauvegarde rechargée dans cet état. only_pending : rien à faire si aucune n'est marquée en attente (appel à
## chaque événement, donc bon marché).
func _retry_pending(peer_id: int, only_pending: bool) -> void:
	var prefix := "%d:" % peer_id
	if only_pending and not _pending.keys().any(func(k: String) -> bool: return k.begins_with(prefix)):
		return
	var player := _player_for(peer_id)
	if player == null:
		return
	var st: Dictionary = _states.get(peer_id, {})
	for qid: StringName in st.keys():
		var rec := st[qid] as QuestRecord
		if rec == null or rec.state != STATE_ACTIVE:
			continue
		var q := Db.quest(qid)
		if q == null or q.objectives.is_empty() or not _all_reached(q, rec):
			continue
		_complete(peer_id, q, rec, player)


## Prévient le joueur qu'une récompense attend (quête visible nommée ; quête cachée : message neutre).
func _notify_pending(peer_id: int, q: QuestDef) -> void:
	if peer_id != multiplayer.get_unique_id() and not multiplayer.get_peers().has(peer_id):
		return
	var text := PENDING_HIDDEN_TEXT if q.hidden else PENDING_TEXT % q.title
	Game.notify(peer_id, text)


func _activate(peer_id: int, q: QuestDef) -> void:
	var rec := QuestRecord.new()
	rec.state = STATE_ACTIVE
	rec.progress = _zeros(q.objectives.size())
	(_states[peer_id] as Dictionary)[q.id] = rec
	quest_started.emit(peer_id, q.id)
	if not q.hidden:
		_sync_log(peer_id)


## Crée l'état du joueur à sa première apparition et active les quêtes auto_start.
func _ensure_peer(peer_id: int) -> Dictionary:
	if not _states.has(peer_id):
		_states[peer_id] = {}
		_activate_auto_start(peer_id)
	return _states[peer_id]


## Active les quêtes auto_start jamais commencées dont les prérequis sont remplis. Sans joueur, celles qui ont
## des prérequis attendent le prochain événement (réévaluées dans _on_game_event).
func _activate_auto_start(peer_id: int) -> void:
	var st: Dictionary = _states[peer_id]
	var player: Player = null
	var player_looked_up := false
	for q: QuestDef in Db.all_quests():
		if q == null or not q.auto_start or st.has(q.id):
			continue
		if not q.prerequisites.is_empty():
			if not player_looked_up:
				player = _player_for(peer_id)
				player_looked_up = true
			if player == null or not Condition.all_met(q.prerequisites, player):
				continue
		_activate(peer_id, q)


func _record_from(peer_id: int, q: QuestDef, raw: Variant) -> QuestRecord:
	if not raw is Dictionary:
		push_warning("Quests.from_dict(%d) : entrée de '%s' invalide, écartée" % [peer_id, q.id])
		return null
	var entry := raw as Dictionary
	var state := StringName(str(entry.get("state", "")))
	if state != STATE_ACTIVE and state != STATE_DONE:
		push_warning("Quests.from_dict(%d) : état '%s' de '%s' invalide, écarté" % [peer_id, state, q.id])
		return null
	var rec := QuestRecord.new()
	rec.state = state
	rec.progress = _zeros(q.objectives.size())
	var saved: Variant = entry.get("progress", [])
	if not saved is Array:
		push_warning("Quests.from_dict(%d) : progression de '%s' invalide, remise à zéro" % [peer_id, q.id])
		return rec
	var arr := saved as Array
	if arr.size() != rec.progress.size():
		push_warning("Quests.from_dict(%d) : '%s' a %d objectif(s), %d sauvegardé(s) ; progression ajustée"
			% [peer_id, q.id, rec.progress.size(), arr.size()])
	for i in range(mini(arr.size(), rec.progress.size())):
		var obj := q.objectives[i]
		var cap := obj.count if obj != null else 0
		rec.progress[i] = clampi(int(arr[i]), 0, cap)
	return rec


func _listens_to(q: QuestDef, event: StringName) -> bool:
	for obj: QuestObjective in q.objectives:
		if obj != null and obj.event == event:
			return true
	return false


func _all_reached(q: QuestDef, rec: QuestRecord) -> bool:
	for i in range(q.objectives.size()):
		var obj := q.objectives[i]
		if obj != null and rec.progress[i] < obj.count:
			return false
	return true


func _zeros(n: int) -> Array[int]:
	var out: Array[int] = []
	out.resize(n)
	out.fill(0)
	return out


func _lock_key(peer_id: int, quest_id: StringName) -> String:
	return "%d:%s" % [peer_id, quest_id]


func _player_for(peer_id: int) -> Player:
	if _player_source.is_valid():
		return _player_source.call(peer_id) as Player
	return Game.get_player(peer_id)


func _context_for(peer_id: int) -> Dictionary:
	if _context_source.is_valid():
		return _context_source.call(peer_id) as Dictionary
	return Game.get_context(peer_id)


# --- Interne : journal (SERVEUR → propriétaire) ---

## Envoie au seul propriétaire le journal de ses quêtes VISIBLES (actives ou terminées).
func _sync_log(peer_id: int) -> void:
	if not Net.is_server():
		return
	if peer_id != multiplayer.get_unique_id() and not multiplayer.get_peers().has(peer_id):
		return   # pas (encore) connecté : le journal complet part à son apparition (_on_player_spawned)
	_cl_log.rpc_id(peer_id, _build_log(peer_id))


func _build_log(peer_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var st: Dictionary = _states.get(peer_id, {})
	for q: QuestDef in Db.all_quests():
		if q == null or q.hidden or not st.has(q.id):
			continue
		var rec := st[q.id] as QuestRecord
		var objectives: Array[Dictionary] = []
		for i in range(q.objectives.size()):
			var obj := q.objectives[i]
			if obj == null:
				continue
			objectives.append({"text": obj.text, "value": rec.progress[i], "count": obj.count})
		out.append({"id": q.id, "title": q.title, "description": q.description, "state": rec.state,
			"objectives": objectives})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["id"]) < String(b["id"]))
	return out


func _on_player_spawned(player: Player) -> void:
	if not Net.is_server() or player == null:
		return
	_ensure_peer(player.peer_id)
	_retry_pending(player.peer_id, false)
	_sync_log(player.peer_id)


func _on_session_ended(_reason: String) -> void:
	_states.clear()
	_locked.clear()
	_pending.clear()
	_local_log.clear()
	Events.quest_log_changed.emit()
