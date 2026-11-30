# Rôle : T20 (R1 H1/M3/M4, R2 M1/F4, R3 A1-A3 et 18-21) — couche RPC du livre : refus d'un expéditeur qui n'est pas
# le propriétaire sur chaque _req_*, défausse invalide, visée non finie ou non normalisée, cible négative, réponse
# d'usage au seul propriétaire ; effets vérifiés (can_apply) avant d'agir ; favori refusé resynchronisé ; livre plein
# et doublon numéroté ; chargement d'un livre corrompu ; fin de partie non réémise ; carte expirée en favori.
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur ET propriétaire du joueur "1") ; le joueur "2"
# appartient au pair 2 : toute demande que le test lui adresse vient donc d'un autre pair (le 1).
extends "res://tests/book/book_test_base.gd"

var _catcher: WarnCatcher


## Capture les push_warning (le lanceur ne compte que les erreurs).
class WarnCatcher extends Logger:
	var _mutex := Mutex.new()
	var _messages: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_messages.append("%s %s" % [code, rationale])
		_mutex.unlock()

	func messages() -> Array[String]:
		_mutex.lock()
		var out := _messages.duplicate()
		_mutex.unlock()
		return out


func before_each() -> void:
	super.before_each()
	_catcher = WarnCatcher.new()
	OS.add_logger(_catcher)


func after_each() -> void:
	OS.remove_logger(_catcher)
	super.after_each()


## Vrai si un avertissement contient tous les fragments.
func _warned(fragments: Array[String]) -> bool:
	for m: String in _catcher.messages():
		var all := true
		for f: String in fragments:
			if not m.contains(f):
				all = false
				break
		if all:
			return true
	return false


## Joueur du pair 2 (hors-ligne : jamais l'expéditeur), livre chargé sans RPC (from_dict).
func _other_player(stacks: Array) -> Player:
	var other := PLAYER_SCENE.instantiate() as Player
	other.name = "2"
	add_child(other)
	other.book.from_dict({"next_uid": 100, "stacks": stacks, "favorites": [], "completed": false})
	return other


func _caillou_with(fx: Array[CardEffect], copies: int = 2) -> int:
	instant(&"t_caillou", 1, 99, fx)
	book.add_card(&"t_caillou", copies)
	book.set_open(true)
	return book.uid_for_card(&"t_caillou")


# --- R3 A1 : expéditeur qui n'est pas le propriétaire ---

func test_requests_from_non_owner_are_refused_and_logged() -> void:
	make_player()
	var fx := RecordEffect.new()
	instant(&"t_caillou", 1, 99, fx_list(fx))
	var other := _other_player([{"uid": 5, "card_id": "t_caillou", "count": 3}])
	var other_results: Array[int] = []
	other.book.use_result.connect(func(_u: int, _ok: bool, _r: StringName) -> void: other_results.append(1))
	var fav_changes: Array[int] = []
	other.book.favorites_changed.connect(func() -> void: fav_changes.append(1))

	other.book._req_set_open(true)
	assert_false(other.book.is_open, "ouverture refusée")
	other.book.set_open(true)
	other.book._req_use(5, other.global_position + Vector3(0, 1.6, 0), Vector3.FORWARD, 0)
	assert_eq(fx.calls.size(), 0, "aucun effet")
	assert_eq(other.book.count_of(&"t_caillou"), 3, "rien de consommé")
	assert_eq(other_results.size(), 0, "aucune réponse d'usage")
	assert_eq(results.size(), 0, "ni au livre du pair 1")
	other.book._req_set_favorite(0, &"t_caillou")
	assert_eq(other.book.get_favorites()[0], &"", "favori refusé")
	assert_eq(fav_changes.size(), 0, "aucun favori modifié")
	other.book._req_discard(5, 1)
	assert_eq(other.book.count_of(&"t_caillou"), 3, "défausse refusée")
	other.book._req_sync()
	for what: String in ["_req_set_open", "_req_use", "_req_set_favorite", "_req_discard", "_req_sync"]:
		assert_true(_warned(["Book.%s : demande du pair 1 refusée (propriétaire 2)" % what]), "%s journalisé" % what)


