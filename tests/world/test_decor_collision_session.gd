# Rôle : collisions des décors en session (ARCHI §15.2) — sur le vrai monde, le joueur local qui marche vers un tronc
# de la dispersion est arrêté contre lui, il traverse un massif de fleurs ; le point d'apparition et les routes autour de
# Blémont sont libres de tout obstacle solide ; un monstre n'erre pas dans un tronc.
# Exécution : tests (session solo : pair hors-ligne id 1 = serveur SANS affichage et joueur local ; les chunks n'y
# portent que les collisions — c'est donc aussi la preuve que le serveur a les troncs).
extends "res://tests/e2e/e2e_base.gd"

const SEARCH_RADIUS_M := 70.0
const APPROACH_M := 4.0
const WALK_S := 2.0
const ROAD_PROBE_M := 1.0       # demi-largeur de chaussée sondée autour de l'axe des routes
const ROAD_STEP_M := 1.0
const SPAWN_PROBE_M := 0.6


## Formes solides (troncs : cylindres) des chunks chargés, triées par distance au joueur.
func _trunks_near(center: Vector3) -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	for chunk: Node in world.get_node("Chunks").get_children():
		for c: Node in chunk.get_children():
			var cs := c as CollisionShape3D
			if cs == null or not String(cs.name).begins_with(TerrainChunk.SOLID_PREFIX) or not (cs.shape is CylinderShape3D):
				continue
			if (cs.shape as CylinderShape3D).radius < 0.2:
				continue
			if Vector2(cs.global_position.x - center.x, cs.global_position.z - center.z).length() <= SEARCH_RADIUS_M:
				out.append(cs)
	out.sort_custom(func(a: CollisionShape3D, b: CollisionShape3D) -> bool:
		return a.global_position.distance_to(center) < b.global_position.distance_to(center))
	return out


## Point d'approche à APPROACH_M du tronc, d'où la marche vers lui est libre (aucun autre obstacle, pente douce).
func _approach_for(target: Vector3, clear_radius: float) -> Variant:
	for i in range(12):
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		var start := world.snap_to_ground(target + dir * APPROACH_M)
		if not world.is_loaded_at(start) or absf(start.y - world.height_at(target.x, target.z)) > 1.0:
			continue
		var ok := true
		for t: float in [0.0, 0.25, 0.5]:
			if world.solid_at(start.lerp(target, t), clear_radius):
				ok = false
				break
		if ok:
			return start
	return null


func _walk_toward(target: Vector3, seconds: float) -> void:
	var d := target - player.global_position
	player.camera_rig.yaw = atan2(-d.x, -d.z)
	Input.action_press(&"move_forward")
	await wait_seconds(seconds)
	Input.action_release(&"move_forward")
	await wait_physics_frames(2)


func _place(pos: Vector3) -> void:
	player.teleport(pos + Vector3.UP * 0.2)
	await wait_physics_frames(10)


## Blémont est en prairie dégagée : le joueur est emmené près de l'arbre semé (dispersion pure, comme sur tout pair) le
## plus proche du point d'apparition, puis on attend que le terrain y soit chargé. Vrai si c'est fait.
func _travel_to_trees() -> bool:
	var def := Db.world()
	var gen := WorldGen.new(def)
	var home := player.global_position
	var c := Vector2i(floori(home.x / def.chunk_size), floori(home.z / def.chunk_size))
	var best := Vector3.INF
	for dz in range(-4, 5):
		for dx in range(-4, 5):
			var k := c + Vector2i(dx, dz)
			for e: Dictionary in TerrainChunk._compute_scatter(gen, k.x, k.y, true):
				if not String(e["scene"]).ends_with("/tree.tscn"):
					continue
				var p: Vector3 = (e["pos"] as Vector3) + Vector3(k.x * def.chunk_size, 0.0, k.y * def.chunk_size)
				if p.distance_to(home) < best.distance_to(home):
					best = p
	if not best.is_finite():
		fail("aucun arbre semé à moins de 4 chunks du point d'apparition")
		return false
	await _place(world.snap_to_ground(best + Vector3(APPROACH_M + 2.0, 0.0, 0.0)))
	var frames := 0
	while not (world.is_loaded_at(player.global_position) and player.is_on_floor()) and frames < GROUND_TIMEOUT_FRAMES:
		await wait_physics_frames(1)
		frames += 1
	return world.is_loaded_at(player.global_position)


