# Rôle : livre de cartes, seul inventaire du joueur (pages numérotées + emplacements libres), favoris,
# usage des cartes (validations, ciblage, effets, consommation) — ARCHI §9, §7.4, §11.1.
# Exécution : état SERVEUR, copie chez le propriétaire (_cl_sync), is_open visible de tous (ServerSync) ;
# selected_slot et la sélection sont locaux au client propriétaire.
class_name Book
extends Node

const FREE_CAPACITY := 45                              # emplacements libres (piles) ; les pages numérotées viennent en plus
const QUICK_SLOTS := 9                                 # emplacements de la barre rapide = page Favoris
const SOURCE_START := &"start"                         # source de la dotation de départ : seules ces cartes passent en favori (§9.4)

signal changed                                         # contenu modifié (serveur et propriétaire)
signal open_changed(is_open: bool)                     # tous les pairs
signal selection_changed(slot: int)                    # local : emplacement sélectionné de la barre rapide (0 à 8)
signal favorites_changed                               # serveur et propriétaire
signal use_result(uid: int, ok: bool, reason: StringName)   # propriétaire
signal card_used(card_id: StringName)                  # propriétaire : une carte vient d'être acceptée par le serveur
signal progress_changed(owned: int, total: int)        # pages numérotées remplies / total (serveur et propriétaire)

const _MAX_AIM_ORIGIN_M := 8.0                         # §7.4 : origine de visée à moins de 8 m du joueur
const _EXPIRE_TICK_S := 1.0                            # §9 : minuterie serveur d'expiration
const _AIM_MASK := Layers.WORLD | Layers.HURTBOX | Layers.NPC   # rayon de visée serveur : monde + zones de touche + PNJ
const _MAX_AIM_SKIPS := 4                              # zones de joueurs traversées au plus par le rayon de visée
const _CATEGORY_ORDER: Array[StringName] = [&"combat", &"tool", &"equipment", &"food", &"material", &"special"]

var completed: bool = false                            # vrai dès que le livre a été complet une fois (sauvegardé)
var is_open: bool = false:                             # répliqué par ServerSync ; le setter émet open_changed
	set(value):
		if is_open == value:
			return
		is_open = value
		open_changed.emit(is_open)
var selected_slot: int = 0                             # local ; dernier emplacement lancé ou choisi à la molette

var _stacks: Array[CardStack] = []
var _next_uid: int = 1
var _favorites: Array[StringName] = []
var _cooldown_until: Dictionary = {}                   # card_id → fin de recharge (horloge locale monotone, s)
var _last_progress: Vector2i = Vector2i(-1, -1)
var _removed_card_ids: Dictionary = {}                 # uid → card_id des piles retirées pendant la mutation en cours


func _init() -> void:
	_favorites.resize(QUICK_SLOTS)
	_favorites.fill(&"")


func _ready() -> void:
	if Net.is_server():
		var timer := Timer.new()
		timer.name = "ExpireTimer"
		timer.wait_time = _EXPIRE_TICK_S
		timer.autostart = true
		timer.timeout.connect(_check_expired)
		add_child(timer)
	else:
		var p := _player()
		if p != null and p.peer_id == Net.local_id():
			_req_sync.rpc_id(1)


# --- Lecture (serveur et propriétaire) ---

func get_stacks() -> Array[CardStack]:
	return _stacks.duplicate()


func get_stack(uid: int) -> CardStack:
	for s: CardStack in _stacks:
		if s.uid == uid:
			return s
	return null


func count_of(card_id: StringName) -> int:
	var n := 0
	for s: CardStack in _stacks:
		if s.card_id == card_id:
			n += s.count
	return n


func has_card(card_id: StringName, count: int = 1) -> bool:
	return count_of(card_id) >= count


func has_tag(tag: StringName) -> bool:
	for s: CardStack in _stacks:
		var def := s.def()
		if def != null and def.tags.has(tag):
			return true
	return false


func cooldown_left(uid: int) -> float:
	var s := self.get_stack(uid)
	if s == null:
		return 0.0
	return _cooldown_remaining(s.card_id)


## QUICK_SLOTS entrées ; &"" = emplacement vide.
func get_favorites() -> Array[StringName]:
	return _favorites.duplicate()


## Pile à utiliser pour cette carte (libre d'abord, page en dernier) ; -1 si aucune.
## Une carte d'équipement déjà équipée renvoie la pile équipée (la touche la retire).
func uid_for_card(card_id: StringName) -> int:
	var eq := _equipment()
	if eq != null:
		for s: CardStack in _stacks:
			if s.card_id == card_id and eq.is_equipped(s.uid):
				return s.uid
	var order := _consume_order(card_id)
	return order[0].uid if not order.is_empty() else -1


## null si la page est vide.
func get_page(number: int) -> CardStack:
	if number < 0:
		return null
	for s: CardStack in _stacks:
		if s.in_page:
			var def := s.def()
			if def != null and def.number == number:
				return s
	return null


## Triés : catégorie (ordre d'ARCHI §9.4) puis nom.
func get_free_stacks() -> Array[CardStack]:
	var out: Array[CardStack] = []
	for s: CardStack in _stacks:
		if not s.in_page:
			out.append(s)
	out.sort_custom(_free_before)
	return out


## (pages remplies, total)
func get_progress() -> Vector2i:
	var numbered := Db.numbered_cards()
	var in_page := {}
	for s: CardStack in _stacks:
		if s.in_page:
			in_page[s.card_id] = true
	var owned := 0
	for c: CardDef in numbered:
		if in_page.has(c.id):
			owned += 1
	return Vector2i(owned, numbered.size())


