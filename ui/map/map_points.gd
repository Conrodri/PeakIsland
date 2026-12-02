# Rôle : points fixes des scènes de sites pour la carte — PNJ (NPC), points d'apparition de monstres (MonsterSpawner)
# et points de récolte (GatherNode), avec leur position monde (x, z). Lus dans l'état des scènes (PackedScene /
# SceneState, sous-scènes de parts/ comprises, transformations composées), SANS instancier : un PNJ déplacé dans
# une scène suit tout seul. Aucune entité vivante (ni monstre, ni joueur) — ARCHI §9.2.
# Exécution : client. scan() est appelable dans WorkerThreadPool (la tâche de la carte, hud.gd : les scènes lues sont
# relâchées sur le fil principal) ; le résultat est rangé dans MapData.points (même cache que l'image).
class_name MapPoints
extends RefCounted

const MAX_DEPTH := 8                 # imbrication maximale de sous-scènes suivie

## {npc_id: StringName, pos: Vector2, site_id: StringName}, dans l'ordre des sites puis des scènes.
var npcs: Array[Dictionary] = []
## {monster_id: StringName, pos: Vector2, radius: float, only_night: bool, site_id: StringName}
var spawners: Array[Dictionary] = []
## {kind: StringName, pos: Vector2, site_id: StringName}
var gathers: Array[Dictionary] = []


## Points de tous les sites de def (scènes lues une fois chacune). Site sans scène ou illisible : ignoré (le
## streaming et Db.validate le signalent déjà). keep reçoit les scènes chargées : dans une tâche, l'appelant les
## garde jusqu'au fil principal, pour que leurs ressources (matériaux, maillages) n'y soient jamais libérées.
static func scan(def: WorldDef, keep: Array[PackedScene] = []) -> MapPoints:
	var out := MapPoints.new()
	if def == null:
		return out
	var flat_cache: Dictionary = {}   # chemin de scène → nœuds aplatis (une sous-scène commune n'est lue qu'une fois)
	for site: SiteDef in def.all_sites():
		if site.scene_path == "" or not ResourceLoader.exists(site.scene_path):
			continue
		var packed := ResourceLoader.load(site.scene_path, "PackedScene") as PackedScene
		if packed == null:
			continue
		keep.append(packed)
		out.add_scene(packed, site.position, site.id, flat_cache)
	return out


## Ajoute les points de la scène packed posée comme un site : racine en (centre.x, ?, centre.y), rotation de sa
## racine conservée (comme ChunkStreamer._instantiate_site). flat_cache : cache partagé entre scènes (facultatif).
func add_scene(packed: PackedScene, centre: Vector2, site_id: StringName, flat_cache: Dictionary = {}) -> void:
	var nodes := _flatten(packed, flat_cache, 0)
	var globals: Dictionary = {}     # chemin → Transform3D monde
	for path: String in nodes:
		var entry: Dictionary = nodes[path]
		var local := _transform_of(entry["props"])
		var xform: Transform3D
		if path == ".":
			xform = Transform3D(local.basis, Vector3(centre.x, 0.0, centre.y))
		else:
			xform = _parent_global(globals, String(entry["parent"])) * local
		globals[path] = xform
		var script := entry["props"].get("script") as Script
		if script == null:
			continue
		var at := Vector2(xform.origin.x, xform.origin.z)
		var props: Dictionary = entry["props"]
		match _known_class(script):
			&"NPC":
				var npc_id := StringName(str(props.get("npc_id", "")))
				if npc_id != &"":
					npcs.append({"npc_id": npc_id, "pos": at, "site_id": site_id})
			&"MonsterSpawner":
				var monster_id := StringName(str(props.get("monster_id", "")))
				if monster_id != &"":
					spawners.append({"monster_id": monster_id, "pos": at, "site_id": site_id,
						"radius": maxf(0.0, float(_prop(props, script, &"radius", 0.0))),
						"only_night": bool(_prop(props, script, &"only_night", false))})
			&"GatherNode":
				var kind := StringName(str(props.get("kind", "")))
				if kind != &"":
					gathers.append({"kind": kind, "pos": at, "site_id": site_id})


