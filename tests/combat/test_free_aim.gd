# Rôle : tests de la VISÉE LIBRE des cartes AIM (§11.1) avec la vraie caméra à l'épaule et de vrais projectiles :
# le caillou atteint le point sous le réticule à 5 m et à 30 m (pas de parallaxe caméra / œil, pesanteur compensée),
# une cible jointe ne détourne pas un tir libre (l'œil visé est touché, le corps visé fait 0), une carte AUTOGUIDÉE
# (CardDef.homing, définition de test) suit la cible au corps seulement, et le serveur refuse une direction aberrante.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur ET propriétaire du joueur "1") ; les projectiles
# sont de vraies scènes (pebble.tscn) posées par la doublure CardServices.spawn_override.
extends "res://tests/book/book_test_base.gd"

const PEBBLE := "res://systems/combat/projectiles/pebble.tscn"
const TARGET_RADIUS := 0.2           # petite cible : 20 cm de rayon, la parallaxe de l'épaule (~0,85 m) la manquerait
const AIM_PASSES := 6

var _projectiles: Array[Projectile] = []


## Entité d'essai : Health, corps (sphère) et, si demandé, œil (sphère r 0,25) devant le corps, côté joueur (+Z),
## comme le cyclope. get_aim_point = centre du corps (cible verrouillable par CombatRules.resolve_locked).
class _Target:
	extends Node3D
	var health: Health
	var body_center: Vector3 = Vector3.ZERO
	func get_aim_point() -> Vector3:
		return to_global(body_center)
	func get_body_hurtbox() -> Hurtbox:
		return get_node("Body") as Hurtbox


func before_each() -> void:
	super.before_each()
	_projectiles.clear()
	CardServices.spawn_override = func(path: String, xform: Transform3D, params: Dictionary) -> Node:
		var p := (load(path) as PackedScene).instantiate() as Projectile
		p.net_setup(params)
		p.entity_resolver = func(id: int) -> Node: return entities.get(id) as Node
		add_child(p)
		p.global_transform = xform
		_projectiles.append(p)
		return p
	add_box(Vector3(0, -1, 0), Vector3(200, 2, 200))
	make_player()
	await wait_physics_frames(3)


# --- Aides ---------------------------------------------------------------------------------------

func _hurtbox(parent: Node3D, node_name: String, zone: StringName, pos: Vector3, radius: float) -> Hurtbox:
	var hb := Hurtbox.new()
	hb.name = node_name
	hb.zone = zone
	hb.health_path = NodePath("../Health")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	hb.add_child(cs)
	hb.position = pos
	parent.add_child(hb)
	return hb


## Cible posée en pos (centre du corps) ; rules = règles de dégâts (vide : 1 × dégâts) ; with_eye : œil à
## (0, +0,4, +body_r + 0,1) du centre, du côté +Z (vers le joueur, qui regarde vers -Z).
func _target(pos: Vector3, body_r: float, rules: Array[DamageRule] = [], with_eye: bool = false, net_id: int = 0) -> _Target:
	var t := _Target.new()
	var h := Health.new()
	h.name = "Health"
	h.max_hp = 100.0
	h.rules = rules
	t.health = h
	t.add_child(h)
	add_child(t)
	t.global_position = pos
	_hurtbox(t, "Body", &"body", Vector3.ZERO, body_r)
	if with_eye:
		_hurtbox(t, "Eye", &"eye", Vector3(0.0, 0.4, body_r + 0.1), 0.25)
	if net_id != 0:
		t.set_meta(Game.NET_ID_META, net_id)
		entities[net_id] = t
	return t


func _rule(zone: StringName, tags: Array[StringName], mult: float, instakill: bool) -> DamageRule:
	var r := DamageRule.new()
	r.zone = zone
	r.required_tags = tags
	r.multiplier = mult
	r.instakill = instakill
	return r


## Règles du cyclope (data/monsters/cyclope.tres) : projectile dans l'œil = mort, tout le reste 0.
func _cyclops_rules() -> Array[DamageRule]:
	var out: Array[DamageRule] = []
	out.append(_rule(&"eye", [&"projectile"], 1.0, true))
	out.append(_rule(&"", [], 0.0, false))
	return out


## Carte de jet réelle (comme le Caillou) : SpawnProjectileEffect pebble.tscn, 28 m/s, 9,8 m/s², 6 dégâts.
func _pebble_card(id: StringName, homing: bool = false) -> CardDef:
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = PEBBLE
	fx.speed = 28.0
	fx.gravity = 9.8
	fx.damage = 6.0
	var c := instant(id, 1, 99, fx_list(fx))
	c.tags = [&"projectile"] as Array[StringName]
	c.homing = homing
	book.add_card(id, 20)
	book.set_open(true)
	return c


