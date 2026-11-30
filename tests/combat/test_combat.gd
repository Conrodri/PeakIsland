# Rôle : tests du combat (T6, G1, T20) — Health, Hurtbox, projectiles (libre, verrouillé, explosion), rocher, tir ami, mêlée,
# cible verrouillée (CombatRules.resolve_locked), visée non finie (bad_dir).
# Exécution : lanceur de tests headless (pair hors-ligne = serveur). Entités d'essai construites en code.
extends TestCase

const PEBBLE := "res://systems/combat/projectiles/pebble.tscn"
const FIREBALL := "res://systems/combat/projectiles/fireball.tscn"
const BOULDER := "res://systems/combat/projectiles/boulder.tscn"
const PLAYER_SCENE := "res://systems/player/player.tscn"


## Monstre d'essai : corps sphère r 0,6 centré à 1 m ; œil sphère r 0,25 en avant (−X local), dans le corps.
class _Mon:
	extends Monster
	func get_aim_point() -> Vector3:
		return global_position + Vector3(0.0, 1.0, 0.0)
	func get_body_hurtbox() -> Hurtbox:
		return get_node("Body") as Hurtbox


class _Equip:
	extends Node
	signal changed
	var card: CardDef
	func get_weapon() -> CardDef:
		return card


class _EquipStale:
	extends _Equip
	var weapon_card_id: StringName = &"epee_de_fer"   # répliqué ; la copie locale (card) est encore vide


class _Pl:
	extends Node3D
	var peer_id: int = 1
	var health: Health
	var equipment: Object
	var stats: Dictionary = {}
	var eye_override: Variant = null      # Vector3 : position d'œil forcée (œil non fini)
	var played: Array = []                # gestes demandés à play_action
	func play_action(action: StringName, _card: StringName = &"") -> void:
		played.append(action)
	func get_eye_position() -> Vector3:
		if eye_override != null:
			return eye_override
		return global_position + Vector3(0.0, 1.0, 0.0)
	func get_stat(stat: StringName, base: float) -> float:
		return float(stats.get(stat, base))


## Cible verrouillable SANS être un Monster (duck typing de CombatRules.resolve_locked) : PV, centre du corps, Hurtbox body.
class _Duck:
	extends Node3D
	var health: Health
	func get_aim_point() -> Vector3:
		return global_position + Vector3(0.0, 1.0, 0.0)
	func get_body_hurtbox() -> Hurtbox:
		return get_node("Body") as Hurtbox


func _rule(zone: StringName, tags: Array[StringName], mult: float, kill: bool) -> DamageRule:
	var r := DamageRule.new()
	r.zone = zone
	r.required_tags = tags
	r.multiplier = mult
	r.instakill = kill
	return r


## Règles du cyclope : corps 0 ; œil mort au projectile, 0 sinon.
func _cyclops_rules() -> Array[DamageRule]:
	var out: Array[DamageRule] = []
	out.append(_rule(&"eye", [&"projectile"], 1.0, true))
	out.append(_rule(&"eye", [], 0.0, false))
	out.append(_rule(&"body", [], 0.0, false))
	return out


func _hurtbox(parent: Node, name: String, zone: StringName, pos: Vector3, radius: float) -> Hurtbox:
	var hb := Hurtbox.new()
	hb.name = name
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


func _monster(pos: Vector3, rules: Array[DamageRule], with_eye: bool = true, max_hp: float = 100.0) -> _Mon:
	var m := _Mon.new()
	var h := Health.new()
	h.name = "Health"
	h.max_hp = max_hp
	h.rules = rules
	m.add_child(h)
	m.position = pos
	add_child(m)
	_hurtbox(m, "Body", &"body", Vector3(0.0, 1.0, 0.0), 0.6)
	if with_eye:
		_hurtbox(m, "Eye", &"eye", Vector3(-0.7, 1.0, 0.0), 0.25)
	return m


func _info(amount: float, tags: Array[StringName], zone: StringName = &"body") -> DamageInfo:
	var i := DamageInfo.new()
	i.amount = amount
	i.tags = tags
	i.zone = zone
	return i


func _floor() -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	cs.shape = box
	sb.add_child(cs)
	sb.position = Vector3(0.0, -0.5, 0.0)
	add_child(sb)


## Projectile réel (scène) ; params fusionnés avec des valeurs par défaut d'essai.
func _shoot(scene: String, from: Vector3, vel: Vector3, extra: Dictionary = {}) -> Projectile:
	var p := (load(scene) as PackedScene).instantiate() as Projectile
	var params := {"velocity": vel, "gravity": 0.0, "damage": 5.0, "tags": [&"stone"], "peer": 7,
		"card": &"carte_essai", "life_s": 3.0}
	params.merge(extra, true)
	p.net_setup(params)
	p.position = from
	add_child(p)
	return p


