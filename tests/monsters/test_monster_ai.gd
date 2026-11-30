# Rôle : tests de T12 — IA serveur : poursuite puis abandon, attaque calée sur attack_windup_s, esquive, orientation,
# terrain, inactivité au-delà de 80 m, errance (ARCHI §14, §14.4).
# Exécution : tests (pair hors-ligne, serveur). Joueur 1 figé (physique coupée) ; le monstre agit seul.
extends "res://tests/monsters/monster_test_base.gd"

const PHYSICS_DT := 1.0 / 60.0


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Avance image par image jusqu'à ce que le monstre soit en train d'attaquer ; faux si trop long.
func _wait_attack(m: Monster, max_frames: int) -> bool:
	for i in range(max_frames):
		if m.anim_state == &"attack":
			return true
		await wait_physics_frames(1)
	return m.anim_state == &"attack"


func test_chases_then_gives_up() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 110.0, 100.0)
	await wait_physics_frames(3)
	assert_eq(m.target_peer, 1, "cible prise")
	var d0 := _flat_dist(m.global_position, player.global_position)
	await wait_physics_frames(20)
	var d1 := _flat_dist(m.global_position, player.global_position)
	assert_true(d1 < d0 - 1.0, "poursuite : %.1f → %.1f" % [d0, d1])
	place(player, 100.0 + 70.0, 100.0)   # au-delà de leash_range (40), dans les 80 m
	await wait_physics_frames(3)
	assert_eq(m.target_peer, 0, "abandon")
	assert_true(m.get_engaged_peers().is_empty())


func test_stays_on_terrain_while_moving() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 112.0, 100.0)
	await wait_physics_frames(30)
	var world := Game.get_world()
	assert_true(m.global_position.x > 100.5, "il a bougé")
	assert_true(absf(m.global_position.y - world.height_at(m.global_position.x, m.global_position.z)) < 0.01, "posé sur le terrain")


func test_faces_movement_direction() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 100.0, 112.0)   # vers +Z
	await wait_physics_frames(20)
	var forward := -m.global_transform.basis.z
	assert_true(forward.dot(Vector3(0.0, 0.0, 1.0)) > 0.9, "regarde vers le joueur (%s)" % forward)


func test_attack_damage_lands_after_windup_not_before() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 101.5, 100.0)   # à portée (2 m)
	var full := player.health.hp
	assert_true(await _wait_attack(m, 10), "le loup attaque")
	var frames := 0
	while player.health.hp >= full and frames < 120:
		await wait_physics_frames(1)
		frames += 1
	var t := float(frames) * PHYSICS_DT
	var windup := m.def.attack_windup_s
	assert_true(player.health.hp < full, "dégâts appliqués")
	assert_eq(player.health.hp, full - m.def.attack_damage)
	assert_true(t >= windup - 2.0 * PHYSICS_DT, "pas avant l'armement (%.3f s < %.3f s)" % [t, windup])
	assert_true(t <= windup + 3.0 * PHYSICS_DT, "juste après l'armement (%.3f s)" % t)


func test_target_leaving_range_during_windup_dodges_the_hit() -> void:
	var m := spawn_monster(&"cyclope", 100.0, 100.0)   # armement 0,8 s, portée 3 m
	place(player, 102.0, 100.0)
	var full := player.health.hp
	assert_true(await _wait_attack(m, 10), "le cyclope attaque")
	place(player, 108.0, 100.0)   # hors de 3 × 1,2 = 3,6 m
	await wait_seconds(1.0)
	assert_eq(player.health.hp, full, "aucun dégât : cible écartée")


func test_target_within_tolerance_still_hit() -> void:
	var m := spawn_monster(&"cyclope", 100.0, 100.0)
	place(player, 102.0, 100.0)
	var full := player.health.hp
	assert_true(await _wait_attack(m, 10))
	place(player, 103.4, 100.0)   # 3,4 m ≤ 3,6 m
	await wait_seconds(1.0)
	assert_true(player.health.hp < full, "encore dans attack_range × 1,2")