func free_slots_left() -> int:
	var used := 0
	for s: CardStack in _stacks:
		if not s.in_page:
			used += 1
	return maxi(0, FREE_CAPACITY - used)


## SERVEUR, pendant une mutation : carte de la pile uid qui vient de quitter le livre (Equipment la nomme dans
## card_equipped au déséquipement) ; &"" si aucune pile uid n'a été retirée par la mutation en cours.
func removed_card_id(uid: int) -> StringName:
	if not Net.is_server():
		push_error("Book.removed_card_id appelé hors serveur")
		return &""
	var card_id: StringName = _removed_card_ids.get(uid, &"")
	return card_id


# --- Mutations SERVEUR ---

## Nombre réellement ajouté. Livre plein : le reste n'est pas ajouté et le joueur est prévenu (§9.3 règle 5).
func add_card(card_id: StringName, count: int = 1, source: StringName = &"") -> int:
	if not Net.is_server():
		push_error("Book.add_card appelé hors serveur")
		return 0
	if count <= 0:
		push_warning("Book.add_card('%s', %d) : quantité nulle ou négative" % [card_id, count])
		return 0
	var def := Db.card(card_id)
	if def == null:
		return 0
	var remaining := count
	if def.number >= 0 and count_of(card_id) == 0:
		_new_stack(def, 1, true)
		remaining -= 1
	if _stackable(def):
		for s: CardStack in _stacks:
			if remaining == 0:
				break
			if s.card_id == card_id and not s.in_page and s.count < def.stack_max:
				var n := mini(remaining, def.stack_max - s.count)
				s.count += n
				remaining -= n
		while remaining > 0 and free_slots_left() > 0:
			var n := mini(remaining, def.stack_max)
			_new_stack(def, n, false)
			remaining -= n
	else:
		while remaining > 0 and free_slots_left() > 0:
			_new_stack(def, 1, false)
			remaining -= 1
	var added := count - remaining
	if remaining > 0:
		notify_full(card_id)
	if added == 0:
		return 0
	if source == SOURCE_START:
		_favorite_start(def)
	_after_change()
	var owner_peer := _owner_id()
	Events.emit_game(&"card_obtained", owner_peer, {"card_id": card_id, "count": added, "source": source})
	if owner_peer > 0:
		_cl_obtained.rpc_id(owner_peer, card_id, added)
	return added


## Retire count exemplaires : emplacements libres d'abord, la page en dernier (§9.3 règle 3).
## Faux (et rien de retiré) si le livre n'en contient pas assez.
func remove_card(card_id: StringName, count: int = 1) -> bool:
	if not Net.is_server():
		push_error("Book.remove_card appelé hors serveur")
		return false
	if count <= 0:
		push_warning("Book.remove_card('%s', %d) : quantité nulle ou négative" % [card_id, count])
		return false
	if count_of(card_id) < count:
		return false
	var remaining := count
	for s: CardStack in _consume_order(card_id):
		var take := mini(remaining, s.count)
		_take(s, take)
		remaining -= take
		if remaining == 0:
			break
	_after_change()
	return true


func remove_stack(uid: int) -> void:
	if not Net.is_server():
		push_error("Book.remove_stack appelé hors serveur")
		return
	var s := self.get_stack(uid)
	if s == null:
		push_warning("Book.remove_stack : uid %d absent" % uid)
		return
	_drop(s)
	_after_change()


func set_open(open: bool) -> void:
	if not Net.is_server():
		push_error("Book.set_open appelé hors serveur")
		return
	is_open = open


## Une carte qui ne s'use qu'équipée et brûle en ce moment y porte aussi son temps restant (left_s, instantané) : au
## rechargement, le serveur repart de ce temps, sans décompter le temps passé hors ligne.
func to_dict() -> Dictionary:
	var now := Game.server_time()
	var stacks: Array = []
	for s: CardStack in _stacks:
		var sd := s.to_dict()
		var def := s.def()
		if def != null and def.lifetime_while_equipped and s.expires_at > 0.0:
			sd["left_s"] = maxf(0.0, s.expires_at - now)
		stacks.append(sd)
	var favs: Array = []
	for f: StringName in _favorites:
		favs.append(String(f))
	return {"next_uid": _next_uid, "stacks": stacks, "favorites": favs, "completed": completed}