## Attend qu'une condition devienne vraie, sondée à chaque pas physique (R3 D33 : pas de marge de temps fixe).
## Renvoie son état final ; timeout_s n'est qu'un filet contre un test bloqué.
func _wait_until(cond: Callable, timeout_s: float = 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while not bool(cond.call()):
		if Time.get_ticks_msec() > deadline:
			return bool(cond.call())
		await get_tree().physics_frame
	return true


## Attend que le nœud soit libéré ou en file de libération (weakref : une lambda ne capture pas un objet libéré).
func _wait_gone(n: Object, timeout_s: float = 5.0) -> bool:
	var ref: WeakRef = weakref(n)
	n = null
	var gone := func() -> bool:
		var o: Object = ref.get_ref()
		return o == null or (o as Node).is_queued_for_deletion()
	return await _wait_until(gone, timeout_s)


## Attend la fin de la cadence de la mêlée (swing_s).
func _wait_swing(melee: MeleeAttack) -> void:
	assert_true(await _wait_until(func() -> bool: return Time.get_ticks_msec() >= melee._next_swing_ms), "cadence écoulée")


# --- Health ---------------------------------------------------------------------------------------

func test_health_default_multiplier_and_signals() -> void:
	var h := Health.new()
	h.max_hp = 50.0
	h.default_multiplier = 0.5
	add_child(h)
	var log: Array = []
	h.hp_changed.connect(func(hp: float, mx: float) -> void: log.append(["hp", hp, mx]))
	h.damaged.connect(func(_i: DamageInfo, a: float) -> void: log.append(["dmg", a]))
	var applied := h.apply_damage(_info(20.0, []))
	assert_eq(applied, 10.0)
	assert_eq(h.hp, 40.0)
	assert_eq(log.size(), 2)
	h.heal(100.0)
	assert_eq(h.hp, 50.0, "soin plafonné")


func test_health_first_matching_rule_wins() -> void:
	var h := Health.new()
	var rules: Array[DamageRule] = []
	rules.append(_rule(&"head", [], 3.0, false))
	rules.append(_rule(&"", [&"fire"], 2.0, false))
	rules.append(_rule(&"", [], 0.5, false))
	h.rules = rules
	h.max_hp = 1000.0
	add_child(h)
	assert_eq(h.apply_damage(_info(10.0, [&"fire"], &"head")), 30.0, "zone head d'abord")
	assert_eq(h.apply_damage(_info(10.0, [&"fire"], &"body")), 20.0, "tag fire")
	assert_eq(h.apply_damage(_info(10.0, [&"axe"], &"body")), 5.0, "règle fourre-tout")


func test_health_instakill_and_died_once() -> void:
	var h := Health.new()
	h.rules = [_rule(&"eye", [&"projectile"], 1.0, true)]
	add_child(h)
	var died: Array = []
	h.died.connect(func(i: DamageInfo) -> void: died.append(i))
	var applied := h.apply_damage(_info(1.0, [&"projectile"], &"eye"))
	assert_eq(applied, 100.0, "dégâts = PV restants")
	assert_true(h.is_dead())
	assert_eq(died.size(), 1)
	assert_eq(h.apply_damage(_info(50.0, [])), 0.0, "mort : plus de dégâts")
	assert_eq(died.size(), 1)
	h.revive()
	assert_false(h.is_dead())
	assert_eq(h.hp, h.max_hp)


func test_health_revive_ratio() -> void:
	var h := Health.new()
	add_child(h)
	h.apply_damage(_info(100.0, []))
	assert_true(h.is_dead())
	h.revive(0.5)
	assert_eq(h.hp, 50.0, "revive(0.5) : moitié des PV max")
	h.hp = 0.0
	begin_expect_errors()
	h.revive(0.0)
	end_expect_errors(1)
	assert_true(h.is_dead(), "ratio nul refusé")


func test_health_damaged_emitted_at_zero() -> void:
	var h := Health.new()
	h.rules = _cyclops_rules()
	add_child(h)
	var got: Array = []
	h.damaged.connect(func(_i: DamageInfo, a: float) -> void: got.append(a))
	assert_eq(h.apply_damage(_info(30.0, [&"melee"], &"body")), 0.0)
	assert_eq(got, [0.0], "damaged émis à 0")
	assert_eq(h.hp, 100.0)


func test_health_set_max_hp_keeps_ratio() -> void:
	var h := Health.new()
	h.max_hp = 100.0
	add_child(h)
	h.apply_damage(_info(50.0, []))
	h.set_max_hp(150.0, true)
	assert_eq(h.max_hp, 150.0)
	assert_eq(h.hp, 75.0, "50 % conservé")
	h.set_max_hp(60.0, false)
	assert_eq(h.hp, 60.0, "sans keep_ratio : plafonné")


func test_health_player_armor_and_max_hp_stat() -> void:
	var pl := _Pl.new()
	pl.stats = {"armor": 0.5, "max_hp": 200.0}
	var h := Health.new()
	h.name = "Health"
	pl.add_child(h)
	add_child(pl)
	await wait_frames(2)
	assert_eq(h.max_hp, 200.0, "max_hp suit la statistique")
	assert_eq(h.hp, 200.0)
	assert_eq(h.apply_damage(_info(10.0, [])), 5.0, "armure 50 %")
	pl.stats["armor"] = 0.95
	assert_eq(h.apply_damage(_info(10.0, [])), 2.0, "plafond 0,8")


func test_hurtbox_sets_zone_and_entity() -> void:
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule])
	var eye := m.get_node("Eye") as Hurtbox
	assert_eq(eye.collision_layer, Layers.HURTBOX)
	assert_eq(eye.get_entity(), m)
	var seen: Array = []
	m.health.damaged.connect(func(i: DamageInfo, _a: float) -> void: seen.append(i.zone))
	eye.receive_hit(_info(1.0, []))
	assert_eq(seen, [&"eye"])


