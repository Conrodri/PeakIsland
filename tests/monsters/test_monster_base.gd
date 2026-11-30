# Rôle : tests de T12 — base du monstre (net_setup, contrat, Hurtbox body, zone eye du cyclope, réplication) sur
# les 5 scènes réelles du catalogue.
# Exécution : tests (pair hors-ligne, serveur).
extends "res://tests/monsters/monster_test_base.gd"

const IDS: Array[StringName] = [&"monstre_arbre", &"cyclope", &"loup", &"golem_de_pierre", &"feu_follet"]


func test_net_setup_fills_def_hp_and_net_id() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var def := Db.monster(&"loup")
	assert_true(m.def == def, "def lue dans Db")
	assert_eq(m.net_id, Game.net_id_of(m))
	assert_true(m.net_id != 0)
	assert_eq(m.health.max_hp, def.max_hp)
	assert_eq(m.health.hp, def.max_hp)
	assert_eq(m.health.default_multiplier, def.default_multiplier)
	assert_eq(m.health.rules.size(), def.damage_rules.size())
	assert_eq(m.target_peer, 0)
	assert_eq(m.get_engaged_peers().size(), 0)
	assert_true(Game.get_entity(m.net_id) == m)


func test_net_setup_unknown_monster_is_an_error() -> void:
	var m := (load("res://systems/monsters/loup/loup.tscn") as PackedScene).instantiate() as Monster
	begin_expect_errors()
	m.net_setup({"monster_id": &"inexistant", "net_id": 5})
	end_expect_errors(1)
	assert_null(m.def)
	m.free()


func test_spawned_monster_without_def_is_an_error_and_despawned_by_the_server() -> void:
	var path := "res://systems/monsters/loup/loup.tscn"
	begin_expect_errors()
	var m := Game.spawn_entity(path, Transform3D(Basis(), ground(FAR_M, FAR_M)), {"monster_id": &"inexistant"}) as Monster
	assert_not_null(m)
	var id := m.net_id
	await wait_frames(2)
	end_expect_errors(1)
	assert_null(Game.get_entity(id), "pas de monstre fantôme : retiré par le serveur")


func test_ai_constants_come_from_the_def() -> void:
	var d := MonsterDef.new()
	assert_eq([d.active_range_m, d.despawn_delay_s, d.wander_radius_m, d.wander_speed_factor, d.rest_min_s, d.rest_max_s],
		[80.0, 4.0, 6.0, 0.5, 2.0, 5.0])
	d.id = &"pinata_portee"
	d.max_hp = 10.0
	d.behavior = MonsterDef.Behavior.AGGRESSIVE
	d.aggro_range = 30.0
	d.attack_damage = 0.0
	d.active_range_m = 20.0
	d.scene_path = "res://systems/monsters/loup/loup.tscn"
	Db.register_test_def(d)
	var m := spawn_monster(&"pinata_portee", 100.0, 100.0)
	place(player, 130.0, 100.0)   # 30 m : au-delà de active_range_m (20), alors que le défaut serait 80
	await wait_physics_frames(3)
	assert_eq(m.target_peer, 0, "IA inactive hors active_range_m")
	place(player, 115.0, 100.0)
	await wait_physics_frames(3)
	assert_eq(m.target_peer, 1, "IA active à 15 m")


func test_all_five_scenes_have_body_and_aim_point() -> void:
	for id: StringName in IDS:
		var m := spawn_monster(id, 100.0, 100.0)
		var bodies := 0
		for hb: Node in m.find_children("*", "Hurtbox", true, false):
			if (hb as Hurtbox).zone == &"body":
				bodies += 1
		assert_eq(bodies, 1, "%s : exactement une Hurtbox body" % id)
		var body := m.get_body_hurtbox()
		assert_not_null(body, "%s : get_body_hurtbox" % id)
		assert_true(body.get_child_count() > 0, "%s : Body a une forme" % id)
		var aim := m.get_aim_point()
		var h := aim.y - m.global_position.y
		assert_true(h > 0.3 and h < 2.5, "%s : centre du corps à %.2f m du sol" % [id, h])
		assert_eq(m.collision_layer, Layers.MONSTER)
		assert_eq(m.collision_mask, Layers.WORLD | Layers.PLAYER)


func test_cyclops_eye_zone_follows_visual_marker_and_is_small() -> void:
	var m := spawn_monster(&"cyclope", 100.0, 100.0)
	var eye := m.get_node("Eye") as Hurtbox
	var marker := m.find_child("zone_eye", true, false) as Marker3D
	assert_not_null(eye)
	assert_not_null(marker)
	assert_eq(eye.zone, &"eye")
	assert_true(eye.global_position.distance_to(marker.global_position) < 0.01, "Eye sur le repère zone_eye")
	var shape := (eye.get_child(0) as CollisionShape3D).shape as SphereShape3D
	assert_true(shape.radius <= 0.3, "œil assez petit pour demander de viser")
	assert_true(eye.global_position.y > m.get_aim_point().y, "l'œil est au-dessus du centre du corps")


func test_wisp_hurtbox_is_generous() -> void:
	var m := spawn_monster(&"feu_follet", 100.0, 100.0)
	var shape := (m.get_body_hurtbox().get_child(0) as CollisionShape3D).shape as SphereShape3D
	assert_true(shape.radius >= 0.6, "zone de touche généreuse pour le filet")


func test_replication_config() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var sync := m.get_node("Sync") as MultiplayerSynchronizer
	assert_not_null(sync.replication_config)
	var paths: Array[String] = []
	for p: NodePath in sync.replication_config.get_properties():
		paths.append(String(p))
	for expected: String in [":position", ":rotation", ":target_peer", ":anim_state", "Health:hp", "Health:max_hp"]:
		assert_true(paths.has(expected), "réplique %s" % expected)


func test_windup_data() -> void:
	# Loup 0,5 s (0,3 avant G2) : à l'écran, 0,3 s ne laissait pas le temps de réagir (≈ 0,25 s) puis de s'écarter.
	assert_eq(Db.monster(&"loup").attack_windup_s, 0.5)
	assert_eq(Db.monster(&"monstre_arbre").attack_windup_s, 0.6)
	assert_eq(Db.monster(&"golem_de_pierre").attack_windup_s, 0.7)
	assert_eq(Db.monster(&"cyclope").attack_windup_s, 0.8)


## G2 : un coup se voit venir. Armement ≥ temps de réaction humain (0,25 s) + marge pour s'écarter, et l'animation
## d'attaque (ATTACK_ANIM_REFERENCE_S × windup / ATTACK_IMPACT_T) se termine avant la recharge (ARCHI §14.4).
func test_every_attack_is_dodgeable_and_fits_its_cooldown() -> void:
	var files := DirAccess.get_files_at("res://data/monsters")
	assert_true(files.size() > 0, "data/monsters lisible")
	for f: String in files:
		if not f.ends_with(".tres"):
			continue
		var def := Db.monster(StringName(f.get_basename()))
		assert_not_null(def, "MonsterDef %s" % f)
		if def == null or def.attack_damage <= 0.0 or def.attack_range <= 0.0:
			continue
		assert_true(def.attack_windup_s >= 0.5, "%s : armement %.2f s ≥ 0,5 s" % [def.id, def.attack_windup_s])
		var anim_s := Monster.ATTACK_ANIM_REFERENCE_S * def.attack_windup_s / Monster.ATTACK_IMPACT_T
		assert_true(anim_s < def.attack_cooldown_s, "%s : animation %.2f s < recharge %.2f s" % [def.id, anim_s, def.attack_cooldown_s])
