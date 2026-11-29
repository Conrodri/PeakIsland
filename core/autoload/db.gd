# Rôle : charge et indexe toutes les Resources de res://data/ (autoload Db) — ARCHI §4.2.
# Exécution : les deux (chaque pair charge les mêmes données).
# T0 : index en mémoire, accesseurs et surcouche de tests opérationnels ; le chargement disque (_load_all)
# et validate() sont à écrire par T4.
extends Node

const DATA_ROOT := "res://data"
const WORLD_PATH := "res://data/world/island.tres"

# Index des données chargées : type (&"card", &"npc"…) → { id: Resource }.
var _index: Dictionary = {}
# Surcouche des tests : même forme, prioritaire sur _index ; vidée par clear_test_defs().
var _test_index: Dictionary = {}
var _world: WorldDef
var _test_world: WorldDef


func _ready() -> void:
	_load_all()


func card(id: StringName) -> CardDef:
	return _get_def(&"card", id) as CardDef


func npc(id: StringName) -> NPCDef:
	return _get_def(&"npc", id) as NPCDef


func dialogue(id: StringName) -> DialogueDef:
	return _get_def(&"dialogue", id) as DialogueDef


func quest(id: StringName) -> QuestDef:
	return _get_def(&"quest", id) as QuestDef


func recipe(id: StringName) -> RecipeDef:
	return _get_def(&"recipe", id) as RecipeDef


func monster(id: StringName) -> MonsterDef:
	return _get_def(&"monster", id) as MonsterDef


## res://data/world/island.tres (ou la définition de test enregistrée).
func world() -> WorldDef:
	if _test_world != null:
		return _test_world
	if _world == null:
		push_error("Db.world : aucune définition de monde chargée (%s)" % WORLD_PATH)
	return _world


func all_cards() -> Array[CardDef]:
	var out: Array[CardDef] = []
	for r: Resource in _merged(&"card").values():
		out.append(r as CardDef)
	return out


## Cartes à page réservée (number ≥ 0), triées par numéro.
func numbered_cards() -> Array[CardDef]:
	var out: Array[CardDef] = []
	for c: CardDef in all_cards():
		if c.number >= 0:
			out.append(c)
	out.sort_custom(func(a: CardDef, b: CardDef) -> bool: return a.number < b.number)
	return out


func all_quests() -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for r: Resource in _merged(&"quest").values():
		out.append(r as QuestDef)
	return out


func recipes_for(station: StringName) -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r: Resource in _merged(&"recipe").values():
		var rec := r as RecipeDef
		if rec.station == station:
			out.append(rec)
	return out


## Incohérences du contenu (id manquant, doublon, référence morte…). Rempli par T4.
func validate() -> Array[String]:
	return []


# --- Surcouche de tests --------------------------------------------------------------------------

## TESTS. Enregistre une définition construite en code, prioritaire sur les données chargées
## (CardDef, NPCDef, DialogueDef, QuestDef, RecipeDef, MonsterDef par leur id ; WorldDef remplace world()).
func register_test_def(def: Resource) -> void:
	if def is WorldDef:
		_test_world = def as WorldDef
		return
	var kind := _kind_of(def)
	if kind == &"":
		push_error("Db.register_test_def : type non pris en charge (%s)" % [def])
		return
	var id: StringName = def.get("id")
	if id == &"":
		push_error("Db.register_test_def : définition %s sans id" % [def])
		return
	if not _test_index.has(kind):
		_test_index[kind] = {}
	(_test_index[kind] as Dictionary)[id] = def


## TESTS. Retire toute la surcouche (appelé par le lanceur après chaque test).
func clear_test_defs() -> void:
	_test_index.clear()
	_test_world = null


# --- Interne ---------------------------------------------------------------------------------------

## Chargement récursif de res://data/<type>/ et de island.tres. À écrire par T4.
func _load_all() -> void:
	pass


func _get_def(kind: StringName, id: StringName) -> Resource:
	var test_defs: Dictionary = _test_index.get(kind, {})
	if test_defs.has(id):
		return test_defs[id]
	var defs: Dictionary = _index.get(kind, {})
	if defs.has(id):
		return defs[id]
	push_error("Db : %s inconnu(e) '%s'" % [kind, id])
	return null


func _merged(kind: StringName) -> Dictionary:
	var out: Dictionary = (_index.get(kind, {}) as Dictionary).duplicate()
	out.merge(_test_index.get(kind, {}), true)
	return out


func _kind_of(def: Resource) -> StringName:
	if def is CardDef:
		return &"card"
	if def is NPCDef:
		return &"npc"
	if def is DialogueDef:
		return &"dialogue"
	if def is QuestDef:
		return &"quest"
	if def is RecipeDef:
		return &"recipe"
	if def is MonsterDef:
		return &"monster"
	return &""