func from_dict(d: Dictionary) -> void:
	_stacks.clear()
	_removed_card_ids.clear()
	var max_uid := 0
	var seen := {}
	var need_uid: Array[CardStack] = []
	for raw: Variant in d.get("stacks", []):
		if not (raw is Dictionary):
			push_error("Book.from_dict : pile illisible %s" % [raw])
			continue
		var s := CardStack.from_dict(raw as Dictionary)
		if s == null:
			continue
		if Db.card(s.card_id) == null:
			push_error("Book.from_dict : carte inconnue '%s', pile ignorée" % [s.card_id])
			continue
		if s.count <= 0:
			push_warning("Book.from_dict : pile %d de '%s' vide, ignorée" % [s.uid, s.card_id])
			continue
		if Net.is_server():
			_load_lifetime(s, Db.card(s.card_id), (raw as Dictionary).has("left_s"))
		if s.uid <= 0 or seen.has(s.uid):
			push_warning("Book.from_dict : uid %d invalide ou en double ('%s'), réattribué" % [s.uid, s.card_id])
			need_uid.append(s)
		else:
			seen[s.uid] = true
			max_uid = maxi(max_uid, s.uid)
		_stacks.append(s)
	_next_uid = maxi(int(d.get("next_uid", 1)), max_uid + 1)
	for s: CardStack in need_uid:
		s.uid = _next_uid
		_next_uid += 1
	_favorites.fill(&"")
	var favs: Array = d.get("favorites", [])
	for i in range(mini(favs.size(), QUICK_SLOTS)):
		var fav := StringName(str(favs[i]))
		if fav == &"":
			continue
		# Mêmes règles que _set_favorite : carte connue, utilisable, un seul emplacement. Une carte absente du
		# livre reste favorite (emplacement épuisé, §9.4).
		var fdef := Db.card(fav)
		if fdef == null or fdef.use_mode == CardDef.UseMode.NONE or _favorites.has(fav):
			push_warning("Book.from_dict : favori %d « %s » inconnu, non utilisable ou en double, vidé" % [i, fav])
			continue
		_favorites[i] = fav
	completed = bool(d.get("completed", false))
	_reorganize()
	# L'équipement n'est pas élagué ici : au chargement il est confronté au livre APRÈS son propre chargement
	# (Equipment.from_dict, appelé par Player.from_dict après celui-ci).
	_removed_card_ids.clear()
	changed.emit()
	favorites_changed.emit()
	_update_progress(false)


# --- Demandes CLIENT (propriétaire) ---

func request_set_open(open: bool) -> void:
	_req_set_open.rpc_id(1, open)


func request_use(uid: int, aim_origin: Vector3, aim_dir: Vector3, target_net_id: int = 0) -> void:
	_req_use.rpc_id(1, uid, aim_origin, aim_dir, target_net_id)


## Lance le favori de cet emplacement : visée de Player.get_aim() (réticule) ; cible de TargetSelector jointe seulement
## pour une carte autoguidée (CardDef.homing) ; sélectionne l'emplacement.
func use_slot(slot: int) -> void:
	if slot < 0 or slot >= QUICK_SLOTS:
		push_warning("Book.use_slot : emplacement %d hors limites" % slot)
		return
	select_slot(slot)
	var card_id := _favorites[slot]
	if card_id == &"":
		return
	var uid := uid_for_card(card_id)
	if uid < 0:
		use_result.emit(-1, false, &"missing")
		return
	use_stack(uid)


## Lance (ou équipe / retire, pour une carte EQUIP) la pile uid : même visée et même cible que use_slot, sans passer
## par un favori ni changer la sélection. Bouton « Utiliser » / « Équiper » du livre complet (§9.4).
## Visée libre (défaut) : seul le rayon du réticule part ; la cible sélectionnée n'est jointe (target_net_id) que pour
## une carte autoguidée (§11.1). Le serveur l'ignore de toute façon pour une carte en visée libre.
func use_stack(uid: int) -> void:
	var p := _player()
	if p == null:
		push_error("Book.use_stack : livre hors d'un Player")
		return
	var aim := p.get_aim()
	if not (aim.get("origin") is Vector3) or not (aim.get("dir") is Vector3):
		push_error("Book.use_stack : Player.get_aim() incomplet (%s)" % [aim])
		return
	var target := 0
	var s := self.get_stack(uid)
	var def := s.def() if s != null else null
	if def != null and def.homing and p.target_selector != null:
		target = p.target_selector.get_target_net_id()
	request_use(uid, aim["origin"], aim["dir"], target)


## &"" = vider ; un card_id déjà favori ailleurs est déplacé.
func request_set_favorite(slot: int, card_id: StringName) -> void:
	_req_set_favorite.rpc_id(1, slot, card_id)


## Jeter des cartes pour faire de la place.
func request_discard(uid: int, count: int) -> void:
	_req_discard.rpc_id(1, uid, count)


func select_slot(slot: int) -> void:
	if slot < 0 or slot >= QUICK_SLOTS:
		push_warning("Book.select_slot : emplacement %d hors limites" % slot)
		return
	if selected_slot == slot:
		return
	selected_slot = slot
	selection_changed.emit(slot)


## Molette ; saute les emplacements vides.
func select_step(step: int) -> void:
	if step == 0:
		return
	var dir := signi(step)
	var i := selected_slot
	for _n in range(absi(step)):
		var found := -1
		var j := i
		for _k in range(QUICK_SLOTS):
			j = posmod(j + dir, QUICK_SLOTS)
			if _favorites[j] != &"":
				found = j
				break
		if found < 0:
			return
		i = found
	select_slot(i)


# --- RPC ---

@rpc("any_peer", "call_local", "reliable")
func _req_set_open(open: bool) -> void:
	if not Net.accept_owner_request(_owner_id(), "Book._req_set_open"):
		return
	set_open(open)


@rpc("any_peer", "call_local", "reliable")
func _req_use(uid: int, aim_origin: Vector3, aim_dir: Vector3, target_net_id: int) -> void:
	if not Net.accept_owner_request(_owner_id(), "Book._req_use"):
		return
	var s := self.get_stack(uid)
	var card_id := s.card_id if s != null else &""
	var reason := _server_use(uid, aim_origin, aim_dir, target_net_id)
	if reason != &"":
		# §7.4 : tout refus serveur est journalisé, avec le joueur et l'objet (T18 : un refus restait muet).
		push_warning("Book._req_use : refus « %s » — joueur %d, uid %d (carte « %s »), cible %d"
				% [reason, _owner_id(), uid, card_id, target_net_id])
	_cl_use_result.rpc_id(_owner_id(), uid, card_id, reason == &"", reason)


