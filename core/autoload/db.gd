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
# ARCHI §5.1 : rangs de carte (couleurs dans CardStyle).
const RANKS: Array[StringName] = [&"H", &"F", &"D", &"B", &"S"]
# ARCHI §5.1 : statistiques lues par le code (Player/Equipment.get_stat) ; stat_mods et BuffEffect.stat doivent en faire partie.
const STATS: Array[StringName] = [&"move_speed", &"armor", &"max_hp", &"melee_damage"]
# ARCHI §5.2 : états d'une quête pour QuestStateCondition.
const QUEST_STATES: Array[StringName] = [&"none", &"active", &"done"]
# ARCHI §5.4 : clés de filtre d'objectif qui désignent un contenu → type d'index (ou &"site" / &"area").
const FILTER_REFS: Dictionary = {
	&"card_id": &"card", &"quest_id": &"quest", &"monster_id": &"monster", &"npc_id": &"npc",
	&"recipe_id": &"recipe", &"site_id": &"site", &"area_id": &"area",
	&"site": &"site", &"area": &"area",   # clés du contexte fusionné dans le payload (ARCHI §6.1)
}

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
var _v_areas: Variant = null        # area_id → true : zones des scènes de sites (calculé à la demande), null = pas encore
# Dossiers de type absents lors du dernier chargement disque (signalés par validate, ARCHI §4.2).
var _missing_dirs: Array[String] = []


func _ready() -> void:
	_load_all()
	# Un contenu incohérent se voit dès le démarrage : un push_error par faute (ARCHI §4.2).
	for m: String in validate():
		push_error("Db.validate : " + m)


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


func all_recipes() -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r: Resource in _merged(&"recipe").values():
		out.append(r as RecipeDef)
	return out


func all_npcs() -> Array[NPCDef]:
	var out: Array[NPCDef] = []
	for r: Resource in _merged(&"npc").values():
		out.append(r as NPCDef)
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
	_v_areas = null
	_v_msgs.append_array(_load_errors)
	for dir_name: String in _missing_dirs:
		_msg("dossier de données absent : %s" % dir_name)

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
	for c: CardDef in cards:   # les dons des effets sont des sources, quel que soit l'ordre des cartes
		for e: CardEffect in c.effects:
			if e != null:
				for gid: StringName in e.granted_cards():
					_v_sources[gid] = true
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
			var qs := c as QuestStateCondition
			_check_quest_ref(ctx + " (condition QuestState)", qs.quest_id)
			if not (qs.state in QUEST_STATES):
				_msg("%s (condition QuestState) : état '%s' hors %s" % [ctx, qs.state, QUEST_STATES])
		elif c is ContextCondition:
			var cc := c as ContextCondition
			_check_site_ref(ctx + " (condition Context)", cc.site, true)
			_check_area_ref(ctx + " (condition Context)", cc.area, true)
			if cc.weather != &"" and not (cc.weather in Weather.STATES):
				_msg("%s (condition Context) : météo '%s' hors %s" % [ctx, cc.weather, Weather.STATES])
		elif c is EquippedTagCondition:
			if (c as EquippedTagCondition).tag == &"":
				_msg("%s (condition EquippedTag) : tag vide" % ctx)


## Site du monde ; vide accepté si allow_empty (champ « indifférent »).
func _check_site_ref(ctx: String, id: StringName, allow_empty: bool) -> void:
	if id == &"":
		if not allow_empty:
			_msg("%s : site vide" % ctx)
		return
	var w := _world_def()
	if w != null and w.find_site(id) == null:
		_msg("%s : site inconnu '%s'" % [ctx, id])


## Zone (AreaTag) présente dans une scène de site ; vide accepté si allow_empty.
func _check_area_ref(ctx: String, id: StringName, allow_empty: bool) -> void:
	if id == &"":
		if not allow_empty:
			_msg("%s : zone vide" % ctx)
		return
	if not (_known_areas() as Dictionary).has(id):
		_msg("%s : zone inconnue '%s' (aucun AreaTag de ce nom dans les scènes de sites)" % [ctx, id])


func _world_def() -> WorldDef:
	return _test_world if _test_world != null else _world


## Zones déclarées par les AreaTag des scènes de sites du monde (lecture de l'état des scènes, sans instancier).
func _known_areas() -> Dictionary:
	if _v_areas == null:
		var areas: Dictionary = {}
		var w := _world_def()
		if w != null:
			for s in w.all_sites():
				if s.scene_path != "" and ResourceLoader.exists(s.scene_path):
					for v: Variant in _scene_property_values(s.scene_path, &"area_id", 0):
						areas[StringName(str(v))] = true
		_v_areas = areas
	return _v_areas


