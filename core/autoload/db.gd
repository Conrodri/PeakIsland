# Rôle : charge et indexe toutes les Resources de res://data/ (autoload Db), les valide — ARCHI §4.2 et §5.
# Exécution : les deux (chaque pair charge les mêmes données).
# Chargement : parcours récursif de res://data/<type>/, un .tres par définition, indexé par son champ id ;
# suffixe .remap des builds exportés retiré avant load(). validate() renvoie les incohérences du contenu.
extends Node

const DATA_ROOT := "res://data"
const WORLD_PATH := "res://data/world/island.tres"
const WORLD_FILE := "world/island.tres"   # relatif à la racine des données

# Sous-dossier de la racine des données → type d'index.
const TYPE_DIRS: Dictionary = {
	"cards": &"card", "npcs": &"npc", "dialogues": &"dialogue",
	"quests": &"quest", "recipes": &"recipe", "monsters": &"monster",
}
# Type d'index → libellé des messages.
const TYPE_LABELS: Dictionary = {
	&"card": "carte", &"npc": "PNJ", &"dialogue": "dialogue",
	&"quest": "quête", &"recipe": "recette", &"monster": "monstre",
}
# ARCHI §5.1 : catégories de carte autorisées.
const CATEGORIES: Array[StringName] = [&"combat", &"tool", &"equipment", &"material", &"food", &"special"]
# ARCHI §6 : catalogue des événements.
const EVENTS: Array[StringName] = [
	&"card_obtained", &"card_used", &"card_equipped", &"gathered", &"crafted", &"monster_killed", &"monster_hit",
	&"npc_talked", &"dialogue_choice", &"delivered", &"site_entered", &"area_entered",
	&"quest_completed", &"book_completed",
]

# Index des données chargées : type (&"card", &"npc"…) → { id: Resource }.
var _index: Dictionary = {}
# Surcouche des tests : même forme, prioritaire sur _index ; vidée par clear_test_defs().
var _test_index: Dictionary = {}
var _world: WorldDef
var _test_world: WorldDef
# type → { id: chemin du fichier chargé } (messages de doublon).
var _paths: Dictionary = {}
# Erreurs rencontrées au chargement disque (fichier illisible, mauvais type, id vide ou en double).
var _load_errors: Array[String] = []

# Accumulateurs d'une passe de validate().
var _v_msgs: Array[String] = []
var _v_sources: Dictionary = {}     # card_id → true : la carte peut être obtenue
var _v_uses: Dictionary = {}        # card_id → true : la carte sert à quelque chose
var _v_tool_tags: Dictionary = {}   # tag → true : exigé comme outil par une recette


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


## Noms des cartes qui portent le tag (« Canne à pêche ou Canne à pêche v2 ») ; le tag lui-même s'il n'y en a
## aucune. Textes d'interface (outil exigé par une recette ou un point de récolte).
func card_names_for_tag(tag: StringName) -> String:
	var names: Array[String] = []
	for def: CardDef in all_cards():
		if def != null and def.tags.has(tag):
			names.append(def.display_name if def.display_name != "" else String(def.id))
	if names.is_empty():
		return String(tag)
	return " ou ".join(names)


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


# --- Validation ----------------------------------------------------------------------------------

## Incohérences du contenu chargé (plus la surcouche de tests), une ligne lisible par faute.
## Vide = contenu cohérent. Ne modifie rien.
func validate() -> Array[String]:
	_v_msgs = []
	_v_sources = {}
	_v_uses = {}
	_v_tool_tags = {}
	_v_msgs.append_array(_load_errors)

	var recipes: Array = _merged(&"recipe").values()
	# Première passe : tout ce qui alimente les règles « source » et « usage » des cartes.
	for r: Resource in recipes:
		_check_recipe(r as RecipeDef)
	for r: Resource in _merged(&"monster").values():
		_check_monster(r as MonsterDef)
	for r: Resource in _merged(&"quest").values():
		_check_quest(r as QuestDef)
	for r: Resource in _merged(&"dialogue").values():
		_check_dialogue(r as DialogueDef)
	for r: Resource in _merged(&"npc").values():
		_check_npc(r as NPCDef)
	_check_world()
	var cards: Array[CardDef] = all_cards()
	for c: CardDef in cards:
		_check_card(c)
	_check_pages()
	var out: Array[String] = []
	out.append_array(_v_msgs)
	return out