@rpc("any_peer", "call_local", "reliable")
func _req_set_favorite(slot: int, card_id: StringName) -> void:
	if not Net.accept_owner_request(_owner_id(), "Book._req_set_favorite"):
		return
	if not _set_favorite(slot, card_id):
		# Refus (journalisé par _set_favorite, §7.4) ; R2 F4 : l'état réel repart chez le propriétaire
		# (favorites_changed chez lui, _cl_sync s'il est distant), son interface oublie le favori refusé.
		favorites_changed.emit()
		_sync_owner()


@rpc("any_peer", "call_local", "reliable")
func _req_discard(uid: int, count: int) -> void:
	if not Net.accept_owner_request(_owner_id(), "Book._req_discard"):
		return
	var s := self.get_stack(uid)
	if s == null:
		push_warning("Book._req_discard : uid %d absent" % uid)
		return
	if count <= 0:
		push_warning("Book._req_discard : quantité %d invalide" % count)
		return
	_take(s, mini(count, s.count))
	_after_change()


@rpc("any_peer", "call_local", "reliable")
func _req_sync() -> void:
	if not Net.accept_owner_request(_owner_id(), "Book._req_sync"):
		return
	_sync_owner()


@rpc("authority", "call_local", "reliable")
func _cl_sync(data: Dictionary) -> void:
	if Net.is_server():
		return
	from_dict(data)


@rpc("authority", "call_local", "reliable")
func _cl_use_result(uid: int, card_id: StringName, ok: bool, reason: StringName) -> void:
	if ok and not Net.is_server() and card_id != &"":
		var def := Db.card(card_id)
		if def != null and def.cooldown_s > 0.0:
			_cooldown_until[card_id] = _now() + def.cooldown_s
	use_result.emit(uid, ok, reason)
	if ok and card_id != &"":
		card_used.emit(card_id)


@rpc("authority", "call_local", "reliable")
func _cl_obtained(card_id: StringName, count: int) -> void:
	Events.card_obtained_local.emit(card_id, count)


@rpc("authority", "call_local", "reliable")
func _cl_book_completed() -> void:
	Events.book_completed_local.emit()


# --- Usage d'une carte (SERVEUR) ---

## Déroulé d'ARCHI §9 ; renvoie &"" en cas de succès, sinon la raison d'échec. Un refus ne consomme rien.
func _server_use(uid: int, aim_origin: Vector3, aim_dir: Vector3, target_net_id: int) -> StringName:
	if not Net.is_server():
		push_error("Book._server_use appelé hors serveur")
		return &"not_usable"
	var p := _player()
	if p == null:
		push_error("Book._server_use : livre hors d'un Player")
		return &"missing"
	if p.health != null and p.health.is_dead():
		return &"dead"
	if not is_open:
		return &"closed"
	var stack := self.get_stack(uid)
	if stack == null:
		return &"missing"
	var def := stack.def()
	if def == null:
		return &"missing"
	if stack.expires_at > 0.0 and Game.server_time() >= stack.expires_at:
		_drop(stack)
		_after_change()
		return &"expired"
	if def.use_mode == CardDef.UseMode.NONE:
		return &"not_usable"
	if def.charges > 1 and stack.charges_left <= 0:
		return &"missing"
	if _cooldown_remaining(def.id) > 0.0:
		return &"cooldown"
	# Visée non finie (NaN / INF) : distance_to(NaN) > 8 est faux, la limite de 8 m serait contournée (R1 H1).
	if not aim_origin.is_finite() or aim_origin.distance_to(p.global_position) > _MAX_AIM_ORIGIN_M:
		return &"range"
	if not aim_dir.is_finite() or aim_dir.length_squared() < 0.000001:
		return &"bad_dir"
	if not Condition.all_met(def.use_conditions, p):
		return &"conditions"
	var ctx := EffectContext.new()
	ctx.user = p
	ctx.card = def
	ctx.origin = p.get_eye_position()
	var info := {"target_kind": &"", "target_id": &"", "zone": &""}
	# Autoguidé (CardDef.homing) avec une cible jointe : tir verrouillé sur le centre du corps. Sinon VISÉE LIBRE par le
	# rayon du réticule : un target_net_id joint à une carte en visée libre est ignoré (la sélection ne détourne pas le tir).
	if def.targeting == CardDef.Targeting.AIM and def.homing and target_net_id != 0:
		var refusal := _aim_locked(ctx, target_net_id, info)
		if refusal != &"":
			return refusal
	else:
		_resolve_ray(ctx, aim_origin, aim_dir.normalized(), def.range_m, info)
	if def.use_mode == CardDef.UseMode.INSTANT:
		var failed := _apply_effects(ctx, def)
		if failed != &"":
			return failed
	elif def.use_mode == CardDef.UseMode.EQUIP:
		if p.equipment == null or not p.equipment.toggle(uid):
			return &"effect_failed"
	if def.cooldown_s > 0.0:
		_cooldown_until[def.id] = _now() + def.cooldown_s
	if def.use_mode == CardDef.UseMode.INSTANT:
		_consume(stack, def)
	_after_change()
	Events.emit_game(&"card_used", _owner_id(), {
		"card_id": def.id,
		"tags": def.tags.duplicate(),
		"target_kind": info["target_kind"],
		"target_id": info["target_id"],
		"zone": info["zone"],
	})
	return &""