## Pose le réticule (centre de l'écran) sur p : lacet / tangage de la vraie caméra, recalculés depuis la position de
## la caméra (elle bouge avec l'angle : épaule + bras). Renvoie Player.get_aim() final.
func _aim_at(p: Vector3) -> Dictionary:
	var rig := player.camera_rig
	for i in AIM_PASSES:
		var o: Vector3 = player.get_aim()["origin"]
		var d := (p - o).normalized()
		rig.yaw = atan2(-d.x, -d.z)
		rig.pitch = asin(clampf(d.y, -1.0, 1.0))
		await wait_physics_frames(1)
	return player.get_aim()


## Distance de p à la demi-droite o + t·d (t ≥ 0).
func _ray_miss(o: Vector3, d: Vector3, p: Vector3) -> float:
	return p.distance_to(o + d * maxf((p - o).dot(d), 0.0))


## Lance la pile uid avec la visée donnée (et une cible jointe), attend la fin du projectile ; renvoie la raison.
func _throw(uid: int, aim: Dictionary, target_net_id: int = 0) -> StringName:
	results.clear()
	_projectiles.clear()
	book.request_use(uid, aim["origin"], aim["dir"], target_net_id)
	if results.is_empty():
		fail("use_result non émis")
		return &"<aucun>"
	for p: Projectile in _projectiles.duplicate():
		await _wait_gone(p)
	return results[-1]["reason"]


func _wait_gone(n: Object, timeout_s: float = 4.0) -> bool:
	var ref: WeakRef = weakref(n)
	n = null
	return await wait_until(func() -> bool:
		var o: Object = ref.get_ref()
		return o == null or (o as Node).is_queued_for_deletion(), timeout_s)


func _watch(t: _Target) -> Array[Dictionary]:
	var log_: Array[Dictionary] = []
	t.health.damaged.connect(func(info: DamageInfo, applied: float) -> void:
		log_.append({"zone": info.zone, "applied": applied}))
	return log_


# --- Parallaxe : le projectile atteint ce qui est sous le réticule --------------------------------

func _check_reaches(pos: Vector3, label: String) -> void:
	var c := _pebble_card(&"t_caillou")
	var t := _target(pos, TARGET_RADIUS)
	var seen := _watch(t)
	await wait_physics_frames(2)
	var aim := await _aim_at(pos)
	var o: Vector3 = aim["origin"]
	var d: Vector3 = aim["dir"]
	assert_true(_ray_miss(o, d, pos) < 0.02, "%s : le réticule est sur la cible (%.3f m)" % [label, _ray_miss(o, d, pos)])
	var eye := player.get_eye_position()
	var naive := _ray_miss(eye, d, pos)
	assert_true(naive > TARGET_RADIUS + 0.2,
		"%s : un tir parallèle au rayon caméra depuis l'œil la manquerait (%.2f m) : le test mesure bien la parallaxe" % [label, naive])
	assert_eq(await _throw(book.uid_for_card(c.id), aim), &"", "%s : lancé" % label)
	assert_eq(seen.size(), 1, "%s : la cible sous le réticule est touchée" % label)
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body")
		assert_eq(seen[0]["applied"], 6.0)


func test_reaches_aimed_point_at_5_m() -> void:
	await _check_reaches(Vector3(-1.2, 1.0, -5.0), "5 m")


func test_reaches_aimed_point_at_30_m() -> void:
	# ~29 m de l'œil (portée 30 m) : tir en cloche de plus de range_m / speed, sans mourir en route.
	await _check_reaches(Vector3(3.0, 2.2, -28.8), "30 m")


func test_ally_under_reticle_does_not_shorten_aim() -> void:
	var c := _pebble_card(&"t_caillou")
	var t := _target(Vector3(0.0, 1.2, -14.0), 0.3)
	var seen := _watch(t)
	var ally := PLAYER_SCENE.instantiate() as Player
	ally.name = "2"
	ally.peer_id = 2
	add_child(ally)
	ally.set_physics_process(false)   # joueur distant figé : ni pesanteur ni lissage vers sa position répliquée
	ally.set_process(false)
	await wait_physics_frames(3)
	var aim := await _aim_at(t.global_position)
	# Allié posé sur le rayon du réticule, à mi-chemin : un tir de joueur le traverse, la visée aussi.
	var o: Vector3 = aim["origin"]
	var d: Vector3 = aim["dir"]
	var mid := o + d * ((t.global_position - o).dot(d) * 0.5)
	ally.global_position = mid - Vector3(0.0, 1.0, 0.0)
	await wait_physics_frames(3)
	var q := PhysicsRayQueryParameters3D.create(o, t.global_position, Layers.HURTBOX, [player.get_rid()])
	q.collide_with_areas = true
	var first := player.get_world_3d().direct_space_state.intersect_ray(q)
	assert_true(not first.is_empty() and (first["collider"] as Hurtbox).get_entity() == ally, "l'allié est bien sous le réticule")
	assert_eq(await _throw(book.uid_for_card(c.id), aim), &"", "lancé")
	assert_eq(seen.size(), 1, "la cible derrière l'allié est touchée")


# --- La sélection ne détourne pas un tir libre ----------------------------------------------------

