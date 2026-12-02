# Rôle : vérifie les scènes d'habillage provisoires de visuals/** (chargement, racine sans script, maillages, boîte englobante).
# Exécution : lanceur de tests headless.
extends TestCase

const Catalog := preload("res://tests/content_catalog.gd")
const Y_TOL: float = 0.03

# Dimensions prévues des visuels du catalogue (une scène ajoutée dans visuals/ n'a pas à y figurer : elle reçoit les contrôles généraux). Dimensions : [hauteur min, hauteur max, étendue horizontale max (x ou z), bas attendu (y)].
const EXPECTED: Dictionary = {
	"characters/player": [1.7, 1.85, 1.0, 0.0],
	"characters/npc_tavernkeeper": [1.7, 1.85, 1.0, 0.0],
	"characters/npc_villager": [1.7, 1.95, 1.0, 0.0],
	"characters/npc_adventurer": [1.7, 1.85, 1.0, 0.0],
	"characters/npc_smuggler": [1.7, 1.95, 1.0, 0.0],
	"characters/npc_cook": [1.7, 2.1, 1.0, 0.0],
	"characters/npc_vendor": [1.7, 1.95, 1.0, 0.0],
	"monsters/tree_monster": [2.9, 3.1, 2.8, 0.0],
	"monsters/cyclops": [3.9, 4.1, 3.0, 0.0],
	"monsters/wolf": [0.95, 1.1, 2.6, 0.0],
	"monsters/stone_golem": [2.4, 2.6, 3.0, 0.0],
	"monsters/wisp": [0.2, 0.55, 0.55, 0.65],
	"monsters/training_dummy": [1.7, 1.9, 1.4, 0.0],
	"monsters/crab": [1.0, 1.15, 2.6, 0.0],   # primitives, exemple de monstre ajouté sans code (T21)
	"items/book": [0.04, 0.1, 0.32, 0.0],
	"items/pebble": [0.05, 0.1, 0.11, 0.0],
	"items/sling_stone": [0.07, 0.09, 0.1, 0.0],
	"items/sling": [0.35, 0.45, 0.2, 0.0],
	"items/boulder": [1.55, 1.65, 1.65, 0.0],
	"items/net": [0.5, 0.8, 0.8, 0.0],
	"items/axe": [0.7, 1.2, 0.5, 0.0],
	"items/fishing_rod": [1.2, 1.6, 0.3, 0.0],
	"items/scythe": [1.0, 1.5, 0.8, 0.0],
	"items/pickaxe": [0.7, 1.2, 0.9, 0.0],
	"items/sword": [0.6, 1.1, 0.4, 0.0],
	"items/torch": [0.4, 0.8, 0.3, 0.0],
	"items/fireball": [0.39, 0.41, 0.41, 0.0],
	"props/tree": [4.0, 6.0, 3.5, 0.0],
	"props/old_oak": [8.0, 12.0, 8.0, 0.0],
	"props/rock": [1.0, 1.8, 3.0, 0.0],
	"props/wheat": [0.7, 1.1, 1.0, 0.0],
	"props/tall_grass": [0.7, 1.2, 1.0, 0.0],
	"props/pebble_pile": [0.1, 0.4, 1.0, 0.0],
	"props/iron_vein": [1.0, 1.8, 2.0, 0.0],
	"props/moon_mushroom": [0.3, 0.8, 0.7, 0.0],
	"props/fishing_spot": [0.3, 0.8, 1.5, 0.0],
	"props/baker_bench": [1.0, 1.4, 2.5, 0.0],
	"props/kitchen": [1.0, 2.0, 3.0, 0.0],
	"props/forge": [1.8, 3.0, 4.0, 0.0],
	"props/stonecutter_bench": [0.8, 1.4, 2.0, 0.0],
	"props/fusion_altar": [2.0, 3.0, 2.0, 0.0],
	"props/market_stall": [2.5, 3.2, 3.5, 0.0],
	"props/grave": [0.8, 1.4, 2.0, 0.0],
	"props/signpost": [1.8, 2.4, 1.5, 0.0],
	"props/camp_tent": [2.0, 3.0, 4.0, 0.0],
	"buildings/house": [4.0, 7.0, 9.0, 0.0],
	"buildings/tavern": [6.0, 9.0, 12.0, 0.0],
	"buildings/hotel": [8.0, 12.0, 13.0, 0.0],
	"buildings/bakery": [4.0, 7.0, 9.0, 0.0],
	"buildings/smithy": [4.0, 7.0, 12.0, 0.0],
	"buildings/dock": [0.5, 1.5, 12.0, 0.0],
}

# Objets tenus en main (CardDef.held_visual) : leur nœud Model porte la prise en main, les dimensions se lisent sans elle.
const HELD: Array[String] = ["items/axe", "items/pickaxe", "items/sword", "items/scythe", "items/torch",
		"items/fishing_rod", "items/sling"]


