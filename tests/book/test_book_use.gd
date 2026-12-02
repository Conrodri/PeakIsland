# Rôle : tests de l'usage des cartes — validations (§7.4), modes (§5.1), recharge, conditions, ciblage (§11.1),
# événement card_used, expiration, équipement par usage.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur).
extends "res://tests/book/book_test_base.gd"


func test_refused_when_closed() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 3)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"closed")
	assert_eq(book.count_of(&"t_caillou"), 3)
	assert_eq(fx.calls.size(), 0)


func test_missing_and_not_usable() -> void:
	make_player()
	material(&"t_ble", 99)
	book.add_card(&"t_ble", 1)
	book.set_open(true)
	assert_eq(use(9999), &"missing")
	assert_eq(use(book.uid_for_card(&"t_ble")), &"not_usable")


func test_aim_origin_too_far() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	results.clear()
	book.request_use(book.uid_for_card(&"t_caillou"), Vector3(0, 0, 50), Vector3.FORWARD, 0)
	assert_eq(results[-1]["reason"], &"range")
	assert_eq(book.count_of(&"t_caillou"), 1)


func test_cooldown() -> void:
	make_player()
	var fx := RecordEffect.new()
	var c := instant(&"t_caillou", 1, 99, fx_list(fx))
	c.cooldown_s = 10.0
	book.add_card(&"t_caillou", 5)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_caillou")
	assert_eq(use(uid), &"")
	assert_true(book.cooldown_left(book.uid_for_card(&"t_caillou")) > 9.0)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"cooldown")
	assert_eq(book.count_of(&"t_caillou"), 4, "la recharge refusée ne consomme rien")


func test_consumable_stack_of_three() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 3)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_caillou")
	for i in range(3):
		assert_eq(use(uid), &"", "usage %d" % i)
	assert_eq(book.count_of(&"t_caillou"), 0)
	assert_null(book.get_stack(uid), "la pile a disparu")
	assert_eq(use(uid), &"missing")
	assert_eq(fx.calls.size(), 3)


func test_charges_per_copy() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_baguette", 3, 1, fx_list(fx))
	book.add_card(&"t_baguette", 1)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_baguette")
	assert_eq(book.get_stack(uid).charges_left, 3)
	assert_eq(use(uid), &"")
	assert_eq(book.get_stack(uid).charges_left, 2)
	assert_eq(use(uid), &"")
	assert_eq(use(uid), &"")
	assert_null(book.get_stack(uid), "charges épuisées : la carte disparaît")


func test_definitive_used_ten_times() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_fronde", 0, 1, fx_list(fx))
	book.add_card(&"t_fronde")
	book.set_open(true)
	var uid := book.uid_for_card(&"t_fronde")
	for i in range(10):
		assert_eq(use(uid), &"")
	assert_eq(book.count_of(&"t_fronde"), 1, "toujours là")
	assert_eq(fx.calls.size(), 10)


func test_key_card_without_effects() -> void:
	make_player()
	var key := instant(&"t_carte_tresor", 0, 1)
	key.targeting = CardDef.Targeting.NONE
	book.add_card(&"t_carte_tresor")
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_carte_tresor")), &"")
	assert_eq(events_of(&"card_used").size(), 1, "carte-clé : card_used seul")


func test_conditions_false() -> void:
	make_player()
	var fx := RecordEffect.new()
	var c := instant(&"t_caillou", 1, 99, fx_list(fx))
	var conds: Array[Condition] = [NeverCondition.new()]
	c.use_conditions = conds
	book.add_card(&"t_caillou", 2)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"conditions")
	assert_eq(book.count_of(&"t_caillou"), 2, "rien de consommé")
	assert_eq(fx.calls.size(), 0)
	assert_eq(events_of(&"card_used").size(), 0)


