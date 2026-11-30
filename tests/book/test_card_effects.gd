# Rôle : tests des six effets de carte (§5.1) et des statistiques / sérialisation de l'équipement (§10).
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur) ; Game.spawn_entity et Game.get_world
# sont remplacés par des doublures (CardServices).
extends "res://tests/book/book_test_base.gd"

var spawns: Array[Dictionary] = []      # {"path", "xform", "params"}
var spawn_ok: bool = true


class FakeWorld extends World:
	var calls: Array = []

	func get_respawn_position(site_id: StringName, kind: StringName) -> Vector3:
		calls.append([site_id, kind])
		return Vector3(1, 2, 3)


func before_each() -> void:
	super.before_each()
	CardServices.spawn_override = func(path: String, xform: Transform3D, params: Dictionary) -> Node:
		spawns.append({"path": path, "xform": xform, "params": params})
		if not spawn_ok:
			return null
		var n := Node3D.new()
		add_child(n)
		return n


func _ctx(card: CardDef) -> EffectContext:
	var ctx := EffectContext.new()
	ctx.user = player
	ctx.card = card
	ctx.origin = Vector3(0, 1.6, 0)
	ctx.target_pos = Vector3(0, 1.6, -15)
	ctx.aim_dir = Vector3.FORWARD
	return ctx


func test_spawn_projectile_params() -> void:
	make_player()
	var c := instant(&"t_boule", 1, 10)
	c.tags = [&"fire"] as Array[StringName]
	c.range_m = 30.0
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/fireball.tscn"
	fx.speed = 20.0
	fx.damage = 18.0
	fx.gravity = 9.8
	fx.extra_tags = [&"hot"] as Array[StringName]
	fx.explosion_radius = 2.0
	fx.explosion_damage = 8.0
	assert_true(fx.apply(_ctx(c)))
	assert_eq(spawns.size(), 1)
	var s: Dictionary = spawns[0]
	var p: Dictionary = s["params"]
	assert_eq(s["path"], fx.scene_path)
	assert_true((s["xform"] as Transform3D).origin.is_equal_approx(Vector3(0, 1.6, 0)), "départ à l'œil")
	for k: String in ["velocity", "gravity", "damage", "tags", "peer", "card", "life_s", "target_net_id",
			"explosion_radius", "explosion_damage"]:
		assert_true(p.has(k), "paramètre %s (ARCHI §11)" % k)
	var v: Vector3 = p["velocity"]
	assert_eq(v.length(), 20.0, "vitesse = speed")
	assert_true(v.z < 0.0 and v.y > 0.0, "vers la cible, relevé pour compenser la gravité")
	var tags: Array = p["tags"]
	assert_true(tags.has(&"fire") and tags.has(&"hot") and tags.has(&"projectile"), "tags carte + extra + projectile")
	assert_eq(p["peer"], 1)
	assert_eq(p["card"], &"t_boule")
	assert_eq(p["damage"], 18.0)
	assert_eq(p["target_net_id"], 0)
	assert_eq(p["explosion_radius"], 2.0)
	assert_eq(p["explosion_damage"], 8.0)
	assert_eq(p["life_s"], 1.5)


func test_spawn_projectile_ballistic_hits_target() -> void:
	make_player()
	var c := instant(&"t_caillou", 1, 99)
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/pebble.tscn"
	fx.speed = 28.0
	fx.gravity = 9.8
	var ctx := _ctx(c)
	ctx.target_pos = Vector3(4, 0.5, -20)
	assert_true(fx.apply(ctx))
	var v: Vector3 = spawns[0]["params"]["velocity"]
	# Position au temps où la distance horizontale est parcourue.
	var flat := Vector2(ctx.target_pos.x - ctx.origin.x, ctx.target_pos.z - ctx.origin.z)
	var t := flat.length() / Vector2(v.x, v.z).length()
	var y := ctx.origin.y + v.y * t - 0.5 * fx.gravity * t * t
	assert_true(absf(y - ctx.target_pos.y) < 0.01, "la trajectoire passe par la cible (y=%s)" % y)


func test_spawn_projectile_locked_passes_target() -> void:
	make_player()
	var c := instant(&"t_caillou", 1, 99)
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/pebble.tscn"
	var t := fake_target(42)
	var ctx := _ctx(c)
	ctx.target = t
	ctx.locked = true
	assert_true(fx.apply(ctx))
	assert_eq(spawns[0]["params"]["target_net_id"], 42)


