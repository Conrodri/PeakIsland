# Rôle : tests de la caméra par-dessus l'épaule (G2-UX) — le réticule (centre de l'écran) est le rayon de Player.get_aim,
# le joueur est à gauche du réticule et hors du rayon, la caméra ne traverse pas un mur (derrière ou sur le côté),
# et un usage de carte visé sur un mur part de l'œil vers le point du mur que montre le réticule.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur ET propriétaire du joueur "1").
extends "res://tests/book/book_test_base.gd"

var _floor: StaticBody3D


func before_each() -> void:
	super.before_each()
	_floor = _box(Vector3(0, -1, 0), Vector3(200, 2, 200))
	make_player()
	await wait_physics_frames(3)


func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	add_child(body)
	body.global_position = pos
	return body


func _centre() -> Vector2:
	return player.get_viewport().get_visible_rect().size * 0.5


## Angles (degrés) du point p vus de la caméra : x > 0 à droite du réticule, y > 0 au-dessus. Indépendant de la taille
## de la fenêtre (64 × 64 en headless).
func _view_angles(cam: Camera3D, p: Vector3) -> Vector2:
	var l := cam.global_transform.affine_inverse() * p
	return Vector2(rad_to_deg(atan2(l.x, -l.z)), rad_to_deg(atan2(l.y, -l.z)))


func _aim(yaw: float, pitch: float) -> Dictionary:
	player.camera_rig.yaw = yaw
	player.camera_rig.pitch = pitch
	await wait_physics_frames(3)
	return player.get_aim()


func test_reticle_ray_is_aim_ray() -> void:
	for pose: Vector2 in [Vector2(0, 0), Vector2(0.7, -0.4), Vector2(-2.0, 0.5), Vector2(3.0, -1.1)]:
		var aim := await _aim(pose.x, pose.y)
		var cam := player.camera_rig.get_camera()
		var c := _centre()
		var dir: Vector3 = aim["dir"]
		var origin: Vector3 = aim["origin"]
		assert_true(cam.project_ray_normal(c).dot(dir) > 0.9999, "direction = rayon du réticule %s (%s / %s)" % [pose, cam.project_ray_normal(c), dir])
		assert_true(cam.project_ray_origin(c).distance_to(origin) < 0.01, "origine = caméra %s" % pose)


func test_player_left_of_reticle_and_off_the_ray() -> void:
	var aim := await _aim(0.4, -0.15)
	var cam := player.camera_rig.get_camera()
	var head := player.get_eye_position()
	var ang := _view_angles(cam, head)
	assert_true(ang.x < -8.0, "tête à gauche du réticule (%.1f°)" % ang.x)
	var o: Vector3 = aim["origin"]
	var d: Vector3 = aim["dir"]
	var closest := o + d * maxf((head - o).dot(d), 0.0)
	assert_true(closest.distance_to(head) > 0.5, "le rayon de visée passe à côté de la tête (%.2f m)" % closest.distance_to(head))


func test_camera_stops_before_wall_behind() -> void:
	# yaw 0 : on regarde vers -Z, la caméra recule vers +Z. Mur à 1,5 m derrière le joueur.
	_box(Vector3(0, 1.5, 1.5 + 0.5), Vector3(10, 4, 1))
	var aim := await _aim(0.0, 0.0)
	var cam_pos: Vector3 = aim["origin"]
	assert_true(cam_pos.z < 1.5, "caméra devant le mur (z = %.2f)" % cam_pos.z)
	var free := await _aim(PI, 0.0)   # on se retourne : plus rien derrière
	assert_true((free["origin"] as Vector3).z < -2.0, "sans mur, la caméra recule librement (z = %.2f)" % (free["origin"] as Vector3).z)


func test_shoulder_shortened_by_side_wall() -> void:
	# yaw 0 : la droite est +X. Mur collé à 0,5 m à droite du joueur.
	_box(Vector3(0.5 + 0.5, 1.5, 0), Vector3(1, 4, 10))
	var aim := await _aim(0.0, 0.0)
	assert_true((aim["origin"] as Vector3).x < 0.5, "caméra du bon côté du mur (x = %.2f)" % (aim["origin"] as Vector3).x)


func test_card_aimed_at_wall_hits_reticle_point_from_eye() -> void:
	var fx := RecordEffect.new()
	var card := instant(&"t_caillou", 1, 99, fx_list(fx))
	card.range_m = 40.0
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	_box(Vector3(0, 2, -8.5), Vector3(20, 8, 1))   # face côté joueur en z = -8
	var aim := await _aim(0.25, 0.05)
	var o: Vector3 = aim["origin"]
	var d: Vector3 = aim["dir"]
	var q := PhysicsRayQueryParameters3D.create(o, o + d * 50.0, Layers.WORLD, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	assert_false(hit.is_empty(), "le réticule montre le mur")
	if hit.is_empty():
		return
	var p: Vector3 = hit["position"]
	assert_true(absf(p.z + 8.0) < 0.01, "point du mur côté joueur (%s)" % p)
	var cam := player.camera_rig.get_camera()
	assert_true(cam.unproject_position(p).distance_to(_centre()) < 1.0, "le point touché est sous le réticule")
	results.clear()
	book.request_use(book.uid_for_card(&"t_caillou"), o, d, 0)
	assert_eq(results.size(), 1)
	assert_eq(fx.calls.size(), 1, "carte lancée")
	if fx.calls.size() != 1:
		return
	var ctx := fx.calls[0]
	assert_true(ctx.target_pos.distance_to(p) < 0.05, "point visé serveur = point du réticule (%s / %s)" % [ctx.target_pos, p])
	assert_true(ctx.origin.is_equal_approx(player.get_eye_position()), "départ à l'œil")
	assert_true(ctx.aim_dir.is_equal_approx((p - ctx.origin).normalized()), "direction œil → point du réticule")


func test_open_book_is_visible_beside_reticle_at_any_pitch() -> void:
	book.set_open(true)
	var visual := player.get_node("BookAnchor/BookVisual") as BookVisual
	await wait_seconds(visual.appear_s + 0.1)
	for pitch: float in [0.0, 0.6, -0.6, -1.1]:
		var aim := await _aim(0.9, pitch)
		var cam := player.camera_rig.get_camera()
		var p := visual.global_position
		assert_true(visual.visible, "livre visible")
		assert_false(cam.is_position_behind(p), "livre devant la caméra (pitch %.1f)" % pitch)
		var ang := _view_angles(cam, p)
		assert_true(ang.y < -5.0, "livre sous le réticule (pitch %.1f : %.1f°)" % [pitch, ang.y])
		assert_true(absf(ang.x) < 15.0, "livre près du centre, côté épaule (pitch %.1f : %.1f°)" % [pitch, ang.x])
		# Le rayon du réticule passe loin du livre (taille du modèle ~0,3 m × display_scale).
		var o: Vector3 = aim["origin"]
		var d: Vector3 = aim["dir"]
		var closest := o + d * maxf((p - o).dot(d), 0.0)
		assert_true(closest.distance_to(p) > 0.3 * visual.display_scale, "le livre ne masque pas le réticule (%.2f m)" % closest.distance_to(p))
		# Devant le torse tant qu'on ne vise pas franchement le sol (au-delà, le livre suit le regard vers le bas).
		if pitch >= 0.0:
			var fwd := Basis.from_euler(Vector3(0.0, 0.9, 0.0)) * Vector3.FORWARD
			assert_true((p - player.get_eye_position()).dot(fwd) > 0.2, "livre devant le joueur (pitch %.1f)" % pitch)
