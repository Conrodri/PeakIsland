# Rôle : tests des cartes qui ne s'usent qu'équipées (CardDef.lifetime_while_equipped, la torche) — temps figé
# rangée, décompte en main, figé de nouveau une fois rangée, expiration seulement en main, deux torches (seule celle
# en main brûle), consommation de la plus entamée, aller-retour to_dict / from_dict (nouveau et ancien format).
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur ET propriétaire). Le temps serveur est avancé
# par Game._server_time_offset (remis à 0 après chaque test).
extends "res://tests/book/book_test_base.gd"

const EPS := 0.5


func after_each() -> void:
	Game._server_time_offset = 0.0
	super.after_each()


## Torche d'essai : arme équipable, 300 s de combustion, seulement en main.
func _torch() -> CardDef:
	var c := equip_card(&"t_torche", CardDef.Slot.WEAPON)
	c.category = &"combat"
	c.weapon = WeaponDef.new()
	c.lifetime_s = 300.0
	c.lifetime_while_equipped = true
	return c


func _advance(seconds: float) -> void:
	Game._server_time_offset += seconds


func _left(uid: int) -> float:
	var s := book.get_stack(uid)
	return s.time_left(Game.server_time()) if s != null else -1.0


func _torch_uids() -> Array[int]:
	var out: Array[int] = []
	for s: CardStack in book.get_stacks():
		if s.card_id == &"t_torche":
			out.append(s.uid)
	out.sort()
	return out


func test_stowed_torch_does_not_burn() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche")
	var uid := book.uid_for_card(&"t_torche")
	var s := book.get_stack(uid)
	assert_eq(s.expires_at, 0.0, "obtenue rangée : aucune échéance")
	assert_eq(s.left_s, 300.0, "temps plein figé")
	assert_true(s.is_paused())
	_advance(1000.0)
	book._check_expired()
	assert_eq(book.count_of(&"t_torche"), 1, "rangée : jamais expirée")
	assert_eq(_left(uid), 300.0, "rangée : temps inchangé")


func test_equipped_torch_burns_then_freezes_when_stowed() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche")
	book.set_open(true)
	var uid := book.uid_for_card(&"t_torche")
	assert_eq(use(uid), &"", "équipée (allumée)")
	assert_true(player.equipment.is_equipped(uid))
	var s := book.get_stack(uid)
	assert_true(absf(s.expires_at - (Game.server_time() + 300.0)) < EPS, "en main : échéance = maintenant + 300 s")
	assert_eq(s.left_s, 0.0, "aucun temps figé en parallèle (pas de double décompte)")
	_advance(100.0)
	assert_true(absf(_left(uid) - 200.0) < EPS, "en main : décompte (%s)" % _left(uid))
	assert_eq(use(uid), &"", "rangée (éteinte)")
	assert_false(player.equipment.is_equipped(uid))
	assert_true(s.is_paused(), "rangée : temps figé")
	assert_true(absf(s.left_s - 200.0) < EPS, "temps restant conservé (%s)" % s.left_s)
	_advance(500.0)
	book._check_expired()
	assert_true(absf(_left(uid) - 200.0) < EPS, "rangée : figée malgré le temps qui passe")
	assert_eq(use(uid), &"", "rééquipée")
	assert_true(absf(s.expires_at - (Game.server_time() + 200.0)) < EPS, "reprend où elle en était")
	# Plusieurs synchronisations de suite n'avancent ni ne reculent rien.
	assert_false(book.sync_lifetimes(), "idempotent")
	assert_true(absf(_left(uid) - 200.0) < EPS)


func test_torch_expires_only_while_equipped() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche")
	book.set_open(true)
	var uid := book.uid_for_card(&"t_torche")
	assert_eq(use(uid), &"")
	_advance(250.0)
	book._check_expired()
	assert_eq(book.count_of(&"t_torche"), 1, "50 s restantes : toujours là")
	_advance(60.0)
	book._check_expired()
	assert_eq(book.count_of(&"t_torche"), 0, "temps écoulé en main : disparue")
	assert_eq(player.equipment.get_uid(CardDef.Slot.WEAPON), -1, "et retirée de la main")
	assert_eq(player.equipment.weapon_card_id, &"")
	var evs := events_of(&"card_equipped")
	assert_eq(evs.size(), 2, "équipée puis retirée à l'expiration")
	if evs.size() == 2:
		assert_eq(evs[1]["card_id"], &"t_torche")
		assert_false(evs[1]["equipped"])


func test_stowing_an_already_burnt_torch_still_expires() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche")
	var uid := book.uid_for_card(&"t_torche")
	assert_true(player.equipment.toggle(uid))
	_advance(400.0)
	assert_true(player.equipment.toggle(uid), "rangée après l'échéance, avant la minuterie")
	assert_false(book.get_stack(uid).is_paused(), "un temps écoulé n'est jamais figé (jamais négatif ni infini)")
	book._check_expired()
	assert_eq(book.count_of(&"t_torche"), 0, "la minuterie la retire comme d'habitude")