func test_attack_cooldown_counts_from_attack_start() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)   # cadence 1,6 s, armement 0,5 s : coups à 0,5 s et 2,1 s
	place(player, 101.5, 100.0)
	assert_true(await _wait_attack(m, 10))
	var hits := 0
	var last := player.health.hp
	for i in range(150):   # 2,5 s
		await wait_physics_frames(1)
		if player.health.hp < last:
			hits += 1
			last = player.health.hp
	assert_eq(hits, 2, "deux coups en 2,5 s (cadence 1,6 s depuis le début de l'attaque)")


## G2 : « ! » au-dessus du monstre pendant l'armement quand il vise le joueur local, masqué à l'impact.
func test_attack_warning_shown_during_windup_only() -> void:
	var m := spawn_monster(&"cyclope", 100.0, 100.0)   # armement 0,8 s
	place(player, 102.0, 100.0)
	assert_false(m.is_attack_warning_visible(), "pas d'alerte au repos")
	assert_true(await _wait_attack(m, 10), "le cyclope attaque")
	assert_eq(m.target_peer, Net.local_id(), "vise le joueur local")
	assert_true(m.is_attack_warning_visible(), "alerte dès le début de l'armement")
	var warn := m.get_node("AttackWarning") as Label3D
	assert_true(warn.no_depth_test and warn.fixed_size, "visible à travers le joueur, taille fixe à l'écran")
	assert_true(warn.position.y > 1.0, "au-dessus du monstre (%.2f m)" % warn.position.y)
	await wait_seconds(m.def.attack_windup_s + 0.1)
	assert_false(m.is_attack_warning_visible(), "masquée après l'impact")


func test_attack_warning_not_shown_for_another_player() -> void:
	var m := spawn_monster(&"cyclope", 100.0, 100.0)
	m.target_peer = Net.local_id() + 1000
	m.anim_state = &"attack"
	assert_false(m.is_attack_warning_visible(), "un coup destiné à un autre joueur n'alerte pas le joueur local")


func test_inactive_beyond_80_m() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	var home := m.global_position
	m._state = Monster.State.WANDER
	m._goal = home + Vector3(5.0, 0.0, 0.0)
	place(player, 100.0 + 100.0, 100.0)
	await wait_physics_frames(30)
	assert_true(m.global_position.distance_to(home) < 0.01, "immobile : aucun joueur à moins de 80 m")
	place(player, 100.0 + 50.0, 100.0)
	await wait_physics_frames(30)
	assert_true(m.global_position.distance_to(home) > 0.3, "actif dès qu'un joueur est à moins de 80 m")


func test_stationary_monster_never_moves() -> void:
	var def := (Db.monster(&"loup") as MonsterDef).duplicate() as MonsterDef
	def.id = &"statue_t"
	def.behavior = MonsterDef.Behavior.STATIONARY
	Db.register_test_def(def)
	var m := Game.spawn_entity("res://systems/monsters/loup/loup.tscn", Transform3D(Basis(), ground(100.0, 100.0)),
		{"monster_id": &"statue_t"}) as Monster
	var home := m.global_position
	place(player, 106.0, 100.0)
	await wait_physics_frames(30)
	assert_true(m.global_position.distance_to(home) < 0.01)
	assert_eq(m.target_peer, 0, "ne réagit qu'aux coups")


func test_wisp_wanders_and_never_attacks() -> void:
	var m := spawn_monster(&"feu_follet", 100.0, 100.0)
	place(player, 100.0, 103.0)   # hors du chemin : un monstre sans attaque ne traverse plus les joueurs
	var full := player.health.hp
	hit_body(m, 1.0, [&"projectile", &"stone"], 1)
	m._state = Monster.State.WANDER
	m._goal = m.global_position + Vector3(3.0, 0.0, 0.0)
	var start := m.global_position
	await wait_physics_frames(60)
	assert_eq(player.health.hp, full, "n'attaque pas")
	assert_true(m.global_position.distance_to(start) > 0.5, "erre")
	assert_ne_anim(m, &"attack")


func assert_ne_anim(m: Monster, state: StringName) -> void:
	assert_true(m.anim_state != state, "anim_state ≠ %s" % state)


func test_dead_player_is_not_targeted() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 105.0, 100.0)
	player.health.hp = 0.0
	await wait_physics_frames(5)
	assert_eq(m.target_peer, 0)
	assert_true(m.get_engaged_peers().is_empty())