## Valeurs de la propriété prop sur tous les nœuds d'une scène, sous-scènes instanciées comprises.
func _scene_property_values(scene_path: String, prop: StringName, depth: int) -> Array:
	var out: Array = []
	if depth > 8:
		_msg("scène '%s' : imbrication de sous-scènes trop profonde" % scene_path)
		return out
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return out
	var state := packed.get_state()
	for i in state.get_node_count():
		for j in state.get_node_property_count(i):
			if state.get_node_property_name(i, j) == prop:
				out.append(state.get_node_property_value(i, j))
		var inst := state.get_node_instance(i)
		if inst != null and inst.resource_path != "":
			out.append_array(_scene_property_values(inst.resource_path, prop, depth + 1))
	return out


func _check_actions(ctx: String, list: Array[Action], in_dialogue: bool = false) -> void:
	for a: Action in list:
		if a == null:
			_msg("%s : action vide dans la liste" % ctx)
		elif a is OpenTradeAction:
			var station := (a as OpenTradeAction).station_id
			if not in_dialogue:
				_msg("%s (action OpenTrade) : commerce hors dialogue (le magasin est le PNJ du dialogue en cours)" % ctx)
			if station == &"":
				_msg("%s (action OpenTrade) : station_id vide" % ctx)
			elif recipes_for(station).is_empty():
				_msg("%s (action OpenTrade) : station '%s' sans recette" % [ctx, station])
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
	if m.wander_radius_m < 0.0 or m.wander_speed_factor < 0.0 or m.wander_speed_factor > 1.0:
		_msg("%s : wander_radius_m %s ou wander_speed_factor %s hors plage (rayon >= 0, facteur dans [0, 1])" % [ctx, m.wander_radius_m, m.wander_speed_factor])
	if m.rest_min_s < 0.0 or m.rest_max_s < m.rest_min_s:
		_msg("%s : repos [%s, %s] invalide (0 <= min <= max)" % [ctx, m.rest_min_s, m.rest_max_s])
	if m.look_min_s < 0.0 or (m.look_max_s > 0.0 and m.look_max_s < m.look_min_s):
		_msg("%s : regard autour [%s, %s] invalide (0 <= min <= max)" % [ctx, m.look_min_s, m.look_max_s])
	if m.wander_max_slope <= 0.0:
		_msg("%s : wander_max_slope %s doit être > 0" % [ctx, m.wander_max_slope])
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
		if o.count < 1:
			_msg("%s (objectif) : count %d < 1" % [ctx, o.count])
		for key: Variant in o.filters:
			_check_filter(ctx + " (objectif)", StringName(str(key)), o.filters[key])
	_check_actions(ctx + " (récompense)", q.rewards)


## Un filtre d'objectif : valeur non vide ; les clés qui désignent un contenu (FILTER_REFS) visent un contenu existant.
## Un filtre qui ne peut jamais être satisfait rendrait la quête impossible sans aucun message au jeu (R2 M3).
func _check_filter(ctx: String, key: StringName, value: Variant) -> void:
	if value == null or ((value is String or value is StringName) and str(value) == ""):
		_msg("%s : filtre '%s' vide" % [ctx, key])
		return
	if not FILTER_REFS.has(key):
		return
	var id := StringName(str(value))
	var fctx := "%s (filtre %s)" % [ctx, key]
	match FILTER_REFS[key]:
		&"card":
			if _check_card_ref(fctx, id):
				_v_uses[id] = true
		&"quest":
			_check_quest_ref(fctx, id)
		&"site":
			_check_site_ref(fctx, id, false)
		&"area":
			_check_area_ref(fctx, id, false)
		_:
			if not (_merged(FILTER_REFS[key]) as Dictionary).has(id):
				_msg("%s : %s inconnu(e) '%s'" % [fctx, TYPE_LABELS[FILTER_REFS[key]], id])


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
			_check_actions(cctx, ch.actions, true)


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
	if _check_card_ref("monde (currency_card)", w.currency_card):
		_v_uses[w.currency_card] = true   # la monnaie sert au commerce (ARCHI §5.5.1)
	if w.spawn_site == &"":
		_msg("monde : spawn_site vide")
	elif w.find_site(w.spawn_site) == null:
		_msg("monde : spawn_site inconnu '%s'" % w.spawn_site)
	var site_ids: Dictionary = {}
	for b: BiomeDef in w.biomes:
		if b == null:
			_msg("monde : biome vide")
			continue
		for s: SiteDef in b.sites:
			if s != null:
				if s.id == &"":
					_msg("biome '%s' : site sans id" % b.id)
				elif site_ids.has(s.id):
					_msg("site '%s' en double" % s.id)
				site_ids[s.id] = true
				_check_scene_path("site '%s'" % s.id, s.scene_path, false)
		for sc: ScatterRule in b.scatter:
			if sc != null:
				_check_scene_path("biome '%s' (dispersion)" % b.id, sc.scene_path, false)
				_check_scatter(b, sc)
	_check_road_access(w)
	if w.weather != null:
		_check_weather(w.weather)