func test_feedback_overlay_differs_for_zero() -> void:
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	m.add_child(mesh)
	m.health._play_feedback(5.0, Vector3.ZERO)
	var hit_color := (mesh.material_overlay as StandardMaterial3D).albedo_color
	m.health._play_feedback(0.0, Vector3.ZERO)
	var zero_color := (mesh.material_overlay as StandardMaterial3D).albedo_color
	assert_true(hit_color != zero_color, "repère différent à 0 dégât")
	assert_true(await _wait_until(func() -> bool: return mesh.material_overlay == null), "le clignotement s'efface")


# --- Projectiles ----------------------------------------------------------------------------------

func test_projectile_free_shot_hits_eye_once() -> void:
	var m := _monster(Vector3.ZERO, _cyclops_rules())
	await wait_physics_frames(2)
	var hits: Array = []
	m.health.damaged.connect(func(i: DamageInfo, a: float) -> void: hits.append([i.zone, a, i.tags]))
	var p := _shoot(PEBBLE, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0))
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_eq(hits.size(), 1, "un seul coup")
	assert_eq(hits[0][0], &"eye")
	assert_true((hits[0][2] as Array).has(&"projectile") and (hits[0][2] as Array).has(&"stone"))
	assert_true(m.health.is_dead(), "œil + projectile = mort")
	assert_true(_gone(p), "projectile disparu")


func test_projectile_locked_hits_body_only() -> void:
	var m := _monster(Vector3.ZERO, _cyclops_rules())
	m.net_id = 11
	await wait_physics_frames(2)
	var hits: Array = []
	m.health.damaged.connect(func(i: DamageInfo, a: float) -> void: hits.append([i.zone, a]))
	var p := _shoot(PEBBLE, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0), {"target_net_id": 11})
	p.entity_resolver = func(id: int) -> Node: return m if id == 11 else null
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0][0], &"body", "zone œil ignorée")
	assert_eq(hits[0][1], 0.0)
	assert_false(m.health.is_dead(), "cible verrouillée : vivante")


func test_projectile_ignores_shooter() -> void:
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	var shooter := _Pl.new()
	shooter.peer_id = 7
	var sh := Health.new()
	sh.name = "Health"
	shooter.add_child(sh)
	shooter.position = Vector3(-3.0, 0.0, 0.0)
	add_child(shooter)
	_hurtbox(shooter, "Body", &"body", Vector3(0.0, 1.0, 0.0), 0.5)
	await wait_physics_frames(2)
	var p := _shoot(PEBBLE, Vector3(-3.4, 1.0, 0.0), Vector3(30.0, 0.0, 0.0))
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_eq(sh.hp, sh.max_hp, "tireur épargné")
	assert_true(m.health.hp < m.health.max_hp, "le projectile a traversé jusqu'au monstre")


