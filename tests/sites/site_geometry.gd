# Rôle : géométrie des scènes de site pour les tests — parcours des nœuds, repère relatif à la racine (la scène n'est
# pas dans l'arbre) et contrôle de dégagement d'un point vis-à-vis des corps statiques.
# Exécution : tests (fonctions statiques, sans état) ; utilisé par test_sites.gd et test_blemont_tutorial.gd.
extends RefCounted

const CLEARANCE := 0.6   # marge (m) autour d'un corps statique pour un point dégagé


static func descendants(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in root.get_children():
		out.append(c)
		out.append_array(descendants(c))
	return out


## Transformation de n relative à la racine du site.
static func local_xform(root: Node, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Nom de la forme statique (boîte ou cylindre) qui occupe p (repère du site, y = sol), marge comprise ; "" si dégagé.
## layers : couches des corps qui comptent (WORLD = ce qui gêne le déplacement ; + CAMERA pour un point où la caméra
## doit aussi être libre).
static func blocked(root: Node3D, p: Vector3, layers: int = Layers.WORLD) -> String:
	for n in descendants(root):
		var cs := n as CollisionShape3D
		if cs == null or not (cs.get_parent() is StaticBody3D):
			continue
		if ((cs.get_parent() as StaticBody3D).collision_layer & layers) == 0:
			continue
		var inv := local_xform(root, cs).affine_inverse()
		for h: float in [0.3, 1.0, 1.7]:
			var q := inv * Vector3(p.x, p.y + h, p.z)
			if cs.shape is BoxShape3D:
				var half := (cs.shape as BoxShape3D).size * 0.5 + Vector3.ONE * CLEARANCE
				if absf(q.x) <= half.x and absf(q.y) <= half.y and absf(q.z) <= half.z:
					return cs.name
			elif cs.shape is CylinderShape3D:
				var cyl := cs.shape as CylinderShape3D
				if Vector2(q.x, q.z).length() <= cyl.radius + CLEARANCE and absf(q.y) <= cyl.height * 0.5 + CLEARANCE:
					return cs.name
	return ""