## Météo du monde (ARCHI §15.1) : cadence, transitions, éclairs et vent sensés ; quatre états aux valeurs bornées.
## Une météo invalide n'est pas appliquée au jeu (toujours ensoleillé) : ce message est le seul signal.
func _check_weather(d: WeatherDef) -> void:
	var ctx := "monde (météo)"
	if not (d.change_period_s >= 10.0 and d.change_period_s <= 86400.0):
		_msg("%s : change_period_s %s hors [10 ; 86400] s" % [ctx, d.change_period_s])
	if not (d.blend >= 0.0 and d.blend < Weather.MAX_BLEND):
		_msg("%s : blend %s hors [0 ; %s[" % [ctx, d.blend, Weather.MAX_BLEND])
	if not (d.flash_slot_s >= 0.5 and d.flash_slot_s <= 60.0):
		_msg("%s : flash_slot_s %s hors [0,5 ; 60] s" % [ctx, d.flash_slot_s])
	if not (d.flash_duration_s >= 0.05 and d.flash_duration_s <= d.flash_slot_s):
		_msg("%s : flash_duration_s %s hors [0,05 ; flash_slot_s]" % [ctx, d.flash_duration_s])
	if not (d.wind_direction.length() > 0.0001):
		_msg("%s : wind_direction nulle" % ctx)
	if not (d.wind_veer_deg >= 0.0 and d.wind_veer_deg <= 180.0):
		_msg("%s : wind_veer_deg %s hors [0 ; 180]" % [ctx, d.wind_veer_deg])
	var total := 0.0
	var states := d.states()
	for n in range(states.size()):
		var st := states[n]
		var sctx := "%s, état %s" % [ctx, Weather.STATES[n]]
		if st == null:
			_msg("%s : réglages absents" % sctx)
			continue
		if not (st.chance >= 0.0):
			_msg("%s : chance %s négative" % [sctx, st.chance])
		else:
			total += st.chance
		for f: StringName in [&"cloud_cover", &"rain", &"storm", &"shadow_opacity", &"ambient_grey"]:
			_check_range(sctx, f, float(st.get(f)), 0.0, 1.0)
		for f: StringName in [&"sun_energy", &"ambient_energy"]:
			_check_range(sctx, f, float(st.get(f)), 0.0, 2.0)
		if not (st.fog_distance > 0.0 and st.fog_distance <= 2.0):
			_msg("%s : fog_distance %s hors ]0 ; 2]" % [sctx, st.fog_distance])
		_check_range(sctx, &"wind_strength", st.wind_strength, 0.0, 10.0)
		if n == states.size() - 1:
			if d.flash_slot_s > 0.0:
				_check_range(sctx, &"lightning_per_min", st.lightning_per_min, 0.0, 60.0 / d.flash_slot_s)
		elif st.lightning_per_min != 0.0:
			_msg("%s : lightning_per_min %s (les éclairs n'existent que dans l'orage : 0 attendu)" % [sctx, st.lightning_per_min])
	if not (total > 0.0):
		_msg("%s : somme des chance nulle (aucun état ne peut être tiré)" % ctx)


func _check_range(ctx: String, field: StringName, v: float, lo: float, hi: float) -> void:
	if not (v >= lo and v <= hi):
		_msg("%s : %s %s hors [%s ; %s]" % [ctx, field, v, lo, hi])


