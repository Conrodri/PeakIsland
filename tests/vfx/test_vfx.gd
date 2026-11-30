# Rôle : tests des effets visuels des projectiles et des sorts (T22) — ProjectileFx, HazardFx, OneShotFx, scènes, cartes.
# Exécution : lanceur de tests headless. L'affichage est simulé par Vfx.force_display (remis à false après chaque test).
extends TestCase

const PROJECTILES: Dictionary = {
	"pebble": "res://systems/combat/projectiles/pebble.tscn",
	"fireball": "res://systems/combat/projectiles/fireball.tscn",
	"net": "res://systems/combat/projectiles/net.tscn",
	"sling_stone": "res://systems/combat/projectiles/sling_stone.tscn",
}
const BOULDER := "res://systems/combat/projectiles/boulder.tscn"
const SHARED: Array[String] = ["cast_flash", "impact_puff", "impact_spark", "explosion", "ground_marker", "shock_ring",
	"landing_impact", "net_close"]


func after_each() -> void:
	Vfx.force_display = false
	for fx: OneShotFx in _fx_nodes():
		fx.free()


## Effets ponctuels posés sous le monde (racine de la scène courante).
func _fx_nodes() -> Array[OneShotFx]:
	var out: Array[OneShotFx] = []
	for c: Node in Vfx.world_root(get_tree()).get_children():
		if c is OneShotFx:
			out.append(c as OneShotFx)
	return out


func _fx_of(scene_name: String) -> OneShotFx:
	for fx: OneShotFx in _fx_nodes():
		if fx.scene_file_path.ends_with("/%s.tscn" % scene_name):
			return fx
	return null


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


func _projectile(scene: String, pos: Vector3, params: Dictionary = {}) -> Node3D:
	var p := (load(scene) as PackedScene).instantiate() as Node3D
	var all := {"velocity": Vector3.ZERO, "gravity": 0.0, "damage": 1.0, "peer": 7, "card": &"carte_essai", "life_s": 30.0}
	all.merge(params, true)
	p.call(&"net_setup", all)
	p.position = pos
	add_child(p)
	return p


func _hazard(pos: Vector3, extra: Dictionary = {}) -> Node3D:
	var b := (load(BOULDER) as PackedScene).instantiate() as Node3D
	var params := {"delay_s": 0.2, "damage": 1.0, "gravity": 25.0, "impact_radius": 1.5, "linger_s": 5.0,
		"tags": [], "peer": 0, "card": &"carte_essai"}
	params.merge(extra, true)
	b.call(&"net_setup", params)
	b.position = pos
	add_child(b)
	return b


# --- Scènes ---------------------------------------------------------------------------------------

func test_each_projectile_scene_has_fx_node_and_loads() -> void:
	for key: String in PROJECTILES:
		var packed := load(PROJECTILES[key]) as PackedScene
		assert_not_null(packed, "chargement %s" % key)
		var root := packed.instantiate() as Node3D
		assert_true(root.get_script() == load("res://systems/combat/projectiles/projectile.gd"), "script Projectile : %s" % key)
		assert_true(root.get_node_or_null("Fx") is ProjectileFx, "nœud Fx (ProjectileFx) : %s" % key)
		assert_not_null(root.get_node_or_null("Visual"), "nœud Visual : %s" % key)
		assert_not_null(root.get_node_or_null("Sync"), "synchronisation : %s" % key)
		root.free()
	var boulder := (load(BOULDER) as PackedScene).instantiate() as Node3D
	assert_true(boulder.get_node_or_null("Fx") is HazardFx, "rocher : nœud Fx (HazardFx)")
	boulder.free()


func test_shared_effect_scenes_load_and_are_one_shot() -> void:
	for key: String in SHARED:
		var packed := load("res://systems/vfx/%s.tscn" % key) as PackedScene
		assert_not_null(packed, "chargement %s" % key)
		var root := packed.instantiate()
		assert_true(root is OneShotFx, "racine OneShotFx : %s" % key)
		root.free()


func test_net_and_sling_scenes_use_same_sync_as_pebble() -> void:
	var ref := (load(PROJECTILES["pebble"]) as PackedScene).instantiate() as Node3D
	var ref_cfg := (ref.get_node("Sync") as MultiplayerSynchronizer).replication_config
	for key: String in ["net", "sling_stone"]:
		var root := (load(PROJECTILES[key]) as PackedScene).instantiate() as Node3D
		var cfg := (root.get_node("Sync") as MultiplayerSynchronizer).replication_config
		assert_eq(cfg.get_properties(), ref_cfg.get_properties(), "mêmes propriétés synchronisées : %s" % key)
		assert_eq(cfg.property_get_spawn(NodePath(".:position")), true, "position à l'apparition : %s" % key)
		root.free()
	ref.free()


