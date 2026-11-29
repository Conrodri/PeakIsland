# Rôle : tests de BookVisual — open_changed(true) rend le livre visible, false le masque après l'animation ;
# liaison automatique au Book du Player dans player.tscn — ARCHI §9.1.
# Exécution : lanceur de tests headless.
extends TestCase

const FakeBook := preload("res://tests/ui/fake_book.gd")

var _book: FakeBook


func before_each() -> void:
	_book = FakeBook.new()


func after_each() -> void:
	_book.free()


func _visual() -> BookVisual:
	var v := (load("res://systems/book/book_visual.tscn") as PackedScene).instantiate() as BookVisual
	add_child(v)
	v._bind(_book)
	return v


func test_open_shows_then_close_hides_after_animation() -> void:
	var v := _visual()
	assert_false(v.visible, "livre fermé : visuel masqué")
	_book.is_open = true
	assert_true(v.visible, "open_changed(true) : visible tout de suite")
	await wait_seconds(v.appear_s + 0.15)
	var pivot := v.get_node("Pivot") as Node3D
	assert_true(pivot.scale.is_equal_approx(Vector3.ONE), "matérialisé à l'échelle 1 après l'animation")
	assert_true(v.is_processing(), "lévitation active livre ouvert")
	_book.is_open = false
	assert_true(v.visible, "fermeture : encore visible pendant l'animation inverse")
	await wait_seconds(v.appear_s + 0.15)
	assert_false(v.visible, "masqué après l'animation de fermeture")
	assert_false(v.is_processing(), "plus de lévitation livre fermé")


func test_levitates_within_amplitude() -> void:
	var v := _visual()
	_book.is_open = true
	await wait_seconds(0.6)
	var y := (v.get_node("Pivot") as Node3D).position.y
	assert_true(absf(y) <= v.bob_amplitude_m + 0.001, "oscillation dans ±%.2f m (y = %.3f)" % [v.bob_amplitude_m, y])


func test_reopen_during_close_animation() -> void:
	var v := _visual()
	_book.is_open = true
	await wait_seconds(0.1)
	_book.is_open = false
	await wait_seconds(0.1)
	_book.is_open = true
	await wait_seconds(v.appear_s + 0.15)
	assert_true(v.visible, "rouvert pendant la fermeture : reste visible")


func test_binds_to_player_book() -> void:
	var p := (load("res://systems/player/player.tscn") as PackedScene).instantiate() as Player
	p.name = "1"
	add_child(p)
	await wait_frames(1)
	var v := p.get_node("BookAnchor/BookVisual") as BookVisual
	assert_false(v.visible, "livre du joueur fermé : masqué")
	p.book.is_open = true
	assert_true(v.visible, "Book.is_open du joueur → visuel visible")