func test_free_shot_hits_eye_although_target_selected() -> void:
	var c := _pebble_card(&"t_caillou")
	var cy := _target(Vector3(0.0, 2.0, -10.0), 0.8, _cyclops_rules(), true, 31)
	var seen := _watch(cy)
	await wait_physics_frames(2)
	var eye := (cy.get_node("Eye") as Node3D).global_position
	var aim := await _aim_at(eye)
	# Cible jointe (comme une sélection Tab envoyée par un vieux client) : ignorée par une carte en visée libre.
	assert_eq(await _throw(book.uid_for_card(c.id), aim, 31), &"", "lancé")
	assert_eq(seen.size(), 1, "touché une fois")
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"eye", "l'œil visé au réticule est touché malgré la cible jointe")
	assert_true(cy.health.is_dead(), "projectile dans l'œil = mort")


func test_free_shot_on_cyclops_body_does_nothing() -> void:
	var c := _pebble_card(&"t_caillou")
	var cy := _target(Vector3(0.0, 2.0, -10.0), 0.8, _cyclops_rules(), true, 32)
	var seen := _watch(cy)
	await wait_physics_frames(2)
	var aim := await _aim_at(cy.global_position + Vector3(0.0, -0.4, 0.0))   # bas du corps, loin de l'œil
	assert_eq(await _throw(book.uid_for_card(c.id), aim, 32), &"", "lancé")
	assert_eq(seen.size(), 1)
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body")
		assert_eq(seen[0]["applied"], 0.0, "corps du cyclope : 0")
	assert_false(cy.health.is_dead())


# --- Carte autoguidée (définition de test) : guidage au corps seulement ---------------------------

func test_homing_card_follows_selected_target_body_only() -> void:
	var c := _pebble_card(&"t_autoguide", true)
	var cy := _target(Vector3(2.0, 2.0, -10.0), 0.8, _cyclops_rules(), true, 33)
	var seen := _watch(cy)
	await wait_physics_frames(2)
	# Réticule sur l'œil : l'autoguidé l'ignore et vise le centre du corps.
	var eye := (cy.get_node("Eye") as Node3D).global_position
	assert_eq(await _throw(book.uid_for_card(c.id), await _aim_at(eye), 33), &"", "lancé sur la cible")
	assert_eq(seen.size(), 1)
	if seen.size() == 1:
		assert_eq(seen[0]["zone"], &"body", "autoguidé : corps seulement, même réticule sur l'œil")
		assert_eq(seen[0]["applied"], 0.0)
	# Réticule loin à gauche, vers le haut : le guidage le ramène quand même sur le corps.
	await wait_seconds(0.05)
	assert_eq(await _throw(book.uid_for_card(c.id), await _aim_at(Vector3(-12.0, 6.0, -10.0)), 33), &"", "relancé")
	assert_eq(seen.size(), 2, "guidé jusqu'à la cible")
	if seen.size() == 2:
		assert_eq(seen[1]["zone"], &"body")
	assert_false(cy.health.is_dead(), "un tir autoguidé ne tue jamais le cyclope")
	# Sans cible jointe : il part vers le réticule (visée libre).
	var other := _target(Vector3(-3.0, 1.5, -8.0), 0.5)
	var seen_other := _watch(other)
	await wait_physics_frames(2)
	assert_eq(await _throw(book.uid_for_card(c.id), await _aim_at(other.global_position), 0), &"")
	assert_eq(seen_other.size(), 1, "sans cible : réticule")


# --- Refus serveur --------------------------------------------------------------------------------

func test_server_refuses_aberrant_direction() -> void:
	var free := _pebble_card(&"t_caillou")
	var homing := _pebble_card(&"t_autoguide", true)
	var cy := _target(Vector3(0.0, 2.0, -10.0), 0.8, [], false, 34)
	await wait_physics_frames(2)
	var o := player.get_eye_position()
	for card: CardDef in [free, homing]:
		var uid := book.uid_for_card(card.id)
		var before := book.count_of(card.id)
		for bad: Vector3 in [Vector3(NAN, 0, -1), Vector3(INF, 0, 0), Vector3.ZERO, Vector3(0, 0, 1e-5)]:
			results.clear()
			book.request_use(uid, o, bad, 34)
			assert_eq(results[-1]["reason"] if not results.is_empty() else &"<aucun>", &"bad_dir",
				"%s : direction %s refusée (cible jointe ou non)" % [card.id, bad])
		results.clear()
		book.request_use(uid, player.global_position + Vector3(0, 1.6, 40), Vector3.FORWARD, 34)
		assert_eq(results[-1]["reason"] if not results.is_empty() else &"<aucun>", &"range", "%s : origine lointaine" % card.id)
		assert_eq(book.count_of(card.id), before, "%s : rien consommé" % card.id)
	assert_eq(_projectiles.size(), 0, "aucun projectile")
	assert_eq(cy.health.hp, cy.health.max_hp)