## Effets d'une carte INSTANT (R2 M1) : can_apply de TOUS d'abord, puis apply de chacun. Un effet inapplicable
## refuse l'usage avant qu'aucun n'ait agi (pas de bonus gratuit répété avec une carte jamais consommée).
## Tout échec est journalisé avec la carte et l'index de l'effet ; &"" = tous appliqués.
func _apply_effects(ctx: EffectContext, def: CardDef) -> StringName:
	for i in range(def.effects.size()):
		var fx: CardEffect = def.effects[i]
		if fx == null:
			push_error("Book : effet %d nul dans la carte « %s »" % [i, def.id])
			return &"effect_failed"
		if not fx.can_apply(ctx):
			push_warning("Book : effet %d (%s) de la carte « %s » inapplicable (joueur %d), usage refusé"
					% [i, _effect_name(fx), def.id, _owner_id()])
			return &"effect_failed"
	for i in range(def.effects.size()):
		var fx: CardEffect = def.effects[i]
		if not fx.apply(ctx):
			push_warning("Book : effet %d (%s) de la carte « %s » en échec (joueur %d) ; %d effet(s) précédent(s) déjà appliqué(s)"
					% [i, _effect_name(fx), def.id, _owner_id(), i])
			return &"effect_failed"
	return &""


## class_name de l'effet (journal), sinon le chemin de son script.
func _effect_name(fx: CardEffect) -> String:
	var script := fx.get_script() as Script
	if script == null:
		return fx.get_class()
	var cls := script.get_global_name()
	return String(cls) if cls != &"" else script.resource_path


## Cible sélectionnée (§11.1) : existence et vie par CombatRules.resolve_locked (résolveur unique), puis portée de la
## carte et ligne de vue depuis l'œil (propres au livre) → visée du centre du corps.
func _aim_locked(ctx: EffectContext, net_id: int, info: Dictionary) -> StringName:
	var ent := CombatRules.resolve_locked(net_id, CardServices.get_entity)
	if ent == null:
		return &"no_target"
	var point: Vector3 = ent.call(&"get_aim_point")
	if ctx.origin.distance_to(point) > ctx.card.range_m:
		return &"range"
	if not _raycast(ctx.origin, point, Layers.WORLD, false).is_empty():
		return &"no_los"
	ctx.target = ent as Node3D
	ctx.target_pos = point
	ctx.aim_dir = (point - ctx.origin).normalized()
	ctx.locked = true
	var kind := _classify(ent)
	info["target_kind"] = kind[0]
	info["target_id"] = kind[1]
	info["zone"] = &"body"
	return &""


## Visée libre (ou autoguidé sans cible) : rayon serveur le long de la visée caméra (renseigne aussi l'événement
## card_used), puis contrôle depuis l'œil du joueur (§7.4) : l'origine caméra vient du client et peut être forgée.
## Les zones de touche des joueurs sont traversées (un tir de joueur ne touche aucun joueur, §21) : un allié sous le
## réticule ne raccourcit pas la visée, le point visé est ce qu'il y a derrière lui.
## (a) Le monde (couche WORLD) coupe le segment œil → point visé : la visée s'arrête sur l'obstacle, sans cible.
## (b) Point visé au-delà de range_m depuis l'œil : ramené à range_m dans la même direction, sans cible (tir libre).
## Le rayon caméra porte à range_m + distance caméra → œil, pour qu'une cible à portée de l'œil soit toujours trouvée.
func _resolve_ray(ctx: EffectContext, from: Vector3, dir: Vector3, range_m: float, info: Dictionary) -> void:
	# Rayon allongé de la distance caméra → œil : la caméra est 4 m derrière l'épaule, une cible à range_m de l'œil
	# est plus loin qu'elle de la caméra (sinon la visée tombait court à pleine portée). La portée se juge depuis l'œil (b).
	var to := from + dir * (range_m + from.distance_to(ctx.origin))
	var skipped: Array[RID] = []
	var hit := _raycast(from, to, _AIM_MASK, true)
	while not hit.is_empty() and skipped.size() < _MAX_AIM_SKIPS and _is_player_hurtbox(hit["collider"]):
		skipped.append(hit["rid"])
		hit = _raycast(from, to, _AIM_MASK, true, skipped)
	ctx.locked = false
	ctx.target = null
	ctx.target_pos = to
	var ent: Node = null
	var zone := &""
	if not hit.is_empty():
		ctx.target_pos = hit["position"]
		var collider := hit["collider"] as Node
		ent = _entity_of(collider)
		if collider is Hurtbox:
			zone = (collider as Hurtbox).zone
	var blocked := _raycast(ctx.origin, ctx.target_pos, Layers.WORLD, false)
	if not blocked.is_empty():
		ctx.target_pos = blocked["position"]
		ent = null
		zone = &""
	var from_eye := ctx.target_pos - ctx.origin
	if from_eye.length() > range_m:
		ctx.target_pos = ctx.origin + from_eye.normalized() * range_m
		ent = null
		zone = &""
	if ent != null:
		ctx.target = ent as Node3D
		var kind := _classify(ent)
		info["target_kind"] = kind[0]
		info["target_id"] = kind[1]
	info["zone"] = zone
	ctx.aim_dir = (ctx.target_pos - ctx.origin).normalized()
	if ctx.aim_dir == Vector3.ZERO:
		ctx.aim_dir = dir


## Zone de touche d'un joueur (traversée par le rayon de visée : un tir de joueur ne touche aucun joueur).
func _is_player_hurtbox(collider: Object) -> bool:
	return collider is Hurtbox and (collider as Hurtbox).get_entity() is Player