# --- Cartes ---------------------------------------------------------------------------------------

func test_fireball_impact_radius_matches_card() -> void:
	var card := load("res://data/cards/boule_de_feu.tres") as CardDef
	var effect := card.effects[0] as SpawnProjectileEffect
	var root := (load(PROJECTILES["fireball"]) as PackedScene).instantiate() as Node3D
	var fx := root.get_node("Fx") as ProjectileFx
	assert_true(effect.scene_path.ends_with("/fireball.tscn"), "la carte lance fireball.tscn")
	assert_eq(fx.impact_radius, effect.explosion_radius, "rayon visuel = rayon de la carte")
	assert_eq(fx.impact_radius, 2.0, "2 m")
	root.free()


func test_net_card_points_to_net_scene() -> void:
	var card := load("res://data/cards/filet.tres") as CardDef
	var effect := card.effects[0] as SpawnProjectileEffect
	assert_eq(effect.scene_path, "res://systems/combat/projectiles/net.tscn")
	assert_true(load(effect.scene_path) is PackedScene, "la scène se charge")
	assert_eq(effect.damage, 0.0, "valeurs de la carte inchangées")
	assert_eq(effect.speed, 28.0)


func test_sling_card_has_own_stone_and_held_visual() -> void:
	var card := load("res://data/cards/fronde.tres") as CardDef
	var effect := card.effects[0] as SpawnProjectileEffect
	assert_eq(effect.scene_path, "res://systems/combat/projectiles/sling_stone.tscn")
	var proj := (load(effect.scene_path) as PackedScene).instantiate() as Node3D
	var visual := proj.get_node("Visual") as Node3D
	assert_eq(visual.scene_file_path, "res://visuals/items/sling_stone.tscn", "visuel propre")
	assert_true(visual.scene_file_path != "res://visuals/items/pebble.tscn", "pas le visuel du caillou")
	proj.free()
	assert_not_null(card.held_visual, "held_visual renseigné")
	assert_eq(card.held_visual.resource_path, "res://visuals/items/sling.tscn")
	var held := card.held_visual.instantiate() as Node3D
	assert_not_null(held, "le modèle se charge")
	held.free()
	assert_eq(effect.speed, 28.0, "vitesse inchangée")
	assert_eq(effect.damage, 4.0, "dégâts inchangés")
	assert_eq(effect.gravity, 9.8, "gravité inchangée")


# --- Sans affichage -------------------------------------------------------------------------------

func test_headless_creates_nothing() -> void:
	assert_false(Vfx.force_display)
	var before := get_children().size()
	var p := _projectile(PROJECTILES["fireball"], Vector3(1, 2, 3))
	assert_eq(p.get_node("Fx").get_child_count(), 0, "pas de particules ni de lumière")
	p.free()
	await wait_frames(2)
	assert_eq(_fx_nodes().size(), 0, "aucun effet posé")
	assert_eq(get_children().size(), before, "aucun nœud laissé")


# --- Projectiles ----------------------------------------------------------------------------------

func test_pebble_cast_then_impact_at_last_position_then_self_frees() -> void:
	Vfx.force_display = true
	var p := _projectile(PROJECTILES["pebble"], Vector3(1, 2, 3))
	await wait_frames(2)
	assert_not_null(_fx_of("cast_flash"), "éclat au départ")
	assert_null(_fx_of("impact_puff"), "pas d'impact avant la fin")
	p.position = Vector3(4, 1, -2)
	p.free()
	await wait_frames(2)
	var puff := _fx_of("impact_puff")
	assert_not_null(puff, "bouffée à l'impact")
	if puff != null:
		assert_true(puff.global_position.is_equal_approx(Vector3(4, 1, -2)), "à la dernière position : %s" % puff.global_position)
		assert_eq(puff.get_parent(), Vfx.world_root(get_tree()), "posée sous le monde, pas sous le projectile")
	await wait_seconds(1.1)
	assert_eq(_fx_nodes().size(), 0, "les effets se sont libérés seuls")


func test_pebble_spins_in_flight() -> void:
	Vfx.force_display = true
	var p := _projectile(PROJECTILES["pebble"], Vector3.ZERO)
	var visual := p.get_node("Visual") as Node3D
	await wait_frames(6)
	assert_true(visual.rotation.length() > 0.01, "le caillou tourne")
	p.free()