func test_projectile_world_impact_no_damage() -> void:
	_floor()
	var m := _monster(Vector3(20.0, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	var p := _shoot(PEBBLE, Vector3(0.0, 3.0, 0.0), Vector3(0.0, -30.0, 0.0))
	assert_true(await _wait_gone(p), "disparaît au sol")
	assert_eq(m.health.hp, m.health.max_hp)


func test_projectile_expires() -> void:
	var p := _shoot(PEBBLE, Vector3(0.0, 50.0, 0.0), Vector3(1.0, 0.0, 0.0), {"life_s": 0.2})
	assert_true(await _wait_gone(p), "fin de vie")


func test_explosion_neighbours_and_direct_hit() -> void:
	var direct := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	var near := _monster(Vector3(0.0, 0.0, 2.0), [] as Array[DamageRule], false)
	var far := _monster(Vector3(0.0, 0.0, 30.0), [] as Array[DamageRule], false)
	var cyc := _monster(Vector3(0.0, 0.0, -2.0), _cyclops_rules())
	await wait_physics_frames(2)
	var near_log: Array = []
	near.health.damaged.connect(func(i: DamageInfo, a: float) -> void: near_log.append([i.zone, a, i.tags]))
	var p := _shoot(FIREBALL, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0),
		{"damage": 20.0, "explosion_radius": 4.0, "explosion_damage": 8.0, "tags": [&"fire"]})
	assert_true(await _wait_gone(p), "boule de feu disparue")
	assert_eq(direct.health.hp, 80.0, "coup direct seul, pas d'explosion en plus")
	assert_eq(near.health.hp, 92.0, "voisin : 8")
	assert_eq(near_log[0][0], &"body")
	assert_true((near_log[0][2] as Array).has(&"explosion") and (near_log[0][2] as Array).has(&"fire"))
	assert_eq(far.health.hp, 100.0, "hors rayon")
	assert_false(cyc.health.is_dead(), "cyclope voisin vivant")
	assert_eq(cyc.health.hp, 100.0)


func test_explosion_cannot_kill_cyclops_body() -> void:
	var cyc := _monster(Vector3.ZERO, _cyclops_rules())
	await wait_physics_frames(2)
	_floor()
	await wait_physics_frames(1)
	var p := _shoot(FIREBALL, Vector3(-3.0, 0.2, 0.0), Vector3(20.0, -1.0, 0.0),
		{"damage": 20.0, "explosion_radius": 5.0, "explosion_damage": 50.0})
	assert_true(await _wait_gone(p), "boule de feu disparue")
	assert_false(cyc.health.is_dead())


# --- Rocher ---------------------------------------------------------------------------------------

## Params d'essai d'un FallingHazard : valeurs de jeu obligatoires par défaut (celles du Rocher), surchargées par p.
func _hazard_params(p: Dictionary) -> Dictionary:
	var out := {"gravity": 25.0, "impact_radius": 1.5, "linger_s": 3.0}
	out.merge(p, true)
	return out


func test_boulder_missing_param_errors_and_despawns() -> void:
	_floor()
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	var params := _hazard_params({"delay_s": 0.0, "damage": 12.0, "tags": [], "peer": 0, "card": &"carte_essai"})
	params.erase("impact_radius")
	begin_expect_errors()
	b.net_setup(params)
	b.position = Vector3(0.0, 6.0, 0.0)
	add_child(b)
	await wait_frames(2)
	end_expect_errors(2)
	assert_true(not is_instance_valid(b) or b.is_queued_for_deletion(), "danger incomplet : disparu sans simulation")
	await wait_physics_frames(5)
	assert_eq(m.health.hp, 100.0, "aucun dégât")


func test_card_data_provides_hazard_params() -> void:
	# Toute carte qui fait apparaître un FallingHazard fournit ses clés obligatoires dans la donnée.
	var checked := 0
	for file: String in DirAccess.get_files_at("res://data/cards"):
		if not file.ends_with(".tres"):
			continue
		var card := load("res://data/cards/" + file) as CardDef
		if card == null:
			continue
		for fx: CardEffect in card.effects:
			var spawn := fx as SpawnAtTargetEffect
			if spawn == null:
				continue
			var node := (load(spawn.scene_path) as PackedScene).instantiate()
			var is_hazard := node is FallingHazard
			node.free()
			if not is_hazard:
				continue
			checked += 1
			for key: String in FallingHazard.REQUIRED_PARAMS:
				assert_true(spawn.params.has(key), "%s : params sans « %s »" % [file, key])
	assert_true(checked > 0, "au moins une carte fait tomber un FallingHazard")


func test_boulder_waits_then_falls_and_hurts() -> void:
	_floor()
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	b.net_setup(_hazard_params({"delay_s": 0.4, "damage": 12.0, "tags": [&"rock"], "peer": 0, "card": &"carte_essai"}))
	b.position = Vector3(0.0, 6.0, 0.0)
	add_child(b)
	await wait_physics_frames(8)
	assert_eq(b.position.y, 6.0, "immobile pendant delay_s")
	assert_true(await _wait_until(func() -> bool: return m.health.hp < m.health.max_hp), "impact")
	assert_true(b.position.y < 3.0, "tombé")
	assert_eq(m.health.hp, 88.0, "dégâts à l'impact")
	assert_true(is_instance_valid(b) and not b.is_queued_for_deletion(), "reste un moment après l'impact")


func test_boulder_despawns_after_landing() -> void:
	_floor()
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	b.net_setup(_hazard_params({"delay_s": 0.0, "damage": 1.0, "tags": [], "peer": 0, "card": &"carte_essai", "linger_s": 0.3}))
	b.position = Vector3(5.0, 2.0, 5.0)
	add_child(b)
	assert_true(await _wait_gone(b), "disparu")


func test_boulder_on_cyclops_head_hits_body_only() -> void:
	# Règles du cyclope, œil AU-DESSUS du corps : le rocher touche l'œil en premier, mais ne frappe que le corps.
	var m := _monster(Vector3.ZERO, _cyclops_rules(), false)
	_hurtbox(m, "Eye", &"eye", Vector3(0.0, 1.75, 0.0), 0.25)
	await wait_physics_frames(2)
	var hits: Array = []
	m.health.damaged.connect(func(i: DamageInfo, a: float) -> void: hits.append([i.zone, a]))
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	b.net_setup(_hazard_params({"delay_s": 0.0, "damage": 40.0, "tags": [&"projectile", &"heavy"], "peer": 7, "card": &"carte_essai"}))
	b.position = Vector3(0.0, 6.0, 0.0)
	add_child(b)
	assert_true(await _wait_until(func() -> bool: return not hits.is_empty()), "impact")
	await wait_physics_frames(3)
	assert_true(b.position.y < 2.1, "tombé sur la tête")
	assert_eq(hits.size(), 1, "un seul coup pour l'entité")
	assert_eq(hits[0], [&"body", 0.0], "zone body, 0 dégât")
	assert_false(m.health.is_dead(), "le rocher ne tue pas le cyclope par l'œil")
	assert_eq(m.health.hp, m.health.max_hp)


# --- Tir ami (jeu coopératif, CombatRules.can_hit) ------------------------------------------------

## Joueur réel (player.tscn), distant (pair ≠ 1 : pas de caméra, reste en place) ; Hurtbox body de la scène.
func _player(peer: int, pos: Vector3) -> Player:
	var p := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	p.name = str(peer)
	p.position = pos
	add_child(p)
	return p


func test_can_hit_rule() -> void:
	var pl := _player(7, Vector3(0.0, 0.0, 5.0))
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	await wait_physics_frames(1)
	var pl_hb := pl.get_node("Hurtbox") as Hurtbox
	var from_player := _info(1.0, [])
	from_player.source_peer = 7
	var from_monster := _info(1.0, [])
	assert_false(CombatRules.can_hit(from_player, pl_hb), "un joueur ne se blesse pas lui-même")
	from_player.source_peer = 3
	assert_false(CombatRules.can_hit(from_player, pl_hb), "un joueur ne blesse pas un autre joueur")
	assert_true(CombatRules.can_hit(from_player, m.get_node("Body") as Hurtbox), "un joueur blesse un monstre")
	assert_true(CombatRules.can_hit(from_monster, pl_hb), "un monstre (source_peer 0) blesse un joueur")


func test_projectile_passes_through_players() -> void:
	var m := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	var shooter := _player(7, Vector3(-6.0, 0.0, 0.0))
	var ally := _player(8, Vector3(-3.0, 0.0, 0.0))
	await wait_physics_frames(2)
	var p := _shoot(PEBBLE, Vector3(-9.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0))
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_eq(shooter.health.hp, shooter.health.max_hp, "tireur épargné")
	assert_eq(ally.health.hp, ally.health.max_hp, "allié traversé sans dégât")
	assert_eq(m.health.hp, 95.0, "le caillou atteint le monstre derrière")


func test_monster_projectile_hurts_player() -> void:
	var pl := _player(8, Vector3.ZERO)
	await wait_physics_frames(2)
	var p := _shoot(PEBBLE, Vector3(-4.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0), {"peer": 0})
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_eq(pl.health.hp, 95.0, "source_peer 0 : le joueur est touché")


func test_explosion_spares_players_monster_blast_hurts_them() -> void:
	var direct := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	var pl := _player(8, Vector3(0.0, 0.0, 2.0))
	await wait_physics_frames(2)
	var p1 := _shoot(FIREBALL, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0),
		{"damage": 20.0, "explosion_radius": 4.0, "explosion_damage": 8.0})
	assert_true(await _wait_gone(p1), "boule de feu disparue")
	assert_eq(direct.health.hp, 80.0)
	assert_eq(pl.health.hp, pl.health.max_hp, "explosion d'un joueur : joueur voisin épargné")
	var p2 := _shoot(FIREBALL, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0),
		{"damage": 20.0, "explosion_radius": 4.0, "explosion_damage": 8.0, "peer": 0})
	assert_true(await _wait_gone(p2), "boule de feu disparue")
	assert_eq(pl.health.hp, pl.health.max_hp - 8.0, "explosion de monstre : joueur voisin touché")