func test_joueur_arrete_par_un_tronc() -> void:
	if not await need("décors : tronc", []):
		return
	if not await _travel_to_trees():
		return
	var tested := false
	for cs: CollisionShape3D in _trunks_near(player.global_position):
		var axis := cs.global_position
		var start: Variant = _approach_for(axis, 0.45)
		if start == null:
			continue
		await _place(start as Vector3)
		var r := (cs.shape as CylinderShape3D).radius
		await _walk_toward(axis, WALK_S)
		var flat := Vector2(player.global_position.x - axis.x, player.global_position.z - axis.z).length()
		assert_true(flat >= r + Player.BODY_RADIUS_M - 0.05,
			"arrêté contre le tronc %s (axe à %.2f m, rayon %.2f)" % [cs.name, flat, r])
		var walked := Vector2(player.global_position.x - (start as Vector3).x, player.global_position.z - (start as Vector3).z).length()
		assert_true(walked > APPROACH_M - r - Player.BODY_RADIUS_M - 0.6, "il a bien marché jusqu'au tronc (%.2f m)" % walked)
		tested = true
		break
	assert_true(tested, "un tronc de la dispersion abordable")


func test_joueur_traverse_des_fleurs() -> void:
	if not await need("décors : fleurs", []):
		return
	var def := Db.world()
	var gen := WorldGen.new(def)
	var c := Vector2i(floori(player.global_position.x / def.chunk_size), floori(player.global_position.z / def.chunk_size))
	var crossed := false
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if crossed:
				break
			for e: Dictionary in TerrainChunk._compute_scatter(gen, c.x + dx, c.y + dz):
				if not String(e["scene"]).ends_with("flower_patch.tscn"):
					continue
				assert_false(e["solid"], "fleurs : règle traversable")
				var flower: Vector3 = (e["pos"] as Vector3) + Vector3((c.x + dx) * def.chunk_size, 0.0, (c.y + dz) * def.chunk_size)
				var start: Variant = _approach_for(flower, 0.45)
				if start == null:
					continue
				var beyond := flower + (flower - (start as Vector3)).normalized() * 1.5
				if world.solid_at(beyond, 0.45) or world.solid_at(flower.lerp(beyond, 0.5), 0.45):
					continue
				await _place(start as Vector3)
				await _walk_toward(beyond, (APPROACH_M + 1.5) / Player.WALK_SPEED + 0.4)
				var went := (player.global_position - (start as Vector3)) * Vector3(1, 0, 1)
				assert_true(went.length() > APPROACH_M + 0.5, "passé à travers les fleurs (%.2f m parcourus)" % went.length())
				crossed = true
				break
	assert_true(crossed, "un massif de fleurs abordable près du point d'apparition")


func test_apparition_et_routes_de_blemont_libres() -> void:
	if not await need("décors : apparition et routes", []):
		return
	var spawn_site := Db.world().spawn_site
	assert_false(world.solid_at(player.global_position, SPAWN_PROBE_M), "point d'apparition libre")
	for kind: StringName in [&"tavern", &"cemetery"]:
		var p := world.get_respawn_position(spawn_site, kind)
		if world.is_loaded_at(p):
			assert_false(world.solid_at(p, SPAWN_PROBE_M), "réapparition (%s) libre" % kind)
	var probed := 0
	for b: BiomeDef in Db.world().biomes:
		for road: RoadDef in b.roads:
			for i in range(road.points.size() - 1):
				var a := road.points[i]
				var z := road.points[i + 1]
				var steps := maxi(1, ceili(a.distance_to(z) / ROAD_STEP_M))
				for s in range(steps + 1):
					var q := a.lerp(z, float(s) / steps)
					var p := Vector3(q.x, 0.0, q.y)
					if not world.is_loaded_at(p) or Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() > 120.0:
						continue
					assert_false(world.solid_at(p, ROAD_PROBE_M), "route libre en %s" % q)
					probed += 1
	assert_true(probed > 20, "routes sondées autour de Blémont (%d points)" % probed)


func test_errance_evite_les_troncs() -> void:
	if not await need("décors : errance des monstres", [SYS_MONSTERS]):
		return
	if not await _travel_to_trees():
		return
	var trunks := _trunks_near(player.global_position)
	assert_false(trunks.is_empty(), "un tronc à portée")
	if trunks.is_empty():
		return
	var axis := trunks[0].global_position
	var start: Variant = _approach_for(axis, 0.6)
	assert_not_null(start, "un point d'où un loup voit le tronc")
	if start == null:
		return
	var wolf := await spawn_monster(&"loup", start as Vector3)
	var from := wolf.global_position
	var through := world.snap_to_ground(axis + (axis - from) * 0.5)
	assert_true(wolf._decor_on_path(world, from, through), "trajet d'errance à travers le tronc refusé")
	wolf._home = from
	if Vector2(through.x - from.x, through.z - from.z).length() <= wolf.def.wander_radius_m:
		assert_false(wolf.wander_goal_ok(through), "but d'errance derrière le tronc refusé")
	assert_true(world.solid_at(axis, 0.3), "le tronc est vu par la sonde d'obstacle")
	assert_false(world.solid_at(from, 0.3), "le point de départ, libre, ne l'est pas")
	Game.despawn_entity(wolf)