func _raycast(from: Vector3, to: Vector3, mask: int, areas: bool, extra_exclude: Array[RID] = []) -> Dictionary:
	var p := _player()
	var world := p.get_world_3d() if p != null and p.is_inside_tree() else null
	if world == null:
		push_error("Book._raycast : joueur hors d'un monde 3D")
		return {}
	var exclude: Array[RID] = [p.get_rid()]
	for c: Node in p.get_children():
		if c is CollisionObject3D:
			exclude.append((c as CollisionObject3D).get_rid())
	exclude.append_array(extra_exclude)
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	q.collide_with_areas = areas
	q.collide_with_bodies = true
	return world.direct_space_state.intersect_ray(q)


## Racine d'entité (Monster, NPC, Player) qui contient node, ou null.
func _entity_of(node: Node) -> Node:
	var n := node
	while n != null:
		if n is Monster or n is NPC or n is Player:
			return n
		n = n.get_parent()
	return null


## [target_kind, target_id] du payload card_used.
func _classify(ent: Node) -> Array[StringName]:
	if ent is Monster:
		var m := ent as Monster
		return [&"monster", m.def.id if m.def != null else &""]
	if ent is NPC:
		return [&"npc", (ent as NPC).npc_id]
	if ent is Player:
		return [&"player", &""]
	return [&"", &""]


## Consommation après un usage réussi (§9) : charges = 1 → un exemplaire (libres d'abord, page en dernier) ;
## charges > 1 → une charge de la pile utilisée ; charges = 0 → rien.
func _consume(stack: CardStack, def: CardDef) -> void:
	if def.charges == 1:
		var order := _consume_order(def.id)
		if order.is_empty():
			push_error("Book._consume : plus aucun exemplaire de '%s'" % [def.id])
			return
		_take(order[0], 1)
	elif def.charges > 1:
		stack.charges_left -= 1
		if stack.charges_left <= 0:
			_drop(stack)


# --- Favoris (SERVEUR) ---

## Faux = refus journalisé (push_warning avec le joueur), rien n'est modifié.
func _set_favorite(slot: int, card_id: StringName) -> bool:
	var refusal := ""
	if slot < 0 or slot >= QUICK_SLOTS:
		refusal = "emplacement hors limites"
	elif card_id != &"":
		var def := Db.card(card_id)
		if def == null:
			refusal = "carte inconnue"
		elif def.use_mode == CardDef.UseMode.NONE:
			refusal = "carte non utilisable"
	if refusal != "":
		push_warning("Book : favori refusé (%s) — joueur %d, emplacement %d, carte « %s »" % [refusal, _owner_id(), slot, card_id])
		return false
	if card_id != &"":
		var old := _favorites.find(card_id)
		if old >= 0:
			_favorites[old] = &""
	_favorites[slot] = card_id
	favorites_changed.emit()
	_sync_owner()
	return true


func _favorite_start(def: CardDef) -> void:
	if def.use_mode == CardDef.UseMode.NONE or _favorites.has(def.id):
		return
	var free := _favorites.find(&"")
	if free < 0:
		return
	_favorites[free] = def.id
	favorites_changed.emit()


# --- Rangement (§9.3) ---

## Seule fonction de remise en ordre : un exemplaire en page dès qu'on en possède un, doublons en libre,
## remontée d'un doublon quand la page se vide. Un uid ne change pas quand une pile passe de libre à page.
func _reorganize() -> void:
	var by_card := {}
	for s: CardStack in _stacks:
		if not by_card.has(s.card_id):
			by_card[s.card_id] = [] as Array[CardStack]
		(by_card[s.card_id] as Array[CardStack]).append(s)
	for card_id: StringName in by_card:
		var list: Array[CardStack] = by_card[card_id]
		var def := Db.card(card_id)
		if def == null:
			continue
		if def.number < 0:
			for s: CardStack in list:
				if s.in_page:
					push_warning("Book : '%s' n'est pas numérotée, sortie de page" % [card_id])
					s.in_page = false
			continue
		var page: CardStack = null
		for s: CardStack in list:
			if s.in_page:
				if page == null:
					page = s
				else:
					s.in_page = false
		if page != null:
			if page.count > 1:
				var dup := _new_stack(def, page.count - 1, false)
				dup.charges_left = page.charges_left
				dup.expires_at = page.expires_at
				dup.left_s = page.left_s
				page.count = 1
			continue
		var best: CardStack = null
		for s: CardStack in list:
			if best == null or s.count < best.count:
				best = s
		if best.count == 1:
			best.in_page = true
		else:
			best.count -= 1
			var moved := _new_stack(def, 1, true)
			moved.charges_left = best.charges_left
			moved.expires_at = best.expires_at
			moved.left_s = best.left_s


## Après chaque mutation serveur : rangement, déséquipement des piles disparues, signaux, progression, synchro.
func _after_change() -> void:
	_reorganize()
	_prune_equipment()
	_removed_card_ids.clear()
	changed.emit()
	_update_progress(true)
	_sync_owner()


func _update_progress(server_events: bool) -> void:
	var p := get_progress()
	if p != _last_progress:
		_last_progress = p
		progress_changed.emit(p.x, p.y)
	if server_events and not completed and p.y > 0 and p.x == p.y:
		_complete(p.y)