func test_effect_failure_consumes_nothing() -> void:
	make_player()
	var fx := RecordEffect.new()
	fx.ok = false
	var c := instant(&"t_caillou", 1, 99, fx_list(fx))
	c.cooldown_s = 5.0
	book.add_card(&"t_caillou", 2)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_caillou")
	assert_eq(use(uid), &"effect_failed")
	assert_eq(book.count_of(&"t_caillou"), 2, "aucune charge consommée")
	assert_eq(book.cooldown_left(uid), 0.0, "pas de recharge après un échec")
	assert_eq(events_of(&"card_used").size(), 0)


func test_card_used_targets_monster() -> void:
	make_player()
	var def := MonsterDef.new()
	def.id = &"t_loup"
	var monster := (load("res://systems/monsters/monster_base.tscn") as PackedScene).instantiate() as Monster
	monster.def = def
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	shape.shape = sphere
	monster.get_node("Body").add_child(shape)
	add_child(monster)
	monster.global_position = Vector3(0, 1.6, -10)
	await wait_physics_frames(2)
	var fx := RecordEffect.new()
	var c := instant(&"t_caillou", 1, 99, fx_list(fx))
	c.tags = [&"projectile"] as Array[StringName]
	book.add_card(&"t_caillou", 2)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"")
	var used := events_of(&"card_used")
	assert_eq(used.size(), 1)
	if used.size() == 1:
		assert_eq(used[0]["card_id"], &"t_caillou")
		assert_eq(used[0]["target_kind"], &"monster")
		assert_eq(used[0]["target_id"], &"t_loup")
		assert_eq(used[0]["zone"], &"body")
		assert_true((used[0]["tags"] as Array).has(&"projectile"))
	if fx.calls.size() == 1:
		var ctx := fx.calls[0]
		assert_true(ctx.target == monster, "EffectContext.target = monstre touché")
		assert_false(ctx.locked)
		assert_true(absf(ctx.target_pos.z - (-9.0)) < 0.05, "point d'impact sur la sphère (%s)" % ctx.target_pos)
		assert_true(ctx.user == player)
	else:
		fail("effet non appelé")


func test_card_used_without_target_has_empty_ids() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou")), &"")
	var used := events_of(&"card_used")
	assert_eq(used.size(), 1)
	if used.size() == 1:
		assert_eq(used[0]["target_kind"], &"")
		assert_eq(used[0]["target_id"], &"")
		assert_eq(used[0]["zone"], &"")
	var ctx := fx.calls[0]
	assert_null(ctx.target)
	var expected := player.global_position + Vector3(0, 1.6, 0) + Vector3.FORWARD * 30.0
	assert_true(ctx.target_pos.is_equal_approx(expected), "sans impact : point au bout de la portée")


## Monstre d'essai (monster_base.tscn) avec une sphère de touche de 1 m de rayon centrée en pos.
func _sphere_monster(pos: Vector3) -> Monster:
	var def := MonsterDef.new()
	def.id = &"t_loup"
	var monster := (load("res://systems/monsters/monster_base.tscn") as PackedScene).instantiate() as Monster
	monster.def = def
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	shape.shape = sphere
	monster.get_node("Body").add_child(shape)
	add_child(monster)
	monster.global_position = pos
	return monster


## Mur (couche WORLD) 10 × 10 m, épais de 1 m le long de z, centré en pos.
func _wall(pos: Vector3) -> StaticBody3D:
	return add_box(pos, Vector3(10, 10, 1))


## Usage avec une origine de visée arbitraire (caméra à la 3e personne, ou origine forgée par un client).
func _use_from(uid: int, aim_origin: Vector3, dir: Vector3) -> StringName:
	results.clear()
	book.request_use(uid, aim_origin, dir, 0)
	if results.is_empty():
		fail("use_result non émis pour uid %d" % uid)
		return &"<aucun>"
	return results[-1]["reason"]