## _cl_use_result part vers le propriétaire du livre visé, et vers lui seul.
func test_use_result_goes_to_owner_only() -> void:
	make_player()
	var uid := _caillou_with(fx_list(RecordEffect.new()))
	var other := _other_player([])
	var other_results: Array[int] = []
	other.book.use_result.connect(func(_u: int, _ok: bool, _r: StringName) -> void: other_results.append(1))
	book._req_use(uid, player.global_position + Vector3(0, 1.6, 0), Vector3.FORWARD, 0)
	assert_eq(results.size(), 1, "réponse au propriétaire (pair 1)")
	if results.size() == 1:
		assert_eq(results[0]["uid"], uid)
		assert_true(results[0]["ok"])
	assert_eq(other_results.size(), 0, "rien chez le joueur 2")


# --- R3 A2 : défausse ---

func test_discard_invalid_requests() -> void:
	make_player()
	material(&"t_ble", 99)
	book.add_card(&"t_ble", 10)
	var uid := book.uid_for_card(&"t_ble")
	book.request_discard(987654, 1)
	assert_true(_warned(["Book._req_discard", "uid 987654 absent"]))
	book.request_discard(uid, 0)
	book.request_discard(uid, -3)
	assert_true(_warned(["Book._req_discard", "quantité 0"]))
	assert_true(_warned(["Book._req_discard", "quantité -3"]))
	assert_eq(book.count_of(&"t_ble"), 10, "aucune défausse invalide n'a retiré de carte")
	book.request_discard(uid, 4)
	assert_eq(book.count_of(&"t_ble"), 6)
	book.request_discard(uid, 500)
	assert_eq(book.count_of(&"t_ble"), 0, "plus que la pile : la pile entière, rien de plus")
	assert_null(book.get_stack(uid))


func test_discard_beyond_stack_leaves_other_stacks() -> void:
	make_player()
	material(&"t_ble", 5)
	book.add_card(&"t_ble", 8)   # piles de 5 et 3
	var small := book.uid_for_card(&"t_ble")
	assert_eq(book.get_stack(small).count, 3)
	book.request_discard(small, 50)
	assert_eq(book.count_of(&"t_ble"), 5, "seule la pile visée est jetée")


# --- R1 H1 / R3 A3 : visée forgée ---

func test_non_finite_aim_refused_and_logged() -> void:
	make_player()
	var fx := RecordEffect.new()
	var uid := _caillou_with(fx_list(fx), 3)
	var eye := player.global_position + Vector3(0, 1.6, 0)
	var nan := Vector3(NAN, 0, 0)
	var inf := Vector3(0, INF, 0)
	var cases := [
		[nan, Vector3.FORWARD, &"range", "origine NaN"],
		[inf, Vector3.FORWARD, &"range", "origine INF"],
		[eye, nan, &"bad_dir", "direction NaN"],
		[eye, Vector3(-INF, 0, 0), &"bad_dir", "direction INF"],
		[eye, Vector3.ZERO, &"bad_dir", "direction nulle"],
	]
	for c: Array in cases:
		results.clear()
		book.request_use(uid, c[0], c[1], 0)
		assert_eq(results.size(), 1, "réponse (%s)" % c[3])
		if results.size() == 1:
			assert_eq(results[0]["reason"], c[2], c[3])
	assert_eq(fx.calls.size(), 0, "aucun effet")
	assert_eq(book.count_of(&"t_caillou"), 3, "rien de consommé")
	assert_true(_warned(["Book._req_use : refus « range »", "joueur 1", "uid %d" % uid]))
	assert_true(_warned(["Book._req_use : refus « bad_dir »", "joueur 1", "uid %d" % uid]))


func test_non_normalized_dir_accepted_and_normalized() -> void:
	make_player()
	var fx := RecordEffect.new()
	var uid := _caillou_with(fx_list(fx))
	assert_eq(use(uid, 0, Vector3(0, 0, -7.5)), &"")
	assert_eq(fx.calls.size(), 1)
	if fx.calls.size() == 1:
		assert_true(is_equal_approx(fx.calls[0].aim_dir.length(), 1.0), "aim_dir normalisée (%s)" % fx.calls[0].aim_dir)
		assert_true(fx.calls[0].target_pos.is_finite())