## Champs de variété d'une règle de dispersion (ARCHI §15) : une valeur absurde est signalée, jamais corrigée.
func _check_scatter(b: BiomeDef, sc: ScatterRule) -> void:
	var ctx := "biome '%s' (dispersion %s)" % [b.id, sc.scene_path.get_file()]
	if sc.per_chunk < 0:
		_msg("%s : per_chunk négatif (%d)" % [ctx, sc.per_chunk])
	if sc.scale_min <= 0.0 or sc.scale_max < sc.scale_min:
		_msg("%s : échelle invalide [%s, %s] (0 < scale_min ≤ scale_max)" % [ctx, sc.scale_min, sc.scale_max])
	if sc.height_jitter < 0.0 or sc.height_jitter > 0.5:
		_msg("%s : height_jitter %s hors [0, 0.5]" % [ctx, sc.height_jitter])
	if sc.min_height < 0.0:
		_msg("%s : min_height %s < 0 (décor dans l'eau)" % [ctx, sc.min_height])
	if sc.max_height < 0.0 or (sc.max_height > 0.0 and sc.max_height <= sc.min_height):
		_msg("%s : max_height %s invalide (0 = sans plafond, sinon > min_height %s)" % [ctx, sc.max_height, sc.min_height])
	if sc.cluster_frequency < 0.0 or sc.cluster_frequency > 1.0:
		_msg("%s : cluster_frequency %s hors [0, 1]" % [ctx, sc.cluster_frequency])
	if sc.cluster_threshold < 0.0 or sc.cluster_threshold >= 1.0:
		_msg("%s : cluster_threshold %s hors [0, 1[" % [ctx, sc.cluster_threshold])
	if sc.min_spacing < 0.0:
		_msg("%s : min_spacing négatif (%s)" % [ctx, sc.min_spacing])
	if sc.visibility_range_end < 0.0:
		_msg("%s : visibility_range_end négatif (%s)" % [ctx, sc.visibility_range_end])


## Un site road_access est desservi : une route (de n'importe quel biome) passe dans sa zone aplanie (ARCHI §15).
func _check_road_access(w: WorldDef) -> void:
	var roads: Array[RoadDef] = []
	for b: BiomeDef in w.biomes:
		if b != null:
			for r: RoadDef in b.roads:
				if r != null:
					roads.append(r)
	for s in w.all_sites():
		if not s.road_access:
			continue
		var best := INF
		for r in roads:
			var pts := r.points
			if pts.size() == 1:
				best = minf(best, s.position.distance_to(pts[0]))
			for i in range(pts.size() - 1):
				best = minf(best, s.position.distance_to(Geometry2D.get_closest_point_to_segment(s.position, pts[i], pts[i + 1])))
		if best > s.flatten_radius:
			_msg("site '%s' : road_access mais aucune route ne passe dans sa zone aplanie" % s.id)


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
	if c.lifetime_while_equipped and (c.lifetime_s <= 0.0 or c.use_mode != CardDef.UseMode.EQUIP
			or c.equip_slot == CardDef.Slot.NONE):
		_msg("%s : lifetime_while_equipped exige lifetime_s > 0 et une carte équipable (use_mode EQUIP, equip_slot)" % ctx)
	if not (c.rank in RANKS):
		_msg("%s : rang '%s' hors liste %s" % [ctx, c.rank, RANKS])
	for key: Variant in c.stat_mods:
		if not (StringName(str(key)) in STATS):
			_msg("%s : stat_mods '%s' : statistique inconnue (catalogue Db.STATS %s)" % [ctx, key, STATS])
		elif not (c.stat_mods[key] is float or c.stat_mods[key] is int):
			_msg("%s : stat_mods '%s' : valeur non numérique" % [ctx, key])
	if c.homing and (c.targeting != CardDef.Targeting.AIM or c.use_mode != CardDef.UseMode.INSTANT):
		_msg("%s : homing (autoguidé) exige targeting AIM et use_mode INSTANT" % ctx)
	if c.use_mode == CardDef.UseMode.EQUIP and c.equip_slot == CardDef.Slot.NONE:
		_msg("%s : carte EQUIP sans emplacement" % ctx)
	if c.equip_slot == CardDef.Slot.WEAPON and c.weapon == null:
		_msg("%s : arme sans WeaponDef" % ctx)
	_check_conditions(ctx + " (use_conditions)", c.use_conditions)
	for e: CardEffect in c.effects:
		if e == null:
			_msg("%s : effet vide" % ctx)
			continue
		for fault: String in e.validate():
			_msg("%s : %s" % [ctx, fault])
		for gid: StringName in e.granted_cards():
			if _check_card_ref(ctx + " (effet)", gid):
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
	_missing_dirs.clear()
	for dir_name: String in TYPE_DIRS:
		if DirAccess.open(root.path_join(dir_name)) == null:
			_missing_dirs.append(root.path_join(dir_name))   # signalé par validate() (pas une erreur de chargement)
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
