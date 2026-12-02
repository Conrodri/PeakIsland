# Rôle : règles de touche partagées par toutes les attaques (projectile, explosion, rocher, mêlée) — ARCHI §11, §11.1, §21.
# Exécution : SERVEUR (appelé pendant la résolution des coups).
class_name CombatRules
extends RefCounted


## Le coup décrit par info peut-il toucher cette Hurtbox ? Jeu coopératif PvE (§21) : un coup venu d'un joueur
## (source_peer ≠ 0) ne touche jamais un joueur, lanceur compris ; un coup de monstre ou de l'environnement
## (source_peer 0) touche tout le monde. Point unique à changer pour le PvP.
static func can_hit(info: DamageInfo, hurtbox: Hurtbox) -> bool:
	if info == null or hurtbox == null:
		push_error("CombatRules.can_hit : info ou hurtbox null (info %s, hurtbox %s)" % [info, hurtbox])
		return false
	if info.source_peer == 0:
		return true
	return not (hurtbox.get_entity() is Player)


## Résolveur UNIQUE d'une cible verrouillée (sélection Tab, §11.1), partagé par la mêlée, le projectile et le livre.
## Renvoie l'entité si elle existe, est un Node3D dans l'arbre, vit et expose get_aim_point() ; sinon null.
## Duck typing (aucune dépendance à Monster) : « vit » = pas de propriété health de type Health morte.
## La portée et la ligne de vue restent à l'appelant (elles dépendent de l'arme ou de la carte).
## resolver : func(net_id: int) -> Node, doublure de test ; vide = Game.get_entity. net_id ≤ 0 = aucune cible.
static func resolve_locked(net_id: int, resolver: Callable = Callable()) -> Node3D:
	if net_id <= 0:
		return null
	var found: Variant = resolver.call(net_id) if resolver.is_valid() else Game.get_entity(net_id)
	if not is_instance_valid(found):
		return null
	var ent := found as Node3D
	if ent == null or not ent.is_inside_tree() or ent.is_queued_for_deletion():
		return null
	var health: Variant = ent.get(&"health")
	if health is Health and (health as Health).is_dead():
		return null
	if not ent.has_method(&"get_aim_point"):
		push_warning("CombatRules.resolve_locked : l'entité %d (%s) n'a pas de get_aim_point" % [net_id, ent.name])
		return null
	return ent


## Zones de touche (couche HURTBOX, aires seulement) dans la sphère center/radius : résultats bruts d'intersect_shape
## (au plus max_hits), à filtrer par l'appelant (body_hurtboxes, can_hit, cône de la mêlée…).
static func hurtboxes_in_sphere(world: World3D, center: Vector3, radius: float, max_hits: int) -> Array[Dictionary]:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = Layers.HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return world.direct_space_state.intersect_shape(q, max_hits)


## Point des formes d'une Hurtbox le plus proche de `from` (surface, ou `from` lui-même s'il est dedans), en coordonnées
## monde. Exact pour sphère, boîte, capsule et cylindre ; centre de la forme pour toute autre forme. Une Hurtbox sans
## forme active renvoie sa propre position. C'est la mesure de portée et de visée des coups au contact (mêlée) : la
## position du nœud Area3D d'un monstre est à ses PIEDS, au ras du sol (un rayon de ligne de vue vers elle touche le
## terrain) et loin du corps d'un grand monstre ; seule la forme dit où est le corps.
static func closest_point_on_hurtbox(hurtbox: Hurtbox, from: Vector3) -> Vector3:
	var best := hurtbox.global_position
	var best_d := INF
	for c: Node in hurtbox.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null:
			continue
		var xf := cs.global_transform
		var p := xf * _closest_local(cs.shape, xf.affine_inverse() * from)
		var d := p.distance_squared_to(from)
		if d < best_d:
			best_d = d
			best = p
	return best


## Point d'une forme (repère local de la forme) le plus proche de l (repère local) ; l s'il est à l'intérieur.
static func _closest_local(shape: Shape3D, l: Vector3) -> Vector3:
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return l if l.length() <= r else l.normalized() * r
	if shape is BoxShape3D:
		var h := (shape as BoxShape3D).size * 0.5
		return Vector3(clampf(l.x, -h.x, h.x), clampf(l.y, -h.y, h.y), clampf(l.z, -h.z, h.z))
	if shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		var flat := Vector2(l.x, l.z).limit_length(cyl.radius)
		return Vector3(flat.x, clampf(l.y, -cyl.height * 0.5, cyl.height * 0.5), flat.y)
	if shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		var half := maxf(cap.height * 0.5 - cap.radius, 0.0)
		var axis := Vector3(0.0, clampf(l.y, -half, half), 0.0)
		var off := l - axis
		return l if off.length() <= cap.radius else axis + off.normalized() * cap.radius
	return Vector3.ZERO


## Une Hurtbox de zone &"body" par entité, parmi les résultats d'un intersect_shape (couche HURTBOX).
## Une attaque de zone ne touche jamais une zone spéciale (œil…) : une entité dont seule une zone spéciale
## est dans la forme n'est pas touchée. Ne dépend pas de Monster.get_body_hurtbox().
static func body_hurtboxes(hits: Array[Dictionary]) -> Array[Hurtbox]:
	var out: Array[Hurtbox] = []
	var seen: Array[Node] = []
	for r: Dictionary in hits:
		var hb := r.get("collider") as Hurtbox
		if hb == null or hb.zone != &"body":
			continue
		var entity := hb.get_entity()
		if entity == null or seen.has(entity):
			continue
		seen.append(entity)
		out.append(hb)
	return out