func _msg(text: String) -> void:
	_v_msgs.append(text)


func _card_exists(id: StringName) -> bool:
	return (_merged(&"card") as Dictionary).has(id)


## Vérifie qu'un id de carte existe ; renvoie vrai s'il existe.
func _check_card_ref(ctx: String, id: StringName) -> bool:
	if id == &"":
		_msg("%s : référence de carte vide" % ctx)
		return false
	if not _card_exists(id):
		_msg("%s : carte inconnue '%s'" % [ctx, id])
		return false
	return true


func _check_quest_ref(ctx: String, id: StringName) -> void:
	if not (_merged(&"quest") as Dictionary).has(id):
		_msg("%s : quête inconnue '%s'" % [ctx, id])


func _check_scene_path(ctx: String, path: String, required: bool) -> void:
	if path == "":
		if required:
			_msg("%s : scene_path vide" % ctx)
		return
	if not ResourceLoader.exists(path):
		_msg("%s : scene_path inexistant '%s'" % [ctx, path])


func _check_event(ctx: String, event: StringName) -> void:
	if not (event in EVENTS):
		_msg("%s : événement '%s' absent du catalogue (ARCHI §6)" % [ctx, event])


func _check_conditions(ctx: String, list: Array[Condition]) -> void:
	for c: Condition in list:
		if c == null:
			_msg("%s : condition vide dans la liste" % ctx)
		elif c is HasCardCondition:
			var id := (c as HasCardCondition).card_id
			if _check_card_ref(ctx + " (condition HasCard)", id):
				_v_uses[id] = true
		elif c is QuestStateCondition:
			_check_quest_ref(ctx + " (condition QuestState)", (c as QuestStateCondition).quest_id)


func _check_actions(ctx: String, list: Array[Action]) -> void:
	for a: Action in list:
		if a == null:
			_msg("%s : action vide dans la liste" % ctx)
		elif a is GiveCardAction:
			var id := (a as GiveCardAction).card_id
			if _check_card_ref(ctx + " (action GiveCard)", id):
				_v_sources[id] = true
		elif a is TakeCardAction:
			var id := (a as TakeCardAction).card_id
			if _check_card_ref(ctx + " (action TakeCard)", id):
				_v_uses[id] = true
		elif a is StartQuestAction:
			_check_quest_ref(ctx + " (action StartQuest)", (a as StartQuestAction).quest_id)
		elif a is EmitEventAction:
			_check_event(ctx + " (action EmitEvent)", (a as EmitEventAction).event)


func _check_recipe(r: RecipeDef) -> void:
	var ctx := "recette '%s'" % r.id
	for amount: CardAmount in r.inputs:
		if amount == null:
			_msg("%s : entrée vide" % ctx)
		elif _check_card_ref(ctx + " (entrée)", amount.card_id):
			_v_uses[amount.card_id] = true
	for amount: CardAmount in r.outputs:
		if amount == null:
			_msg("%s : sortie vide" % ctx)
		elif _check_card_ref(ctx + " (sortie)", amount.card_id):
			_v_sources[amount.card_id] = true
	for tag: StringName in r.tool_tags:
		_v_tool_tags[tag] = true
	_check_conditions(ctx, r.conditions)


func _check_monster(m: MonsterDef) -> void:
	var ctx := "monstre '%s'" % m.id
	_check_scene_path(ctx, m.scene_path, true)
	if m.min_hp < 0.0 or m.min_hp >= m.max_hp:
		_msg("%s : min_hp %s hors de [0, max_hp[" % [ctx, m.min_hp])
	if m.heal_after_s < 0.0:
		_msg("%s : heal_after_s %s négatif" % [ctx, m.heal_after_s])
	for rule: LootRule in m.loot:
		if rule == null:
			_msg("%s : règle de butin vide" % ctx)
		elif _check_card_ref(ctx + " (butin)", rule.card_id):
			_v_sources[rule.card_id] = true


func _check_quest(q: QuestDef) -> void:
	var ctx := "quête '%s'" % q.id
	_check_conditions(ctx + " (prérequis)", q.prerequisites)
	for o: QuestObjective in q.objectives:
		if o == null:
			_msg("%s : objectif vide" % ctx)
			continue
		_check_event(ctx + " (objectif)", o.event)
		_check_conditions(ctx + " (objectif)", o.conditions)
		for key: Variant in o.filters:
			if StringName(key) == &"card_id":
				var id := StringName(o.filters[key])
				if _check_card_ref(ctx + " (filtre card_id)", id):
					_v_uses[id] = true
	_check_actions(ctx + " (récompense)", q.rewards)