func _mesh_nodes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for child: Node in node.get_children():
		_mesh_nodes(child, out)


func _local_xform(node: Node3D, root: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var cur: Node3D = node
	while cur != root:
		t = cur.transform * t
		cur = cur.get_parent() as Node3D
	return t


func _bounds(root: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_mesh_nodes(root, meshes)
	var box: AABB
	var first: bool = true
	for mi: MeshInstance3D in meshes:
		var b: AABB = _local_xform(mi, root) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func test_list_complete() -> void:
	var found := Catalog.visual_keys()
	assert_true(found.size() >= 51, "au moins les 51 scènes du catalogue (%d trouvées)" % found.size())
	for key: String in EXPECTED:
		assert_true(FileAccess.file_exists("res://visuals/%s.tscn" % key), "scène absente : %s" % key)


## Toute scène de visuals/ (listée ou non dans EXPECTED) : se charge, racine Node3D nue, au moins un maillage, boîte non vide.
func test_every_scene_on_disk_is_sound() -> void:
	for key: String in Catalog.visual_keys():
		var packed: PackedScene = load("res://visuals/%s.tscn" % key) as PackedScene
		assert_not_null(packed, "chargement : %s" % key)
		if packed == null:
			continue
		var root: Node3D = packed.instantiate() as Node3D
		assert_not_null(root, "racine Node3D : %s" % key)
		if root == null:
			continue
		assert_eq(root.get_class(), "Node3D", "racine exactement Node3D : %s" % key)
		assert_null(root.get_script(), "racine sans script : %s" % key)
		var meshes: Array[MeshInstance3D] = []
		_mesh_nodes(root, meshes)
		assert_true(meshes.size() >= 1, "au moins un maillage : %s" % key)
		if not meshes.is_empty():
			var box: AABB = _bounds(root)
			assert_true(box.size.y > 0.0 and maxf(box.size.x, box.size.z) > 0.0, "boîte non vide : %s" % key)
			if not EXPECTED.has(key):
				print("    visuel sans dimensions attendues (contrôles généraux seulement) : %s" % key)
		root.free()


func test_each_scene() -> void:
	for key: String in EXPECTED:
		var spec: Array = EXPECTED[key]
		var packed: PackedScene = load("res://visuals/%s.tscn" % key) as PackedScene
		assert_not_null(packed, "chargement : %s" % key)
		if packed == null:
			continue
		var root: Node3D = packed.instantiate() as Node3D
		assert_not_null(root, "racine Node3D : %s" % key)
		if root == null:
			continue
		assert_eq(root.get_class(), "Node3D", "racine exactement Node3D : %s" % key)
		assert_null(root.get_script(), "racine sans script : %s" % key)
		var meshes: Array[MeshInstance3D] = []
		_mesh_nodes(root, meshes)
		assert_true(meshes.size() >= 1, "au moins un maillage : %s" % key)
		if meshes.is_empty():
			root.free()
			continue
		for mi: MeshInstance3D in meshes:
			assert_not_null(mi.mesh, "maillage non vide : %s/%s" % [key, mi.name])
		# Objet tenu en main : Model est posé dans le repère de la main (ARCHI §8.3), on mesure le modèle dans son propre repère.
		var frame: Node3D = root.get_node("Model") as Node3D if HELD.has(key) else root
		assert_not_null(frame, "nœud Model : %s" % key)
		if frame == null:
			root.free()
			continue
		var box: AABB = _bounds(frame)
		var h: float = box.size.y
		var w: float = maxf(box.size.x, box.size.z)
		assert_true(h >= float(spec[0]) and h <= float(spec[1]),
				"%s : hauteur %.2f hors [%.2f, %.2f]" % [key, h, spec[0], spec[1]])
		assert_true(w <= float(spec[2]), "%s : étendue %.2f > %.2f" % [key, w, spec[2]])
		assert_true(absf(box.position.y - float(spec[3])) <= Y_TOL,
				"%s : bas à y = %.3f, attendu %.2f" % [key, box.position.y, spec[3]])
		root.free()


func test_cyclops_eye_marker() -> void:
	var root: Node3D = (load("res://visuals/monsters/cyclops.tscn") as PackedScene).instantiate() as Node3D
	var eye: Node = root.get_node_or_null("zone_eye")
	assert_not_null(eye, "zone_eye présent")
	if eye != null:
		assert_true(eye is Marker3D, "zone_eye est un Marker3D")
		var p: Vector3 = (eye as Marker3D).position
		assert_true(p.z < -0.5, "œil à l'avant (−Z)")
		assert_true(p.y > 2.5 and p.y < 3.9, "œil à hauteur de tête")
	root.free()