func test_boulder_spares_caster_and_allies() -> void:
	_floor()
	var caster := _player(7, Vector3.ZERO)
	var ally := _player(8, Vector3(1.0, 0.0, 0.0))
	var m := _monster(Vector3(0.0, 0.0, 1.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	b.net_setup(_hazard_params({"delay_s": 0.0, "damage": 40.0, "tags": [&"projectile"], "peer": 7, "card": &"carte_essai"}))
	b.position = Vector3(0.0, 6.0, 0.5)     # tombe sur le corps du monstre, lanceur et allié dans le rayon
	add_child(b)
	assert_true(await _wait_until(func() -> bool: return m.health.hp < m.health.max_hp), "impact")
	assert_true(b.position.y < 2.0, "tombé")
	assert_eq(caster.health.hp, caster.health.max_hp, "le lanceur ne prend pas son propre rocher")
	assert_eq(ally.health.hp, ally.health.max_hp, "allié épargné")
	assert_eq(m.health.hp, 60.0, "le monstre voisin prend le coup")


func test_monster_boulder_hurts_player() -> void:
	var pl := _player(8, Vector3.ZERO)
	await wait_physics_frames(2)
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	b.net_setup(_hazard_params({"delay_s": 0.0, "damage": 40.0, "tags": [&"projectile"], "peer": 0, "card": &"carte_essai"}))
	b.position = Vector3(0.0, 6.0, 0.0)
	add_child(b)
	assert_true(await _wait_until(func() -> bool: return pl.health.hp < pl.health.max_hp), "impact")
	assert_eq(pl.health.hp, pl.health.max_hp - 40.0, "source_peer 0 : le joueur est touché")


# --- Mêlée ----------------------------------------------------------------------------------------

func _melee_setup(weapon: bool = true) -> Array:
	var pl := _Pl.new()
	var ph := Health.new()
	ph.name = "Health"
	pl.add_child(ph)
	pl.health = ph
	var eq := _Equip.new()
	if weapon:
		var card := CardDef.new()
		card.id = &"epee_essai"
		card.tags = [&"sword"]
		var w := WeaponDef.new()
		w.damage = 10.0
		w.reach_m = 2.2
		w.swing_s = 0.3
		card.weapon = w
		eq.card = card
	pl.add_child(eq)
	pl.equipment = eq
	var melee := MeleeAttack.new()
	melee.name = "MeleeAttack"
	pl.add_child(melee)
	add_child(pl)
	return [pl, melee]


func test_melee_hits_body_with_tags_and_swing_rate() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	var infos: Array = []
	m.health.damaged.connect(func(i: DamageInfo, a: float) -> void: infos.append([i, a]))
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"ok")
	assert_eq(infos.size(), 1)
	var info := infos[0][0] as DamageInfo
	assert_eq(infos[0][1], 10.0)
	assert_true(info.tags.has(&"melee") and info.tags.has(&"sword"))
	assert_eq(info.source_card, &"epee_essai")
	assert_eq(info.source_peer, 1)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"cooldown", "cadence swing_s")
	await _wait_swing(melee)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"ok")
	assert_eq(infos.size(), 2)