func test_ray_forged_origin_behind_wall_stops_at_wall() -> void:
	make_player()
	_sphere_monster(Vector3(0, 1.6, -10))
	_wall(Vector3(0, 1, -6))                    # faces en z = -5,5 (côté joueur) et z = -6,5
	await wait_physics_frames(2)
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	# Origine forgée à 7,5 m (< 8 m), derrière le mur : le rayon caméra seul toucherait le monstre.
	assert_eq(_use_from(book.uid_for_card(&"t_caillou"), Vector3(0, 1.6, -7.5), Vector3.FORWARD), &"")
	assert_eq(fx.calls.size(), 1)
	if fx.calls.size() == 1:
		var ctx := fx.calls[0]
		assert_null(ctx.target, "aucune cible à travers le mur")
		assert_false(ctx.locked)
		assert_true(ctx.target_pos.z > -5.6 and ctx.target_pos.z <= -5.4,
			"point visé sur la face du mur côté joueur (%s)" % ctx.target_pos)
		var expected_dir := (ctx.target_pos - ctx.origin).normalized()
		assert_true(ctx.aim_dir.is_equal_approx(expected_dir), "aim_dir = œil → point visé (%s)" % ctx.aim_dir)
		assert_true(ctx.aim_dir.dot(Vector3.FORWARD) > 0.999, "aim_dir vers l'avant (%s)" % ctx.aim_dir)
	var used := events_of(&"card_used")
	assert_eq(used.size(), 1)
	if used.size() == 1:
		assert_eq(used[0]["target_kind"], &"")
		assert_eq(used[0]["target_id"], &"")
		assert_eq(used[0]["zone"], &"")


func test_ray_entity_beyond_range_from_eye_not_targeted() -> void:
	make_player()
	_sphere_monster(Vector3(0, 1.6, -35))       # touché à z = -34 : dans la portée du rayon caméra forgé, pas de l'œil
	await wait_physics_frames(2)
	var fx := RecordEffect.new()
	var c := instant(&"t_caillou", 1, 99, fx_list(fx))
	c.range_m = 30.0
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(_use_from(book.uid_for_card(&"t_caillou"), Vector3(0, 1.6, -7.5), Vector3.FORWARD), &"", "tir libre, pas de refus")
	assert_eq(fx.calls.size(), 1)
	if fx.calls.size() == 1:
		var ctx := fx.calls[0]
		assert_null(ctx.target, "entité hors de portée depuis l'œil")
		assert_eq(ctx.origin.distance_to(ctx.target_pos), 30.0, "point visé à range_m de l'œil")
		assert_true(ctx.target_pos.distance_to(ctx.origin + Vector3.FORWARD * 30.0) < 0.05,
			"dans la direction visée (%s)" % ctx.target_pos)
	var used := events_of(&"card_used")
	if used.size() == 1:
		assert_eq(used[0]["target_kind"], &"")
		assert_eq(used[0]["zone"], &"")


func test_ray_third_person_camera_behind_player_keeps_target() -> void:
	make_player()
	var monster := _sphere_monster(Vector3(0, 1.6, -10))
	await wait_physics_frames(2)
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	# Caméra 4 m derrière le joueur : cas normal, la cible vue est aussi visible et à portée depuis l'œil.
	assert_eq(_use_from(book.uid_for_card(&"t_caillou"), Vector3(0, 1.6, 4), Vector3.FORWARD), &"")
	if fx.calls.size() == 1:
		var ctx := fx.calls[0]
		assert_true(ctx.target == monster, "cible conservée")
		assert_true(absf(ctx.target_pos.z - (-9.0)) < 0.05, "point d'impact sur la sphère (%s)" % ctx.target_pos)
	else:
		fail("effet non appelé")
	var used := events_of(&"card_used")
	if used.size() == 1:
		assert_eq(used[0]["target_kind"], &"monster")
		assert_eq(used[0]["target_id"], &"t_loup")
		assert_eq(used[0]["zone"], &"body")


## Carte autoguidée (CardDef.homing) : seule à suivre la cible sélectionnée (§11.1). Les tests « locked » ci-dessous
## portaient sur toute carte AIM avant la visée libre ; la règle ne vaut plus que pour ces cartes.
func _homing(c: CardDef) -> CardDef:
	c.homing = true
	return c


