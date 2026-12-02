# Rôle : repères de quêtes de la carte, calculés depuis le journal LOCAL des quêtes visibles — zones où l'on progresse
# (cercles « chasse » autour des MonsterSpawner, « récolte » autour des GatherNode) et PNJ mis en évidence (à qui
# parler ou remettre, marchand qui vend la carte demandée, quête à prendre) — ARCHI §9.2.
# Règles objectif → repère (QuestObjective.event + filters) :
#   monster_killed / monster_hit (monster_id) → zones des spawners de ce monstre ;
#   gathered (kind) → zones des points de récolte de ce kind ;
#   delivered / card_obtained (card_id) → sources de la carte : points de récolte dont la quête cachée de récolte
#     la donne (GiveCardAction), spawners des monstres dont le butin la contient (MonsterDef.loot), PNJ marchands qui
#     la vendent (OpenTradeAction de leur dialogue → recette de magasin qui la produit) ;
#   delivered / npc_talked (npc_id) → PNJ cible.
# Un objectif atteint ou sans source connue ne donne rien. Seules les quêtes du journal local (visibles) sont lues :
# une quête cachée n'apparaît jamais (ses données de récolte servent seulement à savoir quelle carte donne un kind).
# Exécution : client, fil principal (appelé sur Events.quest_log_changed et à l'arrivée de la carte). Statique.
extends RefCounted

const KIND_MONSTER := &"monster"
const KIND_RESOURCE := &"resource"
const NPC_TARGET := &"target"        # à qui parler, remettre une carte, ou marchand qui la vend : « ? »
const NPC_OFFER := &"offer"          # quête visible pas encore prise : « ! »

const GATHER_PAD_M := 6.0            # marge autour d'un point de récolte
const MONSTER_PAD_MIN_M := 5.0       # marge minimale autour d'un spawner (sinon l'errance du monstre, bornée)
const MONSTER_PAD_MAX_M := 16.0
const MERGE_GAP_M := 14.0            # deux cercles plus proches que cela n'en font qu'un


## {zones: Array[Dictionary], npcs: Dictionary, objectives: Dictionary}
## zones : {kind: KIND_*, pos: Vector2 (x, z monde), radius: float (m), label: String, group: String « quête:i »} ;
## npcs : npc_id → NPC_TARGET | NPC_OFFER ; objectives : « quête:i » → true si l'objectif a au moins un repère.
## entries : Quests.get_local_log() (seules ses quêtes actives comptent). points null : rien.
static func compute(points: MapPoints, entries: Array[Dictionary]) -> Dictionary:
	var zones: Array[Dictionary] = []
	var npcs: Dictionary = {}
	var objectives: Dictionary = {}
	var out := {"zones": zones, "npcs": npcs, "objectives": objectives}
	if points == null:
		return out
	var known: Dictionary = {}   # id de quête du journal → état
	for entry: Dictionary in entries:
		known[StringName(str(entry.get("id", "")))] = StringName(str(entry.get("state", "")))
	for entry: Dictionary in entries:
		if StringName(str(entry.get("state", ""))) != &"active":
			continue
		var q := Db.quest(StringName(str(entry.get("id", ""))))
		if q == null or q.hidden:
			continue   # le journal ne contient jamais de quête cachée ; garde-fou
		var progress: Array = entry.get("objectives", [])
		var k := 0
		for obj: QuestObjective in q.objectives:
			if obj == null:
				continue   # le journal saute aussi les objectifs nuls (Quests._build_log)
			var i := k
			k += 1
			if i < progress.size() and progress[i] is Dictionary:
				var p := progress[i] as Dictionary
				if int(p.get("value", 0)) >= int(p.get("count", 1)):
					continue
			var group := "%s:%d" % [q.id, i]
			var before := zones.size()
			var had_npc := _objective_marks(points, obj, group, zones, npcs)
			if had_npc or zones.size() > before:
				objectives[group] = true
	for npc_id: StringName in _offering_npcs(points, known):
		if not npcs.has(npc_id):
			npcs[npc_id] = NPC_OFFER
	return out