func test_melee_via_rpc_request() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	melee.request_attack(Vector3.RIGHT)
	await wait_frames(2)
	assert_eq(m.health.hp, 90.0)


func test_melee_refused_without_weapon() -> void:
	var s := _melee_setup(false)
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"no_weapon")
	assert_eq(m.health.hp, 100.0)


func test_melee_request_without_weapon_shows_message_and_no_gesture() -> void:
	var s := _melee_setup(false)
	var pl := s[0] as _Pl
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	var texts: Array = []
	var on_toast := func(t: String) -> void: texts.append(t)
	Events.toast.connect(on_toast)
	melee.request_attack(Vector3.RIGHT)
	await wait_frames(2)
	Events.toast.disconnect(on_toast)
	assert_eq(texts, ["Aucune arme équipée"], "message affiché")
	assert_eq(pl.played.size(), 0, "aucune animation sans arme")
	assert_eq(m.health.hp, 100.0)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"no_weapon", "le serveur refuse toujours")


func test_melee_request_trusts_replicated_weapon_over_stale_local_copy() -> void:
	var pl := _Pl.new()
	var ph := Health.new()
	ph.name = "Health"
	pl.add_child(ph)
	pl.health = ph
	var eq := _EquipStale.new()
	pl.add_child(eq)
	pl.equipment = eq
	var melee := MeleeAttack.new()
	melee.name = "MeleeAttack"
	pl.add_child(melee)
	add_child(pl)
	var texts: Array = []
	var on_toast := func(t: String) -> void: texts.append(t)
	Events.toast.connect(on_toast)
	melee.request_attack(Vector3.RIGHT)
	await wait_frames(2)
	Events.toast.disconnect(on_toast)
	assert_eq(texts.size(), 0, "pas de faux « Aucune arme » : weapon_card_id répliqué fait foi")
	assert_eq(pl.played.size(), 1, "le geste est joué")


func test_melee_request_with_weapon_plays_gesture_without_message() -> void:
	var s := _melee_setup()
	var pl := s[0] as _Pl
	var melee := s[1] as MeleeAttack
	var texts: Array = []
	var on_toast := func(t: String) -> void: texts.append(t)
	Events.toast.connect(on_toast)
	melee.request_attack(Vector3.RIGHT)
	await wait_frames(2)
	Events.toast.disconnect(on_toast)
	assert_eq(texts.size(), 0)
	assert_eq(pl.played, [&"attack"])


func test_melee_refused_for_wrong_sender_and_dead() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	assert_eq(melee.server_attack(9, Vector3.RIGHT, 0), &"not_owner")
	((s[0] as _Pl).health as Health).apply_damage(_info(1000.0, []))
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"dead")