func test_locked_target_valid() -> void:
	make_player()
	var t := fake_target(42)
	t.global_position = Vector3(3, 0, -10)
	entities[42] = t
	await wait_physics_frames(1)
	var fx := RecordEffect.new()
	_homing(instant(&"t_caillou", 1, 99, fx_list(fx)))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou"), 42), &"")
	assert_eq(fx.calls.size(), 1)
	if fx.calls.size() == 1:
		var ctx := fx.calls[0]
		assert_true(ctx.locked, "locked")
		assert_true(ctx.target == t)
		assert_true(ctx.target_pos.is_equal_approx(t.get_aim_point()), "target_pos = centre du corps")
		var expected_dir := (t.get_aim_point() - player.get_eye_position()).normalized()
		assert_true(ctx.aim_dir.is_equal_approx(expected_dir), "aim_dir vers le centre du corps")
	var used := events_of(&"card_used")
	if used.size() == 1:
		assert_eq(used[0]["zone"], &"body")


func test_locked_target_unknown() -> void:
	make_player()
	var fx := RecordEffect.new()
	_homing(instant(&"t_caillou", 1, 99, fx_list(fx)))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou"), 777), &"no_target")
	assert_eq(book.count_of(&"t_caillou"), 1)


func test_locked_target_behind_wall() -> void:
	make_player()
	var t := fake_target(7)
	t.global_position = Vector3(0, 0.5, -12)
	entities[7] = t
	_wall(Vector3(0, 1, -6))
	await wait_physics_frames(2)
	var fx := RecordEffect.new()
	_homing(instant(&"t_caillou", 1, 99, fx_list(fx)))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou"), 7), &"no_los")
	assert_eq(book.count_of(&"t_caillou"), 1)
	assert_eq(fx.calls.size(), 0)


func test_locked_target_out_of_range() -> void:
	make_player()
	var t := fake_target(9)
	t.global_position = Vector3(0, 0, -80)
	entities[9] = t
	var fx := RecordEffect.new()
	_homing(instant(&"t_caillou", 1, 99, fx_list(fx)))
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou"), 9), &"range")


func test_free_aim_card_ignores_selected_target() -> void:
	make_player()
	var t := fake_target(42)
	t.global_position = Vector3(3, 0, -10)
	entities[42] = t
	await wait_physics_frames(1)
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))   # visée libre (homing faux, défaut)
	book.add_card(&"t_caillou", 3)
	book.set_open(true)
	assert_eq(use(book.uid_for_card(&"t_caillou"), 42), &"", "cible jointe ignorée, pas de refus")
	assert_eq(use(book.uid_for_card(&"t_caillou"), 777), &"", "cible inconnue jointe : ignorée aussi (pas de no_target)")
	assert_eq(fx.calls.size(), 2)
	for ctx: EffectContext in fx.calls:
		assert_false(ctx.locked, "jamais verrouillé")
		assert_true(ctx.target != t, "la sélection ne détourne pas le tir")
		var expected := player.global_position + Vector3(0, 1.6, 0) + Vector3.FORWARD * 30.0
		assert_true(ctx.target_pos.is_equal_approx(expected), "point visé = rayon du réticule (%s)" % ctx.target_pos)