## Cercles regroupés : chaque cercle {pos, radius} absorbe ses voisins à moins de MERGE_GAP_M (cercle englobant).
static func merge_circles(circles: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in circles:
		out.append({"pos": c["pos"], "radius": float(c["radius"])})
	var merged := true
	while merged:
		merged = false
		for a in range(out.size()):
			for b in range(a + 1, out.size()):
				var ca: Dictionary = out[a]
				var cb: Dictionary = out[b]
				var d := (ca["pos"] as Vector2).distance_to(cb["pos"])
				if d <= float(ca["radius"]) + float(cb["radius"]) + MERGE_GAP_M:
					out[a] = _enclosing(ca, cb)
					out.remove_at(b)
					merged = true
					break
			if merged:
				break
	return out


# --- Interne -------------------------------------------------------------------------------------

## Repères d'un objectif ajoutés à zones / npcs ; vrai si un PNJ est désigné.
static func _objective_marks(points: MapPoints, obj: QuestObjective, group: String, zones: Array[Dictionary],
		npcs: Dictionary) -> bool:
	var f := obj.filters
	var had_npc := false
	match obj.event:
		&"monster_killed", &"monster_hit":
			if f.has("monster_id"):
				_add_monster_zones(points, StringName(str(f["monster_id"])), group, zones)
		&"gathered":
			if f.has("kind"):
				var kind := StringName(str(f["kind"]))
				_add_gather_zones(points, kind, _gather_label(kind, obj.text), group, zones)
		&"delivered", &"card_obtained":
			if f.has("card_id"):
				had_npc = _add_card_sources(points, StringName(str(f["card_id"])), group, zones, npcs)
	if obj.event in [&"delivered", &"npc_talked"] and f.has("npc_id"):
		var npc_id := StringName(str(f["npc_id"]))
		if not points.find_npc(npc_id).is_empty():
			npcs[npc_id] = NPC_TARGET
			had_npc = true
	return had_npc


static func _add_monster_zones(points: MapPoints, monster_id: StringName, group: String, zones: Array[Dictionary]) -> void:
	var def := Db.monster(monster_id)
	var pad := MONSTER_PAD_MIN_M
	if def != null:
		pad = clampf(def.wander_radius_m, MONSTER_PAD_MIN_M, MONSTER_PAD_MAX_M)
	var raw: Array[Dictionary] = []
	for s in points.spawners:
		if s["monster_id"] == monster_id:
			raw.append({"pos": s["pos"], "radius": float(s["radius"]) + pad})
	var label := def.display_name if def != null and def.display_name != "" else String(monster_id)
	_append(zones, merge_circles(raw), KIND_MONSTER, label, group)


static func _add_gather_zones(points: MapPoints, kind: StringName, label: String, group: String,
		zones: Array[Dictionary]) -> void:
	var raw: Array[Dictionary] = []
	for g in points.gathers:
		if g["kind"] == kind:
			raw.append({"pos": g["pos"], "radius": GATHER_PAD_M})
	_append(zones, merge_circles(raw), KIND_RESOURCE, label, group)


## Sources de card_id : récolte, butin, marchand. Vrai si un marchand est désigné.
static func _add_card_sources(points: MapPoints, card_id: StringName, group: String, zones: Array[Dictionary],
		npcs: Dictionary) -> bool:
	var card_name := _card_name(card_id)
	for kind in _gather_kinds_giving(card_id):
		_add_gather_zones(points, kind, card_name, group, zones)
	var seen: Dictionary = {}
	for s in points.spawners:
		var mid: StringName = s["monster_id"]
		if seen.has(mid):
			continue
		seen[mid] = true
		var def := Db.monster(mid)
		if def == null:
			continue
		for rule: LootRule in def.loot:
			if rule != null and rule.card_id == card_id:
				_add_monster_zones(points, mid, group, zones)
				break
	var had_npc := false
	for npc_id in _npc_ids(points):
		if _sells(npc_id, card_id):
			npcs[npc_id] = NPC_TARGET
			had_npc = true
	return had_npc


## kinds de récolte dont une quête cachée de récolte (objectifs tous « gathered » par kind) donne card_id.
static func _gather_kinds_giving(card_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for q: QuestDef in Db.all_quests():
		if q == null or not q.hidden or not _gives(q, card_id):
			continue
		for kind in _gather_kinds_of(q):
			if not out.has(kind):
				out.append(kind)
	return out


## kinds des objectifs de q si tous sont « gathered » filtrés par kind ; vide sinon.
static func _gather_kinds_of(q: QuestDef) -> Array[StringName]:
	var out: Array[StringName] = []
	for obj: QuestObjective in q.objectives:
		if obj == null:
			continue
		if obj.event != &"gathered" or not obj.filters.has("kind"):
			return []
		out.append(StringName(str(obj.filters["kind"])))
	return out


static func _gives(q: QuestDef, card_id: StringName) -> bool:
	for a: Action in q.rewards:
		if a is GiveCardAction and (a as GiveCardAction).card_id == card_id:
			return true
	return false


## Nom d'une zone de récolte : la carte que donne ce kind (quête cachée de récolte), sinon le texte de l'objectif.
static func _gather_label(kind: StringName, fallback: String) -> String:
	for q: QuestDef in Db.all_quests():
		if q == null or not q.hidden or not _gather_kinds_of(q).has(kind):
			continue
		for a: Action in q.rewards:
			if a is GiveCardAction:
				return _card_name((a as GiveCardAction).card_id)
	return fallback


static func _card_name(card_id: StringName) -> String:
	var c := Db.card(card_id)
	return c.display_name if c != null and c.display_name != "" else String(card_id)


## Le dialogue du PNJ ouvre-t-il un magasin dont une recette produit card_id sans la consommer (achat, troc) ?
static func _sells(npc_id: StringName, card_id: StringName) -> bool:
	for choice in _choices_of(npc_id):
		for a: Action in choice.actions:
			if not a is OpenTradeAction:
				continue
			for r: RecipeDef in Db.recipes_for((a as OpenTradeAction).station_id):
				if _amounts_have(r.outputs, card_id) and not _amounts_have(r.inputs, card_id):
					return true
	return false


static func _amounts_have(list: Array[CardAmount], card_id: StringName) -> bool:
	for ca: CardAmount in list:
		if ca != null and ca.card_id == card_id:
			return true
	return false


## PNJ qui proposent une quête VISIBLE absente du journal local (choix de dialogue à StartQuestAction dont les
## conditions sur des quêtes visibles passent d'après ce journal ; les autres conditions sont ignorées).
static func _offering_npcs(points: MapPoints, known: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for npc_id in _npc_ids(points):
		for choice in _choices_of(npc_id):
			if _offers_quest(choice, known):
				out.append(npc_id)
				break
	return out


static func _offers_quest(choice: DialogueChoice, known: Dictionary) -> bool:
	for a: Action in choice.actions:
		if not a is StartQuestAction:
			continue
		var qid := (a as StartQuestAction).quest_id
		var q := Db.quest(qid)
		if q == null or q.hidden or known.has(qid):
			continue
		if _visible_conditions_pass(choice.conditions, known):
			return true
	return false


static func _visible_conditions_pass(conditions: Array[Condition], known: Dictionary) -> bool:
	for c: Condition in conditions:
		if not c is QuestStateCondition:
			continue
		var qc := c as QuestStateCondition
		var q := Db.quest(qc.quest_id)
		if q == null or q.hidden:
			continue   # quête cachée : état inconnu du client
		var state: StringName = known.get(qc.quest_id, &"none")
		if (state == qc.state) == qc.negate:
			return false
	return true


static func _choices_of(npc_id: StringName) -> Array[DialogueChoice]:
	var out: Array[DialogueChoice] = []
	var def := Db.npc(npc_id)
	if def == null:
		return out
	var d := Db.dialogue(def.dialogue_id)
	if d == null:
		return out
	for n: DialogueNode in d.nodes:
		if n == null:
			continue
		for c: DialogueChoice in n.choices:
			if c != null:
				out.append(c)
	return out


static func _npc_ids(points: MapPoints) -> Array[StringName]:
	var out: Array[StringName] = []
	for n in points.npcs:
		if not out.has(n["npc_id"]):
			out.append(n["npc_id"])
	return out


static func _append(zones: Array[Dictionary], circles: Array[Dictionary], kind: StringName, label: String,
		group: String) -> void:
	for c in circles:
		zones.append({"kind": kind, "pos": c["pos"], "radius": c["radius"], "label": label, "group": group})


## Plus petit cercle contenant a et b.
static func _enclosing(a: Dictionary, b: Dictionary) -> Dictionary:
	var pa: Vector2 = a["pos"]
	var pb: Vector2 = b["pos"]
	var ra := float(a["radius"])
	var rb := float(b["radius"])
	var d := pa.distance_to(pb)
	if d + rb <= ra:
		return a
	if d + ra <= rb:
		return b
	var r := (d + ra + rb) * 0.5
	return {"pos": pa + (pb - pa) / d * (r - ra), "radius": r}
