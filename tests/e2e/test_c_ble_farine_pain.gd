# Rôle : scénario (c) — chaîne blé → farine → pain : récolte à mains nues, fabrication à l'établi du boulanger avec la
# meule dans le livre, usage du pain qui soigne et disparaît.
# Exécution : tests (session solo ; points de récolte et établi posés par le test d'après docs/CARDS.md §5.4 et §5.5 ;
# quête cachée qh_ble réelle). En attente de la récolte et de l'artisanat (T13).
extends "res://tests/e2e/e2e_base.gd"


func test_ble_farine_pain() -> void:
	if not await need("c : blé → farine → pain", [SYS_GATHER, SYS_CRAFT]):
		return
	# Récolte : quatre gerbes de blé, à mains nues (chaque point se vide ensuite pendant 60 s).
	for i in range(4):
		var field := spawn_gather(&"wheat", &"", 0.0, 60.0)
		assert_true(await gather(field), "gerbe %d récoltée" % (i + 1))
	assert_eq(book.count_of(&"ble"), 4, "4 blés (quête cachée qh_ble)")

	# Sans la meule, l'établi refuse de moudre : rien n'est consommé.
	var baker := bench(&"baker_bench")
	assert_false(book.has_tag(&"grinder"))
	var refused := await craft(&"craft_farine_de_ble", baker)
	assert_false(refused["ok"], "pas de meule : refusé")
	assert_eq(book.count_of(&"ble"), 4, "blé intact")
	assert_eq(book.count_of(&"farine_de_ble"), 0)

	# Avec la meule dans le livre : deux fois 2 blés → 2 farines, puis 2 farines → 1 pain.
	give(&"meule")
	for i in range(2):
		var milled := await craft(&"craft_farine_de_ble", baker)
		assert_true(milled["ok"], "mouture %d (raison %s)" % [i + 1, milled["reason"]])
	assert_eq(book.count_of(&"farine_de_ble"), 2, "2 farines")
	assert_eq(book.count_of(&"ble"), 0, "4 blés moulus")
	assert_eq(book.count_of(&"meule"), 1, "la meule n'est pas consommée")
	var baked := await craft(&"craft_pain", baker)
	assert_true(baked["ok"], "cuisson du pain (raison %s)" % baked["reason"])
	assert_eq(book.count_of(&"pain"), 1, "1 pain")
	assert_eq(book.count_of(&"farine_de_ble"), 0, "2 farines consommées")

	# Le pain soigne 25 PV et disparaît.
	hurt_player(50.0)
	var hp_hurt := player.health.hp
	assert_true(hp_hurt < player.health.max_hp)
	open_book(true)
	assert_eq(use_card(&"pain"), &"", "pain mangé")
	assert_eq(player.health.hp, hp_hurt + 25.0, "+25 PV")
	assert_eq(book.count_of(&"pain"), 0, "le pain a disparu")
	assert_eq(book.uid_for_card(&"pain"), -1, "plus de pile")
