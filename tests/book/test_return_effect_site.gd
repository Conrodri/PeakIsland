# Rôle : tests de ReturnEffect quand la taverne de Player.rest_site est introuvable (R2 S3, T20) : échec propre,
# joueur non déplacé, carte non consommée — ARCHI §5.1, §15 (World.NO_POSITION).
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur) ; Game.get_world remplacé par une doublure
# (CardServices.world_override).
extends "res://tests/book/book_test_base.gd"


## Monde dont aucun site n'est connu : get_respawn_position renvoie le résultat invalide explicite.
class SitelessWorld extends World:
	var calls: Array = []

	func get_respawn_position(site_id: StringName, kind: StringName) -> Vector3:
		calls.append([site_id, kind])
		return NO_POSITION


var _world: SitelessWorld


func before_each() -> void:
	super.before_each()
	_world = SitelessWorld.new()
	CardServices.world_override = func() -> World: return _world


func after_each() -> void:
	super.after_each()   # CardServices.reset() : plus de doublure de monde
	_world.free()


func test_unknown_tavern_fails_without_teleport() -> void:
	make_player()
	player.global_position = Vector3(4, 0, 4)
	player.rest_site = &"t20_ville_rasee"
	var fx := ReturnEffect.new()
	var ctx := EffectContext.new()
	ctx.user = player
	ctx.card = instant(&"t20_retour", 1, 5)
	begin_expect_errors()
	assert_false(fx.apply(ctx), "échec explicite, pas l'origine prise pour une taverne")
	end_expect_errors(1)
	assert_eq(_world.calls, [[&"t20_ville_rasee", &"tavern"]])
	assert_true(player.global_position.is_equal_approx(Vector3(4, 0, 4)), "joueur non déplacé")


func test_unknown_tavern_card_not_consumed() -> void:
	make_player()
	instant(&"t20_retour", 1, 5, fx_list(ReturnEffect.new()))
	book.add_card(&"t20_retour", 1)
	book.set_open(true)
	player.rest_site = &"t20_ville_rasee"
	begin_expect_errors()
	assert_eq(use(book.uid_for_card(&"t20_retour")), &"effect_failed")
	end_expect_errors(1)
	assert_eq(book.count_of(&"t20_retour"), 1, "carte non consommée")