func _check_dialogue(d: DialogueDef) -> void:
	var ctx := "dialogue '%s'" % d.id
	var ids: Dictionary = {}
	for n: DialogueNode in d.nodes:
		if n == null:
			_msg("%s : nœud vide" % ctx)
		else:
			ids[n.id] = true
	if not ids.has(d.start):
		_msg("%s : nœud de départ inconnu '%s'" % [ctx, d.start])
	for n: DialogueNode in d.nodes:
		if n == null:
			continue
		_check_key_tokens("%s, nœud '%s'" % [ctx, n.id], n.text)
		for ch: DialogueChoice in n.choices:
			if ch == null:
				_msg("%s, nœud '%s' : choix vide" % [ctx, n.id])
				continue
			var cctx := "%s, nœud '%s', choix '%s'" % [ctx, n.id, ch.text]
			_check_key_tokens(cctx, ch.text)
			if ch.next != &"" and not ids.has(ch.next):
				_msg("%s : next inconnu '%s'" % [cctx, ch.next])
			_check_conditions(cctx, ch.conditions)
			_check_actions(cctx, ch.actions)


## Jetons de touche {key:<action>} d'un texte affiché (Settings.format_keys) : l'action doit exister dans l'InputMap.
func _check_key_tokens(ctx: String, text: String) -> void:
	for action: StringName in Settings.key_token_actions(text):
		if not InputMap.has_action(action):
			_msg("%s : jeton de touche inconnu {key:%s} (action absente de project.godot)" % [ctx, action])


func _check_npc(n: NPCDef) -> void:
	if n.dialogue_id != &"" and not (_merged(&"dialogue") as Dictionary).has(n.dialogue_id):
		_msg("PNJ '%s' : dialogue inconnu '%s'" % [n.id, n.dialogue_id])


func _check_world() -> void:
	var w: WorldDef = _test_world if _test_world != null else _world
	if w == null:
		_msg("monde : aucune définition chargée (%s)" % WORLD_PATH)
		return
	for amount: CardAmount in w.starting_cards:
		if amount == null:
			_msg("monde : dotation de départ vide")
		elif _check_card_ref("monde (dotation de départ)", amount.card_id):
			_v_sources[amount.card_id] = true
	for b: BiomeDef in w.biomes:
		if b == null:
			_msg("monde : biome vide")
			continue
		for s: SiteDef in b.sites:
			if s != null:
				_check_scene_path("site '%s'" % s.id, s.scene_path, false)
		for sc: ScatterRule in b.scatter:
			if sc != null:
				_check_scene_path("biome '%s' (dispersion)" % b.id, sc.scene_path, false)


func _check_card(c: CardDef) -> void:
	var ctx := "carte '%s'" % c.id
	if not (c.category in CATEGORIES):
		_msg("%s : category '%s' hors liste %s" % [ctx, c.category, CATEGORIES])
	if c.stack_max > 1 and c.charges > 1:
		_msg("%s : stack_max %d > 1 incompatible avec charges %d" % [ctx, c.stack_max, c.charges])
	if c.stack_max > 1 and c.lifetime_s > 0.0:
		_msg("%s : stack_max %d > 1 incompatible avec lifetime_s %s" % [ctx, c.stack_max, c.lifetime_s])
	if c.number >= 0 and c.lifetime_s > 0.0:
		_msg("%s : carte numérotée (page %d) avec lifetime_s %s > 0" % [ctx, c.number, c.lifetime_s])
	if c.use_mode == CardDef.UseMode.EQUIP and c.equip_slot == CardDef.Slot.NONE:
		_msg("%s : carte EQUIP sans emplacement" % ctx)
	if c.equip_slot == CardDef.Slot.WEAPON and c.weapon == null:
		_msg("%s : arme sans WeaponDef" % ctx)
	_check_conditions(ctx + " (use_conditions)", c.use_conditions)
	for e: CardEffect in c.effects:
		if e == null:
			_msg("%s : effet vide" % ctx)
		elif e is SpawnProjectileEffect:
			var p := e as SpawnProjectileEffect
			_check_scene_path(ctx + " (projectile)", p.scene_path, true)
			if p.explosion_radius > 0.0 and p.explosion_damage <= 0.0:
				_msg("%s : projectile avec explosion_radius %s > 0 mais sans explosion_damage" % [ctx, p.explosion_radius])
		elif e is SpawnAtTargetEffect:
			_check_scene_path(ctx + " (apparition)", (e as SpawnAtTargetEffect).scene_path, true)
		elif e is GiveCardEffect:
			var gid := (e as GiveCardEffect).card_id
			if _check_card_ref(ctx + " (effet GiveCard)", gid):
				_v_sources[gid] = true
	if not _v_sources.has(c.id):
		_msg("%s : aucune source (ni recette, ni butin, ni récompense de quête ou de dialogue, ni dotation de départ)" % ctx)
	var used := not c.effects.is_empty() or c.equip_slot != CardDef.Slot.NONE or _v_uses.has(c.id)
	if not used:
		for tag: StringName in c.tags:
			if _v_tool_tags.has(tag):
				used = true
				break
	if not used:
		_msg("%s : aucun usage (ni effet, ni emplacement, ni entrée de recette, ni condition, ni objet pris par un PNJ)" % ctx)


