# Rôle : découverte du contenu par les tests (T22) — parcourt data/ et visuals/ pour que les tests n'aient plus de catalogue écrit à la main.
# Exécution : tests (fonctions statiques, sans état). Lit les dossiers directement, comme le fait Db au démarrage.
# Ajouter un fichier .tres dans data/<type>/ suffit : il apparaît ici, et les tests génériques le vérifient.
extends RefCounted

const DATA := "res://data"


## Identifiants (noms de fichier sans extension) des .tres de data/<type>/, triés.
static func ids(type_dir: String) -> Array[StringName]:
	return ids_at(DATA.path_join(type_dir))


## Identifiants des .tres d'un dossier quelconque (chemin res://), triés.
static func ids_at(dir_path: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for f: String in DirAccess.get_files_at(dir_path):
		var fname := f.trim_suffix(".remap")
		if fname.get_extension() == "tres":
			out.append(StringName(fname.get_basename()))
	out.sort()
	return out


## Définitions chargées de data/<type>/ : id → ressource.
static func defs(type_dir: String) -> Dictionary:
	var out: Dictionary = {}
	for id: StringName in ids(type_dir):
		var res := load(DATA.path_join(type_dir).path_join(String(id) + ".tres"))
		if res != null:
			out[id] = res
	return out


static func card_ids() -> Array[StringName]:
	return ids("cards")


static func npc_ids() -> Array[StringName]:
	return ids("npcs")


static func monster_ids() -> Array[StringName]:
	return ids("monsters")


static func recipes() -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r: Variant in defs("recipes").values():
		if r is RecipeDef:
			out.append(r)
	return out


static func monsters() -> Array[MonsterDef]:
	var out: Array[MonsterDef] = []
	for m: Variant in defs("monsters").values():
		if m is MonsterDef:
			out.append(m)
	return out


## Clés (« monsters/wolf ») des scènes d'habillage de visuals/**, triées.
static func visual_keys() -> Array[String]:
	var out: Array[String] = []
	_collect_visuals("res://visuals", "", out)
	out.sort()
	return out


static func _collect_visuals(dir: String, prefix: String, out: Array[String]) -> void:
	for f: String in DirAccess.get_files_at(dir):
		var fname := f.trim_suffix(".remap")
		if fname.get_extension() == "tscn":
			out.append(prefix + fname.get_basename())
	for d: String in DirAccess.get_directories_at(dir):
		_collect_visuals(dir.path_join(d), prefix + d + "/", out)