## Premier livre complet (§9.3) : une seule fois par joueur.
func _complete(total: int) -> void:
	completed = true
	var owner_peer := _owner_id()
	Events.emit_game(&"book_completed", owner_peer, {"count": total})
	var info := Net.get_peer_info(owner_peer)
	var who := str(info.get("name", "Un joueur"))
	for pl: Player in Game.get_players():
		Game.notify(pl.peer_id, "%s a complété son livre !" % who)
	if owner_peer > 0:
		_cl_book_completed.rpc_id(owner_peer)


func _check_expired() -> void:
	if not Net.is_server():
		return
	var now := Game.server_time()
	var expired: Array[CardStack] = []
	for s: CardStack in _stacks:
		if s.expires_at > 0.0 and now >= s.expires_at:
			expired.append(s)
	if expired.is_empty():
		return
	var owner_peer := _owner_id()
	for s: CardStack in expired:
		var def := s.def()
		_drop(s)
		if owner_peer > 0 and def != null:
			Game.notify(owner_peer, "« %s » a expiré." % def.display_name)
	_after_change()


func _prune_equipment() -> void:
	var eq := _equipment()
	if eq == null:
		return
	for slot: int in CardDef.Slot.values():
		if slot == CardDef.Slot.NONE:
			continue
		var uid := eq.get_uid(slot as CardDef.Slot)
		if uid >= 0 and self.get_stack(uid) == null:
			eq.unequip_uid(uid)


## SERVEUR. Accorde le décompte des cartes qui ne s'usent qu'équipées (CardDef.lifetime_while_equipped) à
## l'équipement : équipée → elle brûle (expires_at = maintenant + temps restant) ; rangée → son temps restant est
## figé (left_s, expires_at = 0). Idempotent (aucun double décompte). Une carte dont le temps est déjà écoulé garde
## son expiration : la minuterie la retire avec son message. Appelée par Equipment après chaque changement et au
## chargement ; vrai si une pile a changé (le livre est alors resynchronisé chez le propriétaire).
func sync_lifetimes() -> bool:
	if not Net.is_server():
		push_error("Book.sync_lifetimes appelé hors serveur")
		return false
	var eq := _equipment()
	var now := Game.server_time()
	var touched := false
	for s: CardStack in _stacks:
		var def := s.def()
		if def == null or not def.lifetime_while_equipped or def.lifetime_s <= 0.0:
			continue
		var on := eq != null and eq.is_equipped(s.uid)
		if on and s.expires_at <= 0.0 and s.left_s > 0.0:
			s.expires_at = now + s.left_s
			s.left_s = 0.0
			touched = true
		elif not on and s.expires_at > 0.0 and s.expires_at > now:
			s.left_s = s.expires_at - now
			s.expires_at = 0.0
			touched = true
	if touched:
		changed.emit()
		_sync_owner()
	return touched


## SERVEUR, au chargement : remet le décompte d'une pile dans l'état « figé » pour une carte qui ne s'use
## qu'équipée (l'équipement, chargé ensuite, la rallume par sync_lifetimes). Nouveau format : left_s (instantané
## de to_dict). Ancien format (sans left_s) : temps restant calculé maintenant à partir d'expires_at, jamais
## négatif ; écoulé → expire à la prochaine minuterie, avec son message. Une carte qui n'a jamais eu de décompte
## reçoit sa durée pleine ; une carte devenue ordinaire repart d'un temps figé.
func _load_lifetime(s: CardStack, def: CardDef, has_left: bool) -> void:
	if def == null or def.lifetime_s <= 0.0:
		return
	var now := Game.server_time()
	if not def.lifetime_while_equipped:
		if s.expires_at <= 0.0 and s.left_s > 0.0:
			s.expires_at = now + s.left_s
		s.left_s = 0.0
		return
	if s.expires_at > 0.0:
		var left := s.left_s if has_left else s.expires_at - now
		if left <= 0.0:
			s.expires_at = minf(s.expires_at, now)
			s.left_s = 0.0
			return
		s.left_s = left
		s.expires_at = 0.0
	elif s.left_s <= 0.0:
		s.left_s = def.lifetime_s


# --- Outils internes ---

## Combien d'exemplaires de card_id le livre peut encore recevoir (page réservée comprise). Artisanat,
## achats et effets le consultent AVANT de retirer quoi que ce soit (§9.3 règle 5).
func room_for(card_id: StringName) -> int:
	var def := Db.card(card_id)
	if def == null:
		return 0
	var room := 0
	if def.number >= 0 and count_of(card_id) == 0:
		room += 1
	if _stackable(def):
		for s: CardStack in _stacks:
			if s.card_id == card_id and not s.in_page:
				room += maxi(0, def.stack_max - s.count)
		room += free_slots_left() * def.stack_max
	else:
		room += free_slots_left()
	return room