func test_negative_target_net_id_refused() -> void:
	make_player()
	var fx := RecordEffect.new()
	var uid := _caillou_with(fx_list(fx))
	entities[-4] = fake_target(-4)   # même si le résolveur trouvait quelque chose, un id ≤ 0 n'est pas une cible
	assert_eq(use(uid, -4), &"no_target")
	assert_eq(fx.calls.size(), 0)
	assert_true(_warned(["Book._req_use : refus « no_target »", "cible -4"]))


## R1 M4 : le livre passe par CombatRules.resolve_locked (cible en file de libération = introuvable).
func test_locked_target_queued_for_deletion_refused() -> void:
	make_player()
	var fx := RecordEffect.new()
	var uid := _caillou_with(fx_list(fx))
	var t := fake_target(31)
	t.global_position = Vector3(0, 0, -5)
	entities[31] = t
	t.queue_free()
	assert_eq(use(uid, 31), &"no_target")
	assert_eq(fx.calls.size(), 0)


# --- R2 M1 : effets ---

## Effet d'essai inapplicable (can_apply faux) : apply ne doit jamais être appelé.
class BlockedEffect extends CardEffect:
	var applied: int = 0

	func can_apply(_ctx: EffectContext) -> bool:
		return false

	func apply(_ctx: EffectContext) -> bool:
		applied += 1
		return true


func test_effects_checked_before_any_is_applied() -> void:
	make_player()
	var first := RecordEffect.new()
	var blocked := BlockedEffect.new()
	var fx: Array[CardEffect] = [first, blocked]
	var uid := _caillou_with(fx)
	assert_eq(use(uid), &"effect_failed")
	assert_eq(first.calls.size(), 0, "le premier effet n'a pas agi")
	assert_eq(blocked.applied, 0)
	assert_eq(book.count_of(&"t_caillou"), 2, "carte non consommée")
	assert_true(_warned(["effet 1", "t_caillou", "inapplicable", "joueur 1"]), "carte et index journalisés")


func test_buff_then_give_into_full_book_grants_no_buff() -> void:
	make_player()
	material(&"t_pierre", 1)
	material(&"t_ble", 99)
	var buff := BuffEffect.new()
	buff.stat = &"melee_damage"
	buff.amount = 10.0
	buff.duration_s = 60.0
	var give := GiveCardEffect.new()
	give.card_id = &"t_ble"
	give.count = 1
	var fx: Array[CardEffect] = [buff, give]
	var c := instant(&"t_sac", 0, 1, fx)   # définitive : jamais consommée, un buff gratuit serait répétable
	book.add_card(&"t_sac")
	book.add_card(&"t_pierre", book.free_slots_left())
	book.set_open(true)
	var uid := book.uid_for_card(c.id)
	for i in range(3):
		assert_eq(use(uid), &"effect_failed", "usage %d" % i)
	assert_eq(player.equipment.get_stat(&"melee_damage", 0.0), 0.0, "aucun bonus accordé")
	assert_eq(book.count_of(&"t_ble"), 0)
	assert_true(_warned(["effet 1", "GiveCardEffect", "t_sac"]))


func test_apply_failure_is_logged_with_card_and_index() -> void:
	make_player()
	var ok := RecordEffect.new()
	var bad := RecordEffect.new()
	bad.ok = false
	var fx: Array[CardEffect] = [ok, bad]
	var uid := _caillou_with(fx)
	assert_eq(use(uid), &"effect_failed")
	assert_eq(book.count_of(&"t_caillou"), 2)
	assert_true(_warned(["effet 1", "t_caillou", "en échec", "joueur 1"]))


