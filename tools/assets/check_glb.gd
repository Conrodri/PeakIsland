# Rôle : contrôle d'un .glb importé (triangles, boîte englobante, nœuds, animations) — ARCHI §17.3.
# Exécution : Godot headless, lancé par tools/assets/check_glb.ps1 (ne se lance pas seul).
# Usage : godot --headless --path . --script res://tools/assets/check_glb.gd -- <res://chemin.glb> <budget> <animated 0|1> [<anim1,anim2,...>]
# Sortie : lignes « CHECK_GLB … » ; code de sortie 0 = conforme, 1 = violation, 2 = erreur d'utilisation.
extends SceneTree

const ATTACK_MIN_S: float = 0.7
const ATTACK_MAX_S: float = 1.2
const REQUIRED_ANIMS: Array[String] = ["idle", "run", "attack"]


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("CHECK_GLB usage : <res://chemin.glb> <budget> <animated 0|1>")
		quit(2)
		return
	var required: PackedStringArray = PackedStringArray()
	if args.size() > 3 and not args[3].strip_edges().is_empty():
		required = args[3].split(",", false)
	quit(_check(args[0], int(args[1]), args[2] == "1", required))


func _check(path: String, budget: int, animated: bool, required: PackedStringArray = PackedStringArray()) -> int:
	if not ResourceLoader.exists(path):
		printerr("CHECK_GLB ERREUR : %s n'est pas importé (fichier absent ou import échoué)" % path)
		return 2
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		printerr("CHECK_GLB ERREUR : %s se charge mais n'est pas une scène" % path)
		return 2
	var root: Node = packed.instantiate()
	var violations: Array[String] = []

	var stats: Dictionary = {"tris": 0, "aabb": AABB(), "has": false, "names": []}
	_walk(root, root, Transform3D.IDENTITY, stats)
	var tris: int = stats["tris"]
	var aabb: AABB = stats["aabb"]
	print("CHECK_GLB fichier : %s" % path)
	print("CHECK_GLB triangles : %d (budget %d)" % [tris, budget])
	print("CHECK_GLB boite : taille (%.3f, %.3f, %.3f) m, bas y=%.3f, centre xz=(%.3f, %.3f)" % [
		aabb.size.x, aabb.size.y, aabb.size.z, aabb.position.y,
		aabb.position.x + aabb.size.x / 2.0, aabb.position.z + aabb.size.z / 2.0])
	print("CHECK_GLB noeuds : %s" % ", ".join(stats["names"]))
	if tris > budget:
		violations.append("budget de triangles dépassé : %d > %d" % [tris, budget])
	if not bool(stats["has"]):
		violations.append("aucun maillage")

	var anims: Dictionary = {}
	for n in root.find_children("*", "AnimationPlayer", true, false):
		var player: AnimationPlayer = n as AnimationPlayer
		for a in player.get_animation_list():
			anims[String(a)] = player.get_animation(a).length
	var parts: Array[String] = []
	for k: Variant in anims.keys():
		parts.append("%s=%.3fs" % [k, anims[k]])
	print("CHECK_GLB animations : %s" % ("aucune" if parts.is_empty() else ", ".join(parts)))
	if animated:
		for req in REQUIRED_ANIMS:
			if not anims.has(req):
				violations.append("animation manquante : %s" % req)
		if anims.has("attack"):
			var d: float = anims["attack"]
			if d < ATTACK_MIN_S or d > ATTACK_MAX_S:
				violations.append("attack dure %.3f s (attendu %.1f à %.1f s)" % [d, ATTACK_MIN_S, ATTACK_MAX_S])
	for req in required:
		var name: String = req.strip_edges()
		if not anims.has(name):
			violations.append("animation requise manquante : %s" % name)
	root.free()
	for v in violations:
		printerr("CHECK_GLB VIOLATION : %s" % v)
	print("CHECK_GLB %s" % ("OK" if violations.is_empty() else "ECHEC"))
	return 0 if violations.is_empty() else 1


func _walk(root: Node, node: Node, parent_xf: Transform3D, stats: Dictionary) -> void:
	var xf: Transform3D = parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	(stats["names"] as Array).append("%s<%s>" % [("." if node == root else String(root.get_path_to(node))), node.get_class()])
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			stats["tris"] = int(stats["tris"]) + mi.mesh.get_faces().size() / 3
			var box: AABB = xf * mi.mesh.get_aabb()
			if bool(stats["has"]):
				stats["aabb"] = (stats["aabb"] as AABB).merge(box)
			else:
				stats["aabb"] = box
				stats["has"] = true
	for c in node.get_children():
		_walk(root, c, xf, stats)