func _check_pages() -> void:
	var numbered: Array[CardDef] = numbered_cards()
	if numbered.is_empty():
		return
	var seen: Dictionary = {}
	for c: CardDef in numbered:
		if seen.has(c.number):
			_msg("numéro de page %d en double : cartes '%s' et '%s'" % [c.number, seen[c.number], c.id])
		else:
			seen[c.number] = c.id
	var missing: Array[int] = []
	for n in range(numbered[numbered.size() - 1].number + 1):
		if not seen.has(n):
			missing.append(n)
	if not missing.is_empty():
		_msg("numéros de page non contigus depuis 0 : manquants %s" % [missing])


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


# --- Interne : chargement ------------------------------------------------------------------------

func _load_all() -> void:
	_reload_from(DATA_ROOT)


## Recharge tout depuis une autre racine (même arborescence que res://data/). Les tests l'utilisent
## sur une instance de Db hors arbre. N'efface pas la surcouche de tests.
func _reload_from(root: String) -> void:
	_index.clear()
	_paths.clear()
	_load_errors.clear()
	_world = null
	for dir_name: String in TYPE_DIRS:
		_scan_dir(root.path_join(dir_name), TYPE_DIRS[dir_name])
	var world_path := root.path_join(WORLD_FILE)
	if ResourceLoader.exists(world_path):
		var res := load(world_path)
		if res is WorldDef:
			_world = res as WorldDef
		else:
			_report("monde : %s illisible ou n'est pas un WorldDef" % world_path)


## Chemin réellement chargeable d'un nom de fichier du dossier de données, ou "" si ce n'est pas un .tres.
## En build exporté « x.tres » devient « x.tres.remap » : on retire le suffixe.
func _resource_path_of(dir_path: String, file_name: String) -> String:
	var name := file_name.trim_suffix(".remap")
	if not name.ends_with(".tres"):
		return ""
	return dir_path.path_join(name)


func _scan_dir(dir_path: String, kind: StringName) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return   # dossier absent : aucun contenu de ce type, pas une erreur
	var subs := Array(dir.get_directories())
	subs.sort()
	for sub: String in subs:
		_scan_dir(dir_path.path_join(sub), kind)
	var files := Array(dir.get_files())
	files.sort()
	var done: Dictionary = {}
	for f: String in files:
		var path := _resource_path_of(dir_path, f)
		if path == "" or done.has(path):
			continue
		done[path] = true
		_load_def(path, kind)


func _load_def(path: String, kind: StringName) -> void:
	var res := ResourceLoader.load(path)
	if res == null:
		_report("fichier illisible : %s" % path)
		return
	if _kind_of(res) != kind:
		_report("fichier de mauvais type : %s n'est pas de type %s" % [path, TYPE_LABELS[kind]])
		return
	var id: StringName = res.get("id")
	if id == &"":
		_report("id vide dans %s" % path)
		return
	var defs: Dictionary = _index.get_or_add(kind, {})
	var paths: Dictionary = _paths.get_or_add(kind, {})
	if defs.has(id):
		_report("%s '%s' en double : %s et %s" % [TYPE_LABELS[kind], id, paths[id], path])
		return
	defs[id] = res
	paths[id] = path


func _report(text: String) -> void:
	push_error("Db : " + text)
	_load_errors.append(text)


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