func test_melee_on_eye_does_zero_and_locked_hits_body() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(1.8, 0.0, 0.0), _cyclops_rules())
	m.net_id = 21
	melee.entity_resolver = func(id: int) -> Node: return m if id == 21 else null
	await wait_physics_frames(2)
	var zones: Array = []
	m.health.damaged.connect(func(i: DamageInfo, a: float) -> void: zones.append([i.zone, a]))
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"ok")
	assert_eq(zones[0], [&"eye", 0.0], "mêlée sur l'œil : 0")
	await _wait_swing(melee)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 21), &"ok")
	assert_eq(zones[1], [&"body", 0.0], "mêlée verrouillée : corps")
	assert_false(m.health.is_dead())


func test_melee_skips_ally_player_and_reaches_monster() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var ally := _player(8, Vector3(1.0, 0.0, 0.0))     # plus proche que le monstre, dans le cône
	var m := _monster(Vector3(1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"ok")
	assert_eq(ally.health.hp, ally.health.max_hp, "allié épargné")
	assert_eq(m.health.hp, 90.0, "le coup passe au monstre")
	await _wait_swing(melee)
	m.position = Vector3(30.0, 0.0, 0.0)
	await wait_physics_frames(2)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"miss", "seul un allié devant : rien n'est touché")
	assert_eq(ally.health.hp, ally.health.max_hp)


func test_melee_locked_out_of_reach_falls_back_to_sweep_miss() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(15.0, 0.0, 0.0), [] as Array[DamageRule], false)
	m.net_id = 22
	melee.entity_resolver = func(id: int) -> Node: return m if id == 22 else null
	await wait_physics_frames(2)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 22), &"miss")
	assert_eq(m.health.hp, 100.0)


func test_melee_bad_dir_zero_nan_inf_refused() -> void:
	# R1 H1 : NaN/INF passaient le test de longueur (coup validé, cadence armée, normalized() non fini).
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(-1.8, 0.0, 0.0), [] as Array[DamageRule], false)    # DERRIÈRE le joueur (visée +X)
	await wait_physics_frames(2)
	assert_eq(melee.server_attack(1, Vector3.ZERO, 0), &"bad_dir", "direction nulle")
	assert_eq(melee.server_attack(1, Vector3(NAN, 0.0, 0.0), 0), &"bad_dir", "direction NaN")
	assert_eq(melee.server_attack(1, Vector3(1.0, NAN, 0.0), 0), &"bad_dir", "composante NaN")
	assert_eq(melee.server_attack(1, Vector3(INF, 0.0, 0.0), 0), &"bad_dir", "direction INF")
	assert_eq(melee.server_attack(1, Vector3(-INF, 0.0, 1.0), 0), &"bad_dir", "direction -INF")
	assert_eq(m.health.hp, 100.0, "aucun coup à 360° : le monstre derrière est intact")
	assert_eq(melee.server_attack(1, Vector3.LEFT, 0), &"ok", "un refus ne consomme pas la cadence")
	assert_eq(m.health.hp, 90.0)


func test_melee_non_finite_eye_refused() -> void:
	var s := _melee_setup()
	var pl := s[0] as _Pl
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	pl.eye_override = Vector3(NAN, 1.0, 0.0)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"bad_dir", "œil NaN")
	pl.eye_override = Vector3(0.0, INF, 0.0)
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 0), &"bad_dir", "œil INF")
	assert_eq(m.health.hp, 100.0)


func test_melee_request_with_nan_dir_hits_nothing() -> void:
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var m := _monster(Vector3(-1.8, 0.0, 0.0), [] as Array[DamageRule], false)
	await wait_physics_frames(2)
	melee.request_attack(Vector3(NAN, NAN, NAN))
	await wait_frames(2)
	assert_eq(m.health.hp, 100.0, "demande RPC NaN refusée (bad_dir journalisé)")
	assert_eq(melee.server_attack(1, Vector3.LEFT, 0), &"ok", "la demande refusée n'a pas armé la cadence")


# --- Cible verrouillée (CombatRules.resolve_locked) -------------------------------------------------

func _duck(pos: Vector3) -> _Duck:
	var d := _Duck.new()
	var h := Health.new()
	h.name = "Health"
	d.add_child(h)
	d.health = h
	d.position = pos
	add_child(d)
	_hurtbox(d, "Body", &"body", Vector3(0.0, 1.0, 0.0), 0.5)
	return d


func test_resolve_locked_rules() -> void:
	var duck := _duck(Vector3(3.0, 0.0, 0.0))
	var mon := _monster(Vector3(-3.0, 0.0, 0.0), [] as Array[DamageRule], false)
	var dead := _duck(Vector3(0.0, 0.0, 3.0))
	dead.health.apply_damage(_info(1000.0, []))
	var outside := _Duck.new()                       # jamais ajouté à l'arbre
	var bare := Node3D.new()                         # pas de get_aim_point
	add_child(bare)
	var freed := _Duck.new()
	freed.free()
	var map := {1: duck, 2: mon, 3: dead, 4: outside, 5: bare, 6: freed}
	var r := func(id: int) -> Variant: return map.get(id)
	assert_eq(CombatRules.resolve_locked(1, r), duck, "entité duck typing (pas un Monster)")
	assert_eq(CombatRules.resolve_locked(2, r), mon, "monstre")
	assert_null(CombatRules.resolve_locked(0, r), "0 = aucune cible")
	assert_null(CombatRules.resolve_locked(-2, r), "net_id négatif")
	assert_null(CombatRules.resolve_locked(99, r), "inconnu")
	assert_null(CombatRules.resolve_locked(3, r), "morte")
	assert_null(CombatRules.resolve_locked(4, r), "hors de l'arbre")
	assert_null(CombatRules.resolve_locked(5, r), "sans get_aim_point")
	assert_null(CombatRules.resolve_locked(6, r), "libérée")
	outside.free()