func test_equip_toggle_and_replace() -> void:
	make_player()
	equip_card(&"t_chapeau", CardDef.Slot.HEAD, {&"max_hp": 10.0})
	equip_card(&"t_casque", CardDef.Slot.HEAD, {&"armor": 0.1})
	book.add_card(&"t_chapeau")
	book.add_card(&"t_casque")
	book.set_open(true)
	var eq := player.equipment
	var chapeau := book.uid_for_card(&"t_chapeau")
	var casque := book.uid_for_card(&"t_casque")
	assert_eq(use(chapeau), &"")
	assert_eq(eq.get_uid(CardDef.Slot.HEAD), chapeau)
	assert_eq(eq.get_card(CardDef.Slot.HEAD).id, &"t_chapeau")
	assert_eq(eq.get_stat(&"max_hp", 100.0), 110.0)
	assert_eq(use(casque), &"", "remplacement dans le même emplacement")
	assert_eq(eq.get_uid(CardDef.Slot.HEAD), casque)
	assert_false(eq.is_equipped(chapeau))
	assert_eq(eq.get_stat(&"max_hp", 100.0), 100.0)
	assert_eq(eq.get_stat(&"armor", 0.0), 0.1)
	assert_eq(use(casque), &"", "bascule : retire")
	assert_eq(eq.get_uid(CardDef.Slot.HEAD), -1)
	assert_eq(book.count_of(&"t_casque"), 1, "une carte équipée n'est pas consommée")
	var evs := events_of(&"card_equipped")
	var seq: Array[String] = []
	for e: Dictionary in evs:
		seq.append("%s:%s:%s" % [e["card_id"], e["slot"], e["equipped"]])
	var head := int(CardDef.Slot.HEAD)
	assert_eq(seq, [
		"t_chapeau:%d:true" % head,
		"t_chapeau:%d:false" % head, "t_casque:%d:true" % head,
		"t_casque:%d:false" % head] as Array[String], "événements card_equipped")


func test_expired_card_removed_and_unequipped() -> void:
	make_player()
	var c := equip_card(&"t_amulette", CardDef.Slot.AMULET, {&"move_speed": 2.0})
	c.lifetime_s = 300.0
	book.add_card(&"t_amulette")
	book.set_open(true)
	var uid := book.uid_for_card(&"t_amulette")
	var stack := book.get_stack(uid)
	assert_true(stack.expires_at > Game.server_time() + 290.0, "expiration à obtention + lifetime_s")
	assert_eq(use(uid), &"")
	assert_eq(player.equipment.get_uid(CardDef.Slot.AMULET), uid)
	stack.expires_at = Game.server_time() - 1.0
	book._check_expired()
	assert_eq(book.count_of(&"t_amulette"), 0, "carte expirée retirée")
	assert_eq(player.equipment.get_uid(CardDef.Slot.AMULET), -1, "et déséquipée")
	var evs := events_of(&"card_equipped")
	assert_eq(evs.size(), 2)
	if evs.size() == 2:
		assert_eq(evs[1]["card_id"], &"t_amulette")
		assert_false(evs[1]["equipped"])


func test_use_expired_card_refused() -> void:
	make_player()
	var fx := RecordEffect.new()
	var c := instant(&"t_torche", 0, 1, fx_list(fx))
	c.lifetime_s = 60.0
	book.add_card(&"t_torche")
	book.set_open(true)
	var uid := book.uid_for_card(&"t_torche")
	book.get_stack(uid).expires_at = Game.server_time() - 1.0
	assert_eq(use(uid), &"expired")
	assert_eq(book.count_of(&"t_torche"), 0)


func test_consumable_takes_duplicate_before_page() -> void:
	make_player()
	var fx := RecordEffect.new()
	var c := instant(&"t_pain", 1, 20, fx_list(fx))
	c.number = NUM_BASE
	book.add_card(&"t_pain", 2)
	book.set_open(true)
	var page_uid := book.get_page(c.number).uid
	assert_eq(use(page_uid), &"", "même en visant la page, le doublon part d'abord")
	assert_not_null(book.get_page(c.number))
	assert_eq(book.get_page(c.number).uid, page_uid)
	assert_eq(book.count_of(&"t_pain"), 1)


func test_card_used_payload_and_use_result() -> void:
	make_player()
	var fx := RecordEffect.new()
	var c := instant(&"t_caillou", 1, 99, fx_list(fx))
	c.tags = [&"projectile", &"stone"] as Array[StringName]
	book.add_card(&"t_caillou", 1)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_caillou")
	assert_eq(use(uid), &"")
	assert_eq(results[-1]["uid"], uid)
	var used := events_of(&"card_used")
	assert_eq(used.size(), 1)
	if used.size() == 1:
		for k: String in ["card_id", "tags", "target_kind", "target_id", "zone"]:
			assert_true(used[0].has(k), "clé %s du payload card_used" % k)
		assert_eq(used[0]["tags"], [&"projectile", &"stone"] as Array[StringName])