func test_can_apply_of_shipped_effects() -> void:
	make_player()
	var ctx := EffectContext.new()
	ctx.user = player
	ctx.card = instant(&"t_x", 1, 1)
	material(&"t_pierre", 1)
	var give := GiveCardEffect.new()
	give.card_id = &"t_pierre"
	give.count = 2
	assert_true(give.can_apply(ctx))
	book.add_card(&"t_pierre", Book.FREE_CAPACITY - 1)
	assert_false(give.can_apply(ctx), "une seule place pour deux")
	assert_eq(book.count_of(&"t_pierre"), Book.FREE_CAPACITY - 1, "can_apply ne donne rien")
	var ret := ReturnEffect.new()
	player.rest_site = &""
	assert_false(ret.can_apply(ctx), "aucune taverne")
	var buff := BuffEffect.new()
	buff.stat = &"armor"
	buff.duration_s = 10.0
	assert_true(buff.can_apply(ctx))
	buff.duration_s = 0.0
	assert_false(buff.can_apply(ctx))
	var heal := HealEffect.new()
	assert_true(heal.can_apply(ctx))
	player.health.hp = 0.0
	assert_false(heal.can_apply(ctx), "un mort ne se soigne pas")


# --- R2 F4 : favori refusé ---

func test_refused_favorite_resyncs_owner() -> void:
	make_player()
	material(&"t_ble", 99)
	instant(&"t_caillou", 1, 99)
	book.request_set_favorite(1, &"t_caillou")
	var changes: Array[int] = []
	book.favorites_changed.connect(func() -> void: changes.append(1))
	book.request_set_favorite(1, &"t_ble")
	assert_eq(book.get_favorites()[1], &"t_caillou", "favori inchangé")
	assert_eq(changes.size(), 1, "état réel renvoyé au propriétaire")
	assert_true(_warned(["favori refusé (carte non utilisable)", "joueur 1", "t_ble"]))
	book.request_set_favorite(Book.QUICK_SLOTS, &"t_caillou")
	assert_eq(changes.size(), 2)
	assert_true(_warned(["favori refusé (emplacement hors limites)", "emplacement %d" % Book.QUICK_SLOTS]))


# --- R3 18 : livre plein et doublon numéroté ---

func test_full_book_numbered_duplicate_not_added() -> void:
	make_player()
	material(&"t_pierre", 1)
	var n := numbered(&"t_num", 0)
	assert_eq(book.add_card(&"t_num", 1), 1)
	book.add_card(&"t_pierre", Book.FREE_CAPACITY)
	assert_eq(book.free_slots_left(), 0)
	events.clear()
	assert_eq(book.add_card(&"t_num", 1), 0, "doublon : aucune place libre")
	assert_eq(book.count_of(&"t_num"), 1)
	assert_not_null(book.get_page(n.number), "la page reste remplie")
	assert_eq(events_of(&"card_obtained").size(), 0, "pas de card_obtained")


# --- R3 19 : chargement corrompu ---

func test_from_dict_corrupted() -> void:
	make_player()
	material(&"t_ble", 99)
	instant(&"t_caillou", 1, 99)
	instant(&"t_rocher", 1, 10)
	begin_expect_errors()
	book.from_dict({
		"next_uid": 1,
		"stacks": [
			{"uid": 7, "card_id": "t_ble", "count": 4},
			{"uid": 7, "card_id": "t_ble", "count": 2},
			{"uid": 3, "card_id": "t_caillou", "count": 0},
			{"uid": 4, "card_id": "t_caillou", "count": -2},
			{"uid": 9, "card_id": "t_caillou", "count": 1},
		],
		"favorites": ["t_inconnue_xyz", "t_ble", "t_caillou", "t_caillou", "t_rocher"],
		"completed": false,
	})
	end_expect_errors(1)   # Db : carte inconnue (favori)
	assert_eq(book.count_of(&"t_ble"), 6, "les deux piles d'uid 7 sont gardées")
	assert_eq(book.count_of(&"t_caillou"), 1, "piles vides ou négatives écartées")
	var uids := {}
	for s: CardStack in book.get_stacks():
		assert_false(uids.has(s.uid), "uid %d unique" % s.uid)
		uids[s.uid] = true
	assert_true(_warned(["Book.from_dict", "uid 7 invalide ou en double"]))
	assert_true(_warned(["Book.from_dict", "pile 3", "vide"]))
	assert_true(_warned(["Book.from_dict", "pile 4", "vide"]))
	var favs := book.get_favorites()
	assert_eq(favs[0], &"", "favori inconnu vidé")
	assert_eq(favs[1], &"", "favori non utilisable vidé")
	assert_eq(favs[2], &"t_caillou")
	assert_eq(favs[3], &"", "favori en double vidé")
	assert_eq(favs[4], &"t_rocher", "favori d'une carte absente du livre gardé (emplacement épuisé)")
	assert_true(_warned(["Book.from_dict : favori 0", "t_inconnue_xyz"]))
	assert_true(_warned(["Book.from_dict : favori 1", "t_ble"]))
	assert_true(_warned(["Book.from_dict : favori 3", "t_caillou"]))
	# _next_uid au-delà du plus grand uid chargé : les piles nouvelles ne réutilisent aucun uid.
	material(&"t_bois", 1)
	book.add_card(&"t_bois", 3)
	uids.clear()
	for s: CardStack in book.get_stacks():
		assert_false(uids.has(s.uid), "uid %d unique après ajout" % s.uid)
		assert_true(s.uid > 0)
		uids[s.uid] = true
	assert_true(book.to_dict()["next_uid"] > 9)