## Vrai si le livre peut recevoir TOUTES les cartes de wants (card_id → exemplaires) en même temps, une fois les
## cartes de removing (card_id → exemplaires, même ordre de consommation que remove_card) retirées. Aucun effet.
## Contrairement à room_for (une carte seule), les cartes distinctes se disputent ici les mêmes emplacements libres :
## source unique du calcul de place cumulée (liste d'actions, artisanat).
func can_hold(wants: Dictionary, removing: Dictionary = {}) -> bool:
	var sim: Dictionary = {}                 # uid → exemplaires restants après retrait virtuel
	for s: CardStack in _stacks:
		sim[s.uid] = s.count
	for card_id: StringName in removing:
		var left := int(removing[card_id])
		if count_of(card_id) < left:
			return false
		for s: CardStack in _consume_order(card_id):
			var take := mini(left, int(sim[s.uid]))
			sim[s.uid] = int(sim[s.uid]) - take
			left -= take
			if left == 0:
				break
	var used := 0
	for s: CardStack in _stacks:
		if not s.in_page and int(sim[s.uid]) > 0:
			used += 1
	var slots_free := maxi(0, FREE_CAPACITY - used)
	var needed := 0
	for card_id: StringName in wants:
		var c := int(wants[card_id])
		if c <= 0:
			continue
		var def := Db.card(card_id)
		if def == null:
			return false
		var total := 0
		for s: CardStack in _stacks:
			if s.card_id == card_id:
				total += int(sim[s.uid])
		if def.number >= 0 and total == 0:
			c -= 1                           # la première exemplaire va à la page réservée
		if c <= 0:
			continue
		if _stackable(def):
			for s: CardStack in _stacks:
				if s.card_id == card_id and not s.in_page and int(sim[s.uid]) > 0:
					c -= maxi(0, def.stack_max - int(sim[s.uid]))
			if c > 0:
				needed += ceili(float(c) / float(def.stack_max))
		else:
			needed += c
	return needed <= slots_free


## SERVEUR. Prévient le propriétaire que le livre est plein (carte nommée) ; appelé par add_card et par les effets
## qui renoncent faute de place (GiveCardEffect).
func notify_full(card_id: StringName) -> void:
	var owner_peer := _owner_id()
	if owner_peer <= 0:
		return
	var def := Db.card(card_id)
	var label := def.display_name if def != null and def.display_name != "" else String(card_id)
	Game.notify(owner_peer, "Livre plein : « %s » n'a pas pu être ajoutée. Jetez une carte pour faire de la place." % label)


func _stackable(def: CardDef) -> bool:
	return def.stack_max > 1 and def.lifetime_s <= 0.0 and def.charges <= 1


func _new_stack(def: CardDef, count: int, in_page: bool) -> CardStack:
	var s := CardStack.new()
	s.uid = _next_uid
	_next_uid += 1
	s.card_id = def.id
	s.count = count
	s.in_page = in_page
	s.charges_left = def.charges if def.charges > 1 else 0
	if def.lifetime_s > 0.0 and def.lifetime_while_equipped:
		s.left_s = def.lifetime_s                  # figée jusqu'à ce qu'elle soit équipée (sync_lifetimes)
	elif def.lifetime_s > 0.0:
		s.expires_at = Game.server_time() + def.lifetime_s
	_stacks.append(s)
	return s


func _take(s: CardStack, n: int) -> void:
	s.count -= n
	if s.count <= 0:
		_drop(s)


func _drop(s: CardStack) -> void:
	_stacks.erase(s)
	_removed_card_ids[s.uid] = s.card_id


## Ordre de consommation : libres non équipées (petites piles d'abord), libres équipées, page en dernier.
func _consume_order(card_id: StringName) -> Array[CardStack]:
	var eq := _equipment()
	var free_plain: Array[CardStack] = []
	var free_equipped: Array[CardStack] = []
	var page: Array[CardStack] = []
	for s: CardStack in _stacks:
		if s.card_id != card_id:
			continue
		if s.in_page:
			page.append(s)
		elif eq != null and eq.is_equipped(s.uid):
			free_equipped.append(s)
		else:
			free_plain.append(s)
	var now := Game.server_time()
	free_plain.sort_custom(func(a: CardStack, b: CardStack) -> bool: return _consume_before(a, b, now))
	free_plain.append_array(free_equipped)
	free_plain.append_array(page)
	return free_plain


## Petites piles d'abord ; à quantité égale, la carte à durée la plus entamée (une recette qui prend une torche
## prend la plus usée) ; une pile qui n'expire pas passe après.
func _consume_before(a: CardStack, b: CardStack, now: float) -> bool:
	if a.count != b.count:
		return a.count < b.count
	var ta := a.time_left(now)
	var tb := b.time_left(now)
	ta = INF if ta < 0.0 else ta
	tb = INF if tb < 0.0 else tb
	if ta != tb:
		return ta < tb
	return a.uid < b.uid


func _free_before(a: CardStack, b: CardStack) -> bool:
	var da := a.def()
	var db := b.def()
	var ra := _category_rank(da)
	var rb := _category_rank(db)
	if ra != rb:
		return ra < rb
	var na := da.display_name if da != null else ""
	var nb := db.display_name if db != null else ""
	if na != nb:
		return na.naturalnocasecmp_to(nb) < 0
	if a.card_id != b.card_id:
		return String(a.card_id) < String(b.card_id)
	return a.uid < b.uid


func _category_rank(def: CardDef) -> int:
	if def == null:
		return _CATEGORY_ORDER.size() + 1
	var i := _CATEGORY_ORDER.find(def.category)
	return i if i >= 0 else _CATEGORY_ORDER.size()


func _cooldown_remaining(card_id: StringName) -> float:
	return maxf(0.0, float(_cooldown_until.get(card_id, 0.0)) - _now())


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _player() -> Player:
	return get_parent() as Player


func _equipment() -> Equipment:
	var p := _player()
	return p.equipment if p != null else null


func _owner_id() -> int:
	var p := _player()
	if p == null:
		push_error("Book : livre hors d'un Player (aucun propriétaire)")
		return 0
	return p.peer_id


## Envoie le contenu au seul propriétaire (rien à faire s'il est local : changed est déjà émis ici).
func _sync_owner() -> void:
	var owner_peer := _owner_id()
	if owner_peer <= 0 or owner_peer == Net.local_id():
		return
	_cl_sync.rpc_id(owner_peer, to_dict())