func test_spawn_projectile_refuses_non_finite_velocity() -> void:
	make_player()
	var c := instant(&"t_caillou", 1, 99)
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/pebble.tscn"
	for bad: Vector3 in [Vector3(NAN, 0, -1), Vector3(INF, 0, 0)]:
		var ctx := _ctx(c)
		ctx.aim_dir = bad
		ctx.target_pos = bad
		begin_expect_errors()
		var ok := fx.apply(ctx)
		end_expect_errors(1)
		assert_false(ok, "visée %s refusée" % [bad])
	assert_eq(spawns.size(), 0, "aucun projectile à vitesse non finie")


func test_spawn_projectile_locked_without_net_id_fails() -> void:
	make_player()
	var c := instant(&"t_caillou", 1, 99)
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/pebble.tscn"
	var t := FakeTarget.new()                  # pas créé par Game.spawn_entity : aucun identifiant réseau
	add_child(t)
	var ctx := _ctx(c)
	ctx.target = t
	ctx.locked = true
	begin_expect_errors()
	var ok := fx.apply(ctx)
	end_expect_errors(1)
	assert_false(ok, "pas de tir libre déguisé en tir verrouillé")
	assert_eq(spawns.size(), 0)


func test_spawn_failure_fails_effect() -> void:
	make_player()
	spawn_ok = false
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/pebble.tscn"
	begin_expect_errors()
	var ok := fx.apply(_ctx(instant(&"t_caillou", 1, 99)))
	end_expect_errors(1)
	assert_false(ok)


func test_spawn_at_target() -> void:
	make_player()
	var c := instant(&"t_rocher", 1, 10)
	c.tags = [&"heavy"] as Array[StringName]
	var fx := SpawnAtTargetEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/boulder.tscn"
	fx.offset = Vector3(0, 6, 0)
	fx.params = {"delay_s": 0.5, "damage": 40.0, "gravity": 25.0, "impact_radius": 1.5, "linger_s": 3.0}
	assert_true(fx.apply(_ctx(c)))
	var s: Dictionary = spawns[0]
	assert_true((s["xform"] as Transform3D).origin.is_equal_approx(Vector3(0, 7.6, -15)), "point visé + offset")
	var p: Dictionary = s["params"]
	assert_eq(p["delay_s"], 0.5)
	assert_eq(p["damage"], 40.0)
	assert_eq(p["peer"], 1)
	assert_eq(p["card"], &"t_rocher")
	assert_true((p["tags"] as Array).has(&"heavy") and (p["tags"] as Array).has(&"projectile"))
	assert_false(fx.params.has("peer"), "la donnée n'est pas modifiée")


func test_spawn_effect_through_use_consumes_on_success_only() -> void:
	make_player()
	var fx := SpawnProjectileEffect.new()
	fx.scene_path = "res://systems/combat/projectiles/pebble.tscn"
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 2)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"")
	assert_eq(book.count_of(&"t_caillou"), 1)
	spawn_ok = false
	begin_expect_errors()
	var reason := use(book.uid_for_card(&"t_caillou"))
	end_expect_errors(1)
	assert_eq(reason, &"effect_failed")
	assert_eq(book.count_of(&"t_caillou"), 1, "un effet qui échoue ne consomme pas de charge")


func test_heal_effect() -> void:
	make_player()
	var fx := HealEffect.new()
	fx.amount = 25.0
	assert_true(fx.apply(_ctx(instant(&"t_pain", 1, 20))))


func test_buff_effect_and_stat() -> void:
	make_player()
	var fx := BuffEffect.new()
	fx.stat = &"melee_damage"
	fx.amount = 10.0
	fx.duration_s = 180.0
	assert_true(fx.apply(_ctx(instant(&"t_philtre", 1, 10))))
	var eq := player.equipment
	assert_eq(eq.get_stat(&"melee_damage", 5.0), 15.0)
	assert_eq(eq.get_stat(&"armor", 0.0), 0.0)
	var d := eq.to_dict()
	assert_eq((d["buffs"] as Array).size(), 1, "bonus temporaire sérialisé")
	eq._buffs[0]["expires_at"] = Game.server_time() - 1.0
	assert_eq(eq.get_stat(&"melee_damage", 5.0), 5.0, "bonus expiré ignoré")
	eq._prune_buffs()
	assert_eq(eq._buffs.size(), 0)


