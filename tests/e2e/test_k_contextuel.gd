# Rôle : scénario (k), voie « déclencheur contextuel » — la Ceinture de contrebandier (Carte au trésor au Vieux Chêne), le
# Champignon lunaire (récolte de nuit seulement), la Carpe dorée (canne v2 équipée) et le Feu follet (filet, de nuit,
# au cimetière).
# Exécution : tests (session solo ; zone, points de récolte et point d'apparition posés par le test). La ceinture est active
# tout de suite ; le champignon et la carpe attendent la récolte (T13), le feu follet attend les monstres (T12).
extends "res://tests/e2e/e2e_base.gd"

const SCENARIO := "k : déclencheur contextuel"


func _killed(monster_id: StringName) -> bool:
	for p: Dictionary in events_of(&"monster_killed"):
		if p["monster_id"] == monster_id:
			return true
	return false


func test_ceinture_au_vieux_chene() -> void:
	Ledger.mark_route(Ledger.ROUTE_CONTEXTUEL)
	if not await need("k : contextuel (ceinture)", []):
		return
	give(&"carte_au_tresor")
	open_book(true)
	assert_eq(use_card(&"carte_au_tresor"), &"conditions", "hors du Vieux Chêne : refusée")
	place_area(&"vieux_chene", player.global_position, 6.0)
	assert_eq(use_card(&"carte_au_tresor"), &"", "au Vieux Chêne : acceptée")
	cover_if_present(&"ceinture_de_contrebandier", Ledger.ROUTE_CONTEXTUEL, SCENARIO)


func test_champignon_lunaire_de_nuit() -> void:
	Ledger.mark_route(Ledger.ROUTE_CONTEXTUEL)
	if not await need("k : contextuel (champignon)", [SYS_GATHER]):
		Ledger.expect_pending([&"champignon_lunaire"] as Array[StringName], String(SYS_GATHER))
		return
	var night_only := ContextCondition.new()
	night_only.time = ContextCondition.TimeOfDay.NIGHT
	var conditions: Array[Condition] = [night_only]
	var spot := spawn_gather(&"moon_mushroom", &"", 0.0, 180.0, conditions)
	set_night(false)
	assert_false(await gather(spot, 0.6), "de jour : rien à cueillir")
	assert_eq(book.count_of(&"champignon_lunaire"), 0)
	set_night(true)
	assert_true(await gather(spot), "de nuit : cueilli")
	cover_if_present(&"champignon_lunaire", Ledger.ROUTE_CONTEXTUEL, SCENARIO)


func test_carpe_doree_canne_v2() -> void:
	Ledger.mark_route(Ledger.ROUTE_CONTEXTUEL)
	if not await need("k : contextuel (carpe)", [SYS_GATHER]):
		Ledger.expect_pending([&"carpe_doree"] as Array[StringName], String(SYS_GATHER))
		return
	var deep := spawn_gather(&"carpe_doree", &"fishing_rod_v2", 0.3, 120.0)
	equip(&"canne_a_peche")
	assert_false(await gather(deep, 0.6), "canne v1 : la carpe ne mord pas")
	assert_eq(book.count_of(&"carpe_doree"), 0)
	equip(&"canne_a_peche_v2")
	assert_true(await gather(deep), "canne v2 : la carpe mord")
	cover_if_present(&"carpe_doree", Ledger.ROUTE_CONTEXTUEL, SCENARIO)


func test_feu_follet_au_filet() -> void:
	Ledger.mark_route(Ledger.ROUTE_CONTEXTUEL)
	if not await need("k : contextuel (feu follet)", [SYS_MONSTERS]):
		Ledger.expect_pending([&"feu_follet"] as Array[StringName], String(SYS_MONSTERS))
		return
	give(&"filet")
	open_book(true)
	var sp := place_wisp_spawner()
	set_night(true)
	var appeared := await wait_until(func() -> bool: return monsters_near(&"feu_follet", sp).size() > 0, 8.0)
	assert_true(appeared, "un feu follet apparaît de nuit")
	if not appeared:
		return
	var wisp := monsters_near(&"feu_follet", sp)[0]
	freeze(wisp)
	await wait_physics_frames(2)
	assert_eq(use_card(&"filet", wisp.get_aim_point()), &"", "filet lancé")
	assert_true(await wait_until(func() -> bool: return _killed(&"feu_follet"), 3.0), "feu follet capturé")
	cover_if_present(&"feu_follet", Ledger.ROUTE_CONTEXTUEL, SCENARIO)
