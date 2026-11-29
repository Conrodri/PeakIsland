# Rôle : porte G1 — blocage du curseur par source (Events.set_ui_blocking) : deux panneaux empilés, le premier
# fermé ne débloque pas ; les consommateurs (caméra, joueur) suivent l'agrégat.
# Exécution : tests (client = pair hors-ligne).
extends TestCase

var _seen: Array[bool] = []


func before_each() -> void:
	Events.ui_blocking_changed.connect(_on_blocking)


func after_each() -> void:
	Events.ui_blocking_changed.disconnect(_on_blocking)


func _on_blocking(b: bool) -> void:
	_seen.append(b)


func test_sources_are_counted_not_toggled() -> void:
	Events.set_ui_blocking(&"a", true)
	Events.set_ui_blocking(&"b", true)
	Events.set_ui_blocking(&"a", true)
	assert_eq(_seen, [true] as Array[bool], "un seul passage à vrai")
	Events.set_ui_blocking(&"a", false)
	assert_true(Events.is_ui_blocking(), "b bloque encore")
	assert_eq(_seen, [true] as Array[bool], "fermer a ne débloque pas")
	Events.set_ui_blocking(&"a", false)
	Events.set_ui_blocking(&"b", false)
	assert_false(Events.is_ui_blocking())
	assert_eq(_seen, [true, false] as Array[bool])


func test_empty_source_is_an_error() -> void:
	begin_expect_errors()
	Events.set_ui_blocking(&"", true)
	end_expect_errors(1)
	assert_false(Events.is_ui_blocking())


func test_stacked_panels_options_over_death_screen() -> void:
	var options: Control = (load("res://ui/options/options_menu.tscn") as PackedScene).instantiate()
	add_child(options)
	var death: Control = (load("res://ui/hud/death_screen.tscn") as PackedScene).instantiate()
	add_child(death)
	Events.death_screen_requested.emit({"tavern": "", "cemetery": "Blémont", "timeout_s": 15})
	Events.options_open_requested.emit()
	assert_true(options.call("is_open"))
	options.call("close")
	assert_true(Events.is_ui_blocking(), "l'écran de mort bloque toujours après la fermeture des Options")
	Events.death_screen_closed.emit()
	assert_false(Events.is_ui_blocking(), "plus aucun panneau")
	assert_eq(_seen, [true, false] as Array[bool])


func test_player_and_camera_follow_aggregate() -> void:
	var player := (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	player.name = "1"
	Events.set_ui_blocking(&"avant", true)
	add_child(player)
	await wait_frames(1)
	assert_true(player._ui_blocking, "joueur créé pendant un blocage : entrées coupées dès _ready")
	assert_true(player.camera_rig._ui_blocking, "caméra : curseur libre dès activate()")
	Events.set_ui_blocking(&"avant", false)
	assert_false(player._ui_blocking)
	assert_false(player.camera_rig._ui_blocking)