func test_two_torches_only_equipped_one_burns() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche", 2)
	var uids := _torch_uids()
	assert_eq(uids.size(), 2, "une pile par torche (exemplaires séparés)")
	assert_true(player.equipment.toggle(uids[0]))
	_advance(120.0)
	assert_true(absf(_left(uids[0]) - 180.0) < EPS, "en main : 180 s")
	assert_eq(_left(uids[1]), 300.0, "l'autre, rangée : 300 s")
	# Changer de torche en main : la première s'éteint, la seconde s'allume.
	assert_true(player.equipment.toggle(uids[1]))
	assert_true(book.get_stack(uids[0]).is_paused())
	assert_false(book.get_stack(uids[1]).is_paused())
	_advance(60.0)
	assert_true(absf(_left(uids[0]) - 180.0) < EPS, "première figée à 180 s")
	assert_true(absf(_left(uids[1]) - 240.0) < EPS, "seconde en main : 240 s")


func test_recipe_takes_most_burnt_stowed_torch() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche", 3)
	var uids := _torch_uids()
	assert_true(player.equipment.toggle(uids[1]))      # 2e torche : 100 s brûlées puis rangée
	_advance(100.0)
	assert_true(player.equipment.toggle(uids[1]))
	assert_true(player.equipment.toggle(uids[2]))      # 3e en main (la plus entamée de toutes)
	_advance(250.0)
	assert_true(book.remove_card(&"t_torche", 1), "Boule de feu : une torche prise")
	assert_null(book.get_stack(uids[1]), "la rangée la plus entamée part")
	assert_not_null(book.get_stack(uids[0]), "la neuve reste")
	assert_not_null(book.get_stack(uids[2]), "celle en main n'est prise qu'en dernier")
	assert_eq(book.uid_for_card(&"t_torche"), uids[2], "la touche vise celle en main")


func test_dict_round_trip_freezes_burning_torch_without_offline_time() -> void:
	make_player()
	_torch()
	book.add_card(&"t_torche", 2)
	var uids := _torch_uids()
	assert_true(player.equipment.toggle(uids[0]))
	_advance(100.0)
	var d := player.to_dict()
	var saved: Dictionary = (d["book"]["stacks"] as Array).filter(
			func(x: Dictionary) -> bool: return int(x["uid"]) == uids[0])[0]
	assert_true(absf(float(saved["left_s"]) - 200.0) < EPS, "instantané du temps restant écrit")
	_advance(5000.0)                                   # hors ligne : le temps ne compte pas
	player.from_dict(d)
	assert_true(player.equipment.is_equipped(uids[0]), "toujours en main")
	assert_false(book.get_stack(uids[0]).is_paused(), "rallumée au chargement")
	assert_true(absf(_left(uids[0]) - 200.0) < EPS, "reprend à 200 s (%s)" % _left(uids[0]))
	assert_eq(_left(uids[1]), 300.0, "la rangée reste à 300 s")


func test_old_format_gets_remaining_time_at_load_never_negative() -> void:
	make_player()
	_torch()
	var now := Game.server_time()
	var d := {"next_uid": 4, "favorites": [], "completed": false, "stacks": [
		{"uid": 1, "card_id": "t_torche", "count": 1, "charges_left": 0, "expires_at": now + 150.0, "in_page": false},
		{"uid": 2, "card_id": "t_torche", "count": 1, "charges_left": 0, "expires_at": now - 30.0, "in_page": false},
		{"uid": 3, "card_id": "t_torche", "count": 1, "charges_left": 0, "expires_at": now + 90.0, "in_page": false},
	]}
	player.from_dict({"book": d, "equipment": {"slots": {str(int(CardDef.Slot.WEAPON)): 3}, "buffs": [], "weapon": "t_torche"}})
	var s1 := book.get_stack(1)
	assert_true(s1.is_paused(), "ancienne torche rangée : figée")
	assert_true(absf(s1.left_s - 150.0) < EPS, "temps restant calculé au chargement (%s)" % s1.left_s)
	assert_false(book.get_stack(2).is_paused(), "ancienne torche déjà consumée : pas de temps figé")
	assert_true(absf(_left(3) - 90.0) < EPS, "ancienne torche en main : rallumée avec son reste")
	assert_false(book.get_stack(3).is_paused())
	_advance(1000.0)
	book._check_expired()
	assert_not_null(book.get_stack(1), "la rangée reste")
	assert_null(book.get_stack(2), "la consumée disparaît à la minuterie")
	assert_null(book.get_stack(3), "celle en main a fini de brûler")
	assert_true(absf(_left(1) - 150.0) < EPS)