func test_fireball_trail_glow_and_explosion_size() -> void:
	Vfx.force_display = true
	var p := _projectile(PROJECTILES["fireball"], Vector3(0, 3, 0))
	await wait_frames(2)
	var fx := p.get_node("Fx") as Node3D
	var kinds: Array[String] = []
	for c: Node in fx.get_children():
		kinds.append(c.get_class())
	assert_true(kinds.has("MeshInstance3D"), "traînée (ruban)")
	assert_true(kinds.has("OmniLight3D"), "lueur")
	p.position = Vector3(0, 1, 0)
	p.free()
	await wait_frames(2)
	var boom := _fx_of("explosion")
	assert_not_null(boom, "explosion à l'impact")
	if boom != null:
		assert_eq(boom.radius, 2.0, "rayon demandé = 2 m")
		await wait_seconds(0.4)
		var biggest := 0.0
		for c: Node in boom.get_children():
			if c is MeshInstance3D:
				biggest = maxf(biggest, (c as MeshInstance3D).scale.x)
		assert_true(is_equal_approx(biggest, 2.0), "la sphère a gonflé jusqu'à 2 m : %.2f" % biggest)
	await wait_seconds(0.6)
	assert_eq(_fx_nodes().size(), 0, "explosion libérée")


func test_net_opens_in_flight_then_closes_on_impact() -> void:
	Vfx.force_display = true
	var p := _projectile(PROJECTILES["net"], Vector3(0, 2, 0))
	var visual := p.get_node("Visual") as Node3D
	assert_true(is_equal_approx(visual.scale.x, 0.2), "replié au départ")
	await wait_seconds(0.5)
	assert_true(is_equal_approx(visual.scale.x, 1.0), "ouvert en vol")
	p.free()
	await wait_frames(2)
	var closing := _fx_of("net_close")
	assert_not_null(closing, "filet qui se referme")
	if closing != null:
		await wait_seconds(0.4)
		var m := closing.get_child(0) as Node3D
		assert_true(m.scale.x < 0.5, "refermé : %.2f" % m.scale.x)


func test_sling_stone_trail_and_dry_spark() -> void:
	Vfx.force_display = true
	var p := _projectile(PROJECTILES["sling_stone"], Vector3(0, 2, 0))
	await wait_frames(2)
	var has_trail := false
	for c: Node in p.get_node("Fx").get_children():
		has_trail = has_trail or c is MeshInstance3D
	assert_true(has_trail, "traînée fine")
	assert_null(_fx_of("cast_flash"), "pas d'éclat de départ")
	p.free()
	await wait_frames(2)
	assert_not_null(_fx_of("impact_spark"), "éclat sec")
	assert_null(_fx_of("impact_puff"), "pas la bouffée de poussière du caillou")


# --- Rocher ---------------------------------------------------------------------------------------

func test_boulder_marker_on_ground_under_boulder_then_impact() -> void:
	Vfx.force_display = true
	_floor()
	await wait_physics_frames(2)
	var b := _hazard(Vector3(3, 4, 2))
	await wait_frames(3)
	var marker := _fx_of("ground_marker")
	assert_not_null(marker, "repère dès l'apparition")
	if marker != null:
		assert_true(is_equal_approx(marker.global_position.x, 3.0) and is_equal_approx(marker.global_position.z, 2.0),
			"à la verticale du rocher : %s" % marker.global_position)
		assert_true(absf(marker.global_position.y) < 0.1, "sur le sol : y = %.3f" % marker.global_position.y)
		assert_eq(marker.radius, 1.5, "rayon d'impact de la carte")
	var visual := b.get_node("Visual") as Node3D
	assert_true(visual.scale.x < 1.0, "le rocher se matérialise")
	await wait_seconds(1.5)
	assert_true(absf(b.position.y) < 0.05, "tombé : y = %.3f" % b.position.y)
	assert_true(is_equal_approx(visual.scale.x, 1.0), "matérialisé")
	assert_not_null(_fx_of("landing_impact"), "poussière et anneau à l'atterrissage")
	await wait_frames(2)
	assert_null(_fx_of("ground_marker"), "repère retiré à l'atterrissage")


func test_boulder_marker_takes_radius_from_get_impact_radius() -> void:
	Vfx.force_display = true
	_floor()
	await wait_physics_frames(2)
	var b := _hazard(Vector3(0, 4, 0), {"impact_radius": 3.25})
	await wait_frames(3)
	var marker := _fx_of("ground_marker")
	assert_eq((b as FallingHazard).get_impact_radius(), 3.25, "API publique du rocher")
	assert_not_null(marker, "repère présent")
	if marker != null:
		assert_eq(marker.radius, (b as FallingHazard).get_impact_radius(), "repère = rayon de get_impact_radius")


func test_boulder_marker_removed_when_boulder_disappears() -> void:
	Vfx.force_display = true
	_floor()
	await wait_physics_frames(2)
	var b := _hazard(Vector3(0, 6, 0), {"delay_s": 5.0})
	await wait_frames(3)
	assert_not_null(_fx_of("ground_marker"), "repère présent")
	b.free()
	await wait_frames(2)
	assert_null(_fx_of("ground_marker"), "repère retiré avec le rocher")
	assert_null(_fx_of("landing_impact"), "pas d'impact sans atterrissage")