## PNJ d'identifiant npc_id ({} si absent de toutes les scènes).
func find_npc(npc_id: StringName) -> Dictionary:
	for n in npcs:
		if n["npc_id"] == npc_id:
			return n
	return {}


# --- Interne -------------------------------------------------------------------------------------

## Nœuds de packed, sous-scènes dépliées : chemin (« . » = racine, « A/B ») → {parent: String, props: Dictionary}.
## Les propriétés d'une instance partent de celles de la racine de sa scène, surchargées par la scène qui l'instancie ;
## l'ordre d'insertion place toujours un parent avant ses enfants.
static func _flatten(packed: PackedScene, cache: Dictionary, depth: int) -> Dictionary:
	var key := packed.resource_path
	if key != "" and cache.has(key):
		return cache[key]
	var nodes: Dictionary = {}
	if depth > MAX_DEPTH:
		return nodes
	var state := packed.get_state()
	for i in range(state.get_node_count()):
		var path := _norm(str(state.get_node_path(i)))
		var parent := _norm(str(state.get_node_path(i, true))) if i > 0 else ""
		var inst := state.get_node_instance(i)
		if inst != null:
			var sub := _flatten(inst, cache, depth + 1)
			for sub_path: String in sub:
				var sub_entry: Dictionary = sub[sub_path]
				var full := path if sub_path == "." else _join(path, sub_path)
				var full_parent := parent if sub_path == "." else _join(path, String(sub_entry["parent"]))
				nodes[full] = {"parent": full_parent, "props": (sub_entry["props"] as Dictionary).duplicate()}
		var props: Dictionary = {}
		for j in range(state.get_node_property_count(i)):
			props[state.get_node_property_name(i, j)] = state.get_node_property_value(i, j)
		if nodes.has(path):
			(nodes[path]["props"] as Dictionary).merge(props, true)   # surcharge d'une instance ou d'un de ses nœuds
		else:
			nodes[path] = {"parent": parent, "props": props}
	if key != "":
		cache[key] = nodes
	return nodes


## « ./A/B » → « A/B » ; racine → « . ».
static func _norm(path: String) -> String:
	if path == "" or path == ".":
		return "."
	return path.trim_prefix("./")


static func _join(base: String, sub: String) -> String:
	if base == ".":
		return sub
	if sub == ".":
		return base
	return base + "/" + sub


## Transformation monde du parent ; parent inconnu (nœud d'une sous-scène non relu) : l'ancêtre connu le plus proche.
static func _parent_global(globals: Dictionary, parent: String) -> Transform3D:
	var p := parent
	while not globals.has(p):
		if p == "." or p == "":
			return Transform3D.IDENTITY
		var cut := p.rfind("/")
		p = "." if cut < 0 else p.substr(0, cut)
	return globals[p]


static func _transform_of(props: Dictionary) -> Transform3D:
	var t: Variant = props.get("transform")
	if t is Transform3D:
		return t
	var out := Transform3D.IDENTITY
	if props.get("position") is Vector3:
		out.origin = props["position"]
	return out


## Nom de classe connu (NPC, MonsterSpawner, GatherNode) du script ou de l'un de ses ancêtres ; &"" sinon.
static func _known_class(script: Script) -> StringName:
	var s := script
	while s != null:
		var cls := s.get_global_name()
		if cls in [&"NPC", &"MonsterSpawner", &"GatherNode"]:
			return cls
		s = s.get_base_script()
	return &""


## Propriété exportée : valeur posée dans la scène, sinon la valeur par défaut du script.
static func _prop(props: Dictionary, script: Script, name: StringName, fallback: Variant) -> Variant:
	if props.has(name):
		return props[name]
	var v: Variant = script.get_property_default_value(name)
	return fallback if v == null else v