# --- R3 20 : fin de partie non réémise ---

func test_book_completed_not_reemitted_after_reload() -> void:
	make_player()
	numbered(&"t_n0", 0)
	numbered(&"t_n1", 1)
	material(&"t_ble", 99)
	for c: CardDef in Db.numbered_cards():
		book.add_card(c.id)
	assert_true(book.completed)
	assert_eq(events_of(&"book_completed").size(), 1)
	var saved := book.to_dict()
	player.free()
	make_player()
	events.clear()
	var local_done: Array[int] = []
	var on_local := func() -> void: local_done.append(1)
	Events.book_completed_local.connect(on_local)
	book.from_dict(saved)
	assert_true(book.completed)
	book.add_card(&"t_ble", 2)
	book.remove_card(&"t_n0", 1)
	book.add_card(&"t_n0", 1)
	Events.book_completed_local.disconnect(on_local)
	assert_eq(events_of(&"book_completed").size(), 0, "book_completed non réémis")
	assert_eq(local_done.size(), 0, "book_completed_local non réémis")


# --- R3 21 : carte non utilisable, carte expirée en favori ---

func test_material_not_usable_logged() -> void:
	make_player()
	material(&"t_ble", 99)
	book.add_card(&"t_ble", 2)
	book.set_open(true)
	var uid := book.uid_for_card(&"t_ble")
	assert_eq(use(uid), &"not_usable")
	assert_eq(book.count_of(&"t_ble"), 2)
	assert_true(_warned(["Book._req_use : refus « not_usable »", "t_ble"]))


func test_expired_favorite() -> void:
	make_player()
	var fx := RecordEffect.new()
	var c := instant(&"t_torche", 0, 1, fx_list(fx))
	c.lifetime_s = 60.0
	book.add_card(&"t_torche")
	book.request_set_favorite(2, &"t_torche")
	book.set_open(true)
	# Expirée mais pas encore retirée par la minuterie : le lancement par la barre rapide est refusé et la retire.
	book.get_stack(book.uid_for_card(&"t_torche")).expires_at = Game.server_time() - 1.0
	results.clear()
	book.use_slot(2)
	assert_eq(results[-1]["reason"], &"expired")
	assert_eq(book.count_of(&"t_torche"), 0)
	assert_eq(book.get_favorites()[2], &"t_torche", "le favori reste (emplacement épuisé)")
	book.use_slot(2)
	assert_eq(results[-1]["reason"], &"missing")
	# Retirée par la minuterie : même résultat ; une nouvelle carte redevient lançable.
	book.add_card(&"t_torche")
	book.get_stack(book.uid_for_card(&"t_torche")).expires_at = Game.server_time() - 1.0
	book._check_expired()
	assert_eq(book.count_of(&"t_torche"), 0)
	assert_eq(book.get_favorites()[2], &"t_torche")
	book.add_card(&"t_torche")
	assert_eq(use(book.uid_for_card(&"t_torche")), &"")
	assert_eq(fx.calls.size(), 1)
