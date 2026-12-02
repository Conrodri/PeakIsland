# Rôle : porte G1 — scénario d'acceptation en solo, de bout en bout, avec les systèmes réels : main.tscn (menu
# puis HUD), Net.start_solo() sur le vrai monde (island.tres), entrées injectées par Input.parse_input_event.
# Le joueur apparaît au sol à Blémont avec ses cartes de départ en favoris, ouvre le livre au clic droit, lance un
# caillou par la touche 1 puis au clic gauche, cible un monstre d'essai avec Tab (et le touche), change une touche
# dans les Options ouvertes depuis le menu pause (Échap).
# Exécution : tests (pair hors-ligne → session solo, pair 1 = serveur et joueur local).
extends TestCase

const PROFILE := "user://test_g1_profile.cfg"
const SETTINGS := "user://test_g1_settings.cfg"
const MAIN_SCENE := "res://main.tscn"
const DUMMY := "res://tests/integration/dummy_monster.tscn"
const GROUND_TIMEOUT_FRAMES := 900

const WINDOW_SIZE := Vector2i(1280, 720)       # headless : fenêtre de 64 × 64 par défaut, trop petite pour cliquer

var _old_settings: String
var _old_window_size: Vector2i
var _main: Node


func before_each() -> void:
	_old_window_size = get_tree().root.size
	get_tree().root.size = WINDOW_SIZE
	use_temp_profile(PROFILE)
	_old_settings = Settings.settings_path
	Settings.settings_path = SETTINGS
	Settings.reset_defaults()


func after_each() -> void:
	if Net.is_active():
		Net.leave()
	Settings.reset_defaults()
	Settings.settings_path = _old_settings
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	get_tree().root.size = _old_window_size
	await wait_frames(2)


# --- Entrées --------------------------------------------------------------------------------------

func _center() -> Vector2:
	return get_viewport().get_visible_rect().size * 0.5


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var k := InputEventKey.new()
		k.physical_keycode = code
		k.keycode = code
		k.pressed = pressed
		Input.parse_input_event(k)
		await wait_frames(2)


func _click(button: MouseButton, at: Vector2 = Vector2(-1, -1)) -> void:
	var pos := _center() if at.x < 0.0 else at
	for pressed: bool in [true, false]:
		var m := InputEventMouseButton.new()
		m.button_index = button
		m.pressed = pressed
		m.position = pos
		m.global_position = pos
		Input.parse_input_event(m)
		await wait_frames(2)


func _projectiles() -> Array[Projectile]:
	var out: Array[Projectile] = []
	for n: Node in Game.get_world().get_node("Entities").get_children():
		if n is Projectile:
			out.append(n as Projectile)
	return out


# --- Scénario -------------------------------------------------------------------------------------