func test_give_card_effect() -> void:
	make_player()
	material(&"t_ble", 99)
	material(&"t_pierre", 1)
	var fx := GiveCardEffect.new()
	fx.card_id = &"t_ble"
	fx.count = 3
	assert_true(fx.apply(_ctx(instant(&"t_sac", 1, 1))))
	assert_eq(book.count_of(&"t_ble"), 3)
	var got := events_of(&"card_obtained")
	assert_eq(got[-1]["source"], GiveCardEffect.SOURCE)
	# Livre plein : échec, rien donné.
	book.add_card(&"t_pierre", Book.FREE_CAPACITY)
	fx.card_id = &"t_pierre"
	fx.count = 1
	assert_false(fx.apply(_ctx(instant(&"t_sac", 1, 1))))
	assert_eq(book.count_of(&"t_pierre"), Book.FREE_CAPACITY - 1)


func test_return_effect() -> void:
	make_player()
	var fx := ReturnEffect.new()
	var c := instant(&"t_retour", 1, 5)
	player.rest_site = &""
	assert_false(fx.apply(_ctx(c)), "échoue sans rest_site")
	var world := FakeWorld.new()
	CardServices.world_override = func() -> World: return world
	player.rest_site = &"t_ville"
	assert_true(fx.apply(_ctx(c)))
	assert_eq(world.calls, [[&"t_ville", &"tavern"]])
	world.free()


func test_return_effect_through_use_not_consumed_when_failing() -> void:
	make_player()
	instant(&"t_retour", 1, 5, fx_list(ReturnEffect.new()))
	book.add_card(&"t_retour", 1)
	book.set_open(true)
	player.rest_site = &""
	assert_eq(use(book.uid_for_card(&"t_retour")), &"effect_failed")
	assert_eq(book.count_of(&"t_retour"), 1)


func test_equipment_stats_tags_weapon_and_round_trip() -> void:
	make_player()
	var sword := equip_card(&"t_epee", CardDef.Slot.WEAPON)
	sword.tags = [&"weapon", &"sword"] as Array[StringName]
	sword.weapon = WeaponDef.new()
	var gloves := equip_card(&"t_gants", CardDef.Slot.GLOVES, {&"melee_damage": 5.0})
	gloves.tags = [&"leather"] as Array[StringName]
	book.add_card(&"t_epee")
	book.add_card(&"t_gants")
	book.set_open(true)
	var eq := player.equipment
	var changes: Array[int] = []
	eq.changed.connect(func() -> void: changes.append(1))
	assert_eq(use(book.uid_for_card(&"t_epee")), &"")
	assert_eq(use(book.uid_for_card(&"t_gants")), &"")
	assert_eq(eq.weapon_card_id, &"t_epee")
	assert_eq(eq.get_weapon(), sword)
	var tags := eq.get_tags()
	assert_true(tags.has(&"weapon") and tags.has(&"sword") and tags.has(&"leather"), "union des tags")
	assert_eq(eq.get_stat(&"melee_damage", 10.0), 15.0)
	assert_true(changes.size() >= 2, "changed émis")
	var before := eq.to_dict()
	var d := JSON.parse_string(JSON.stringify(before, "", true, true)) as Dictionary
	eq.from_dict({})
	assert_eq(eq.get_uid(CardDef.Slot.WEAPON), -1, "from_dict vide : rien d'équipé")
	assert_eq(eq.weapon_card_id, &"")
	eq.from_dict(d)
	assert_eq(eq.to_dict(), before, "aller-retour to_dict / from_dict identique (via JSON)")
	assert_eq(eq.weapon_card_id, &"t_epee")
	# La carte quitte le livre : déséquipée.
	book.remove_card(&"t_epee", 1)
	assert_eq(eq.get_uid(CardDef.Slot.WEAPON), -1)
	assert_eq(eq.weapon_card_id, &"")


func test_toggle_rejects_non_equip_card() -> void:
	make_player()
	material(&"t_ble", 99)
	book.add_card(&"t_ble", 1)
	assert_false(player.equipment.toggle(book.uid_for_card(&"t_ble")))
	assert_false(player.equipment.toggle(12345))