func test_melee_locked_duck_target_behind_hits_body() -> void:
	# Un seul résolveur : la mêlée accepte toute cible duck typing (plus seulement Monster) et la touche au corps.
	var s := _melee_setup()
	var melee := s[1] as MeleeAttack
	var d := _duck(Vector3(-1.8, 0.0, 0.0))           # derrière : le balayage +X ne la trouverait pas
	melee.entity_resolver = func(id: int) -> Node: return d if id == 31 else null
	await wait_physics_frames(2)
	var zones: Array = []
	d.health.damaged.connect(func(i: DamageInfo, a: float) -> void: zones.append([i.zone, a]))
	assert_eq(melee.server_attack(1, Vector3.RIGHT, 31), &"ok")
	assert_eq(zones, [[&"body", 10.0]], "cible verrouillée touchée au corps")


func test_projectile_locked_ignores_other_cyclops_eye() -> void:
	# R1 M4 : un tir verrouillé sur A ne tue pas l'œil d'un AUTRE cyclope (B) sur sa trajectoire.
	var a := _monster(Vector3.ZERO, _cyclops_rules())
	var b := _monster(Vector3(-3.0, 0.0, 0.0), _cyclops_rules())     # œil de B en (-3,7 ; 1 ; 0), sur la ligne
	await wait_physics_frames(2)
	var b_hits: Array = []
	b.health.damaged.connect(func(i: DamageInfo, x: float) -> void: b_hits.append([i.zone, x]))
	var p := _shoot(PEBBLE, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0), {"target_net_id": 11})
	p.entity_resolver = func(id: int) -> Node: return a if id == 11 else null
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_false(b.health.is_dead(), "œil de B ignoré")
	assert_eq(b_hits, [[&"body", 0.0]], "B arrête le tir au corps")
	assert_eq(a.health.hp, 100.0)


func test_projectile_locked_keeps_flag_when_target_dies() -> void:
	# Cible morte en vol : le tir reste verrouillé (corps seulement), il ne devient pas un tir libre qui tue un œil.
	var a := _monster(Vector3.ZERO, [] as Array[DamageRule], false)
	var b := _monster(Vector3(-3.0, 0.0, 0.0), _cyclops_rules())
	await wait_physics_frames(2)
	var b_hits: Array = []
	b.health.damaged.connect(func(i: DamageInfo, x: float) -> void: b_hits.append([i.zone, x]))
	var p := _shoot(PEBBLE, Vector3(-6.0, 1.0, 0.0), Vector3(30.0, 0.0, 0.0), {"target_net_id": 12})
	p.entity_resolver = func(id: int) -> Node: return a if id == 12 else null
	a.health.apply_damage(_info(1000.0, []))
	assert_true(a.health.is_dead())
	assert_true(await _wait_gone(p), "projectile disparu")
	assert_false(b.health.is_dead(), "tir encore verrouillé : œil ignoré")
	assert_eq(b_hits, [[&"body", 0.0]])


# --- Contrats ajoutés en T20 ------------------------------------------------------------------------

func test_falling_hazard_get_impact_radius() -> void:
	var b := (load(BOULDER) as PackedScene).instantiate() as FallingHazard
	assert_eq(b.get_impact_radius(), 0.0, "avant net_setup")
	b.net_setup(_hazard_params({"delay_s": 0.0, "damage": 1.0, "tags": [], "peer": 0, "card": &"carte_essai",
		"impact_radius": 2.5}))
	assert_eq(b.get_impact_radius(), 2.5, "rayon de la carte")
	b.free()


func test_health_follows_owner_equipment_property() -> void:
	# R1 B4 : Health suit la propriété publique equipment du joueur, pas un nœud nommé « Equipment ».
	var pl := _Pl.new()
	pl.stats = {"max_hp": 200.0}
	var eq := _Equip.new()
	eq.name = "Gear"
	pl.add_child(eq)
	pl.equipment = eq
	var h := Health.new()
	h.name = "Health"
	pl.add_child(h)
	add_child(pl)
	await wait_frames(2)
	assert_eq(h.max_hp, 200.0)
	pl.stats["max_hp"] = 300.0
	eq.changed.emit()
	assert_eq(h.max_hp, 300.0, "changement d'équipement → PV max recalculés")


func _gone(n: Variant) -> bool:
	return not is_instance_valid(n) or n.is_queued_for_deletion()