func test_solo_acceptance_scenario() -> void:
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await wait_frames(1)
	assert_eq(Net.start_solo(), OK, "session solo")
	await wait_frames(2)
	var player := Game.get_local_player()
	assert_not_null(player, "joueur local apparu")
	if player == null:
		return
	var world := Game.get_world()
	var hud := _main.get_node_or_null("HUD")
	assert_not_null(hud, "main.gd a remplacé le menu par le HUD")
	if hud == null:
		return

	# 1. Apparition au sol, sur le terrain, à Blémont.
	var frames := 0
	while not (world.is_loaded_at(player.global_position) and player.is_on_floor()) and frames < GROUND_TIMEOUT_FRAMES:
		await wait_physics_frames(1)
		frames += 1
	assert_true(player.is_on_floor(), "au sol après %d images" % frames)
	var site := Db.world().find_site(Db.world().spawn_site)
	var pos := player.global_position
	assert_true(Vector2(pos.x, pos.z).distance_to(site.position) < 1.0, "apparu au centre de Blémont : %s" % pos)
	assert_true(absf(pos.y - world.height_at(pos.x, pos.z)) < 0.3, "pieds sur le terrain : y %f, sol %f" % [pos.y, world.height_at(pos.x, pos.z)])
	assert_eq(world.site_at(pos), &"blemont")
	assert_eq(player.last_town, &"blemont")

	# 2. Cartes de départ, utilisables en favoris dans l'ordre (le Jenny, matériau, n'y va pas).
	var book := player.book
	assert_eq([book.count_of(&"caillou"), book.count_of(&"rocher"), book.count_of(&"jenny")], [10, 3, 20])
	assert_eq(book.get_favorites().slice(0, 3), [&"caillou", &"rocher", &""] as Array[StringName], "favoris de départ")

	# 3. Clic droit : le livre s'ouvre et lévite.
	await _click(MOUSE_BUTTON_RIGHT)
	assert_true(book.is_open, "clic droit → livre ouvert")
	var visual := player.get_node("BookAnchor/BookVisual") as Node3D
	assert_true(await wait_until(func() -> bool: return visual.visible, 3.0), "BookVisual visible")

	# 4. Touche 1 : un caillou part (projectile réel, une carte consommée).
	await _key(KEY_1)
	await wait_physics_frames(2)
	assert_eq(book.count_of(&"caillou"), 9, "touche 1 → caillou lancé")
	assert_true(_projectiles().size() >= 1, "projectile en vol")

	# 5. Clic gauche (après la recharge de 0,6 s) : relance la carte sélectionnée.
	assert_true(await wait_until(func() -> bool: return book._cooldown_remaining(&"caillou") <= 0.0, 3.0), "caillou rechargé")
	await _click(MOUSE_BUTTON_LEFT)
	await wait_physics_frames(2)
	assert_eq(book.count_of(&"caillou"), 8, "clic gauche → caillou relancé")

	# 6. Tab : cible le monstre d'essai devant le joueur ; cadre de cible affiché.
	var spot := world.snap_to_ground(pos + Vector3(0.0, 0.0, -10.0))
	var monster := Game.spawn_entity(DUMMY, Transform3D(Basis(), spot), {"monster_id": &"loup"}) as Monster
	assert_not_null(monster, "monstre d'essai créé par Game.spawn_entity")
	if monster == null:
		return
	await wait_frames(2)
	await _key(KEY_TAB)
	assert_not_null(player.target_selector.get_target(), "Tab → un monstre ciblé")
	# Le pantin du tutoriel de Blémont, plus proche, passe avant (tri par distance) : Tab fait défiler jusqu'au monstre.
	var tabs := 1
	while player.target_selector.get_target() != monster and tabs < 4:
		await _key(KEY_TAB)
		tabs += 1
	assert_eq(player.target_selector.get_target(), monster, "Tab → monstre ciblé (%d appui(s))" % tabs)
	var frame := hud.get_node("TargetFrame") as Control
	assert_true(frame.visible, "cadre de cible visible")

	# 7. Caillou en visée libre (§11.1) : la sélection ne guide pas le tir ; réticule posé sur le monstre ciblé → touché.
	assert_true(await wait_until(func() -> bool: return book._cooldown_remaining(&"caillou") <= 0.0, 3.0), "caillou rechargé")
	for i in 6:
		var d := (monster.get_aim_point() - (player.get_aim()["origin"] as Vector3)).normalized()
		player.camera_rig.yaw = atan2(-d.x, -d.z)
		player.camera_rig.pitch = asin(clampf(d.y, -1.0, 1.0))
		await wait_physics_frames(1)
	await _key(KEY_1)
	var hp_before := monster.health.max_hp
	await wait_until(func() -> bool: return monster.health.hp < hp_before, 3.0)
	assert_true(monster.health.hp < hp_before, "caillou au réticule → monstre blessé (%f / %f)" % [monster.health.hp, hp_before])
	assert_eq(book.count_of(&"caillou"), 7)

	# 8. Échap : cible abandonnée, puis livre fermé, puis menu pause ; ses Options (onglet Touches) changent la
	# touche « Interagir ».
	await _key(KEY_ESCAPE)
	assert_null(player.target_selector.get_target(), "Échap (1) → cible abandonnée")
	assert_true(book.is_open, "le livre reste ouvert")
	await _key(KEY_ESCAPE)
	assert_false(book.is_open, "Échap (2) → livre fermé")
	await _key(KEY_ESCAPE)
	var pause := hud.get_node("PauseMenu") as Control
	assert_true(pause.visible, "Échap (3) → menu pause")
	assert_true(Events.is_ui_blocking(), "pause : curseur libre")
	assert_true(player.camera_rig._ui_blocking and player._ui_blocking, "caméra et déplacement coupés")
	await wait_frames(2)
	var options_button := pause.find_child("OptionsButton", true, false) as Button
	await _click(MOUSE_BUTTON_LEFT, options_button.get_global_rect().get_center())
	var options := hud.get_node("OptionsMenu") as Control
	assert_true(options.visible, "pause → Options")
	var option_tabs := options.find_child("Tabs", true, false) as TabContainer
	option_tabs.current_tab = option_tabs.get_tab_count() - 1   # onglet Touches
	var row := options.get("_rows")[&"interact"] as Button
	await wait_frames(2)
	var scroll: Node = row.get_parent()
	while not (scroll is ScrollContainer):
		scroll = scroll.get_parent()
	(scroll as ScrollContainer).ensure_control_visible(row)
	await wait_frames(2)
	await _click(MOUSE_BUTTON_LEFT, row.get_global_rect().get_center())
	assert_eq(options.get("_listening"), &"interact", "clic sur la ligne Interagir → écoute")
	await _key(KEY_F)
	assert_eq(Settings.get_binding_text(&"interact"), "F", "Interagir → F")
	var has_f := false
	for ev: InputEvent in InputMap.action_get_events(&"interact"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_F:
			has_f = true
	assert_true(has_f, "InputMap mis à jour")
	await _key(KEY_ESCAPE)
	assert_false(options.visible, "Échap → Options fermées")
	assert_true(pause.visible, "retour au menu pause")
	assert_true(Events.is_ui_blocking(), "curseur toujours libre")
	await _key(KEY_ESCAPE)
	assert_false(pause.visible, "Échap → pause fermée")
	assert_false(Events.is_ui_blocking(), "curseur recapturé")
	assert_false(player._ui_blocking, "déplacement rendu")


## Réapparition ou téléportation vers une ville dont le terrain n'est pas chargé : le joueur attend le terrain
## au lieu de tomber dessous (Player._move_local), puis se pose au sol.
func test_teleport_to_unloaded_town_lands_on_ground() -> void:
	assert_eq(Net.start_solo(), OK)
	var player := Game.get_local_player()
	var world := Game.get_world()
	var frames := 0
	while not player.is_on_floor() and frames < GROUND_TIMEOUT_FRAMES:
		await wait_physics_frames(1)
		frames += 1
	var dest := world.get_respawn_position(&"port_goujon", &"cemetery")
	assert_false(world.is_loaded_at(dest), "Port-Goujon (600 m) pas encore chargé")
	player.teleport(dest)
	frames = 0
	while not (world.is_loaded_at(player.global_position) and player.is_on_floor()) and frames < GROUND_TIMEOUT_FRAMES:
		await wait_physics_frames(1)
		frames += 1
	await wait_physics_frames(30)
	var p := player.global_position
	assert_true(player.is_on_floor(), "posé au sol après %d images" % frames)
	assert_true(absf(p.y - world.height_at(p.x, p.z)) < 0.3, "pas sous le terrain : y %f, sol %f" % [p.y, world.height_at(p.x, p.z)])
	assert_true(Vector2(p.x, p.z).distance_to(Vector2(dest.x, dest.z)) < 0.5, "sur place")
