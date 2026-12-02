# Rôle : sept emplacements d'équipement référant des cartes du livre (par uid), statistiques (stat_mods des cartes
# équipées + bonus temporaires des BuffEffect) — ARCHI §10.
# Exécution : état SERVEUR, copie chez le propriétaire (_cl_sync) ; weapon_card_id visible de tous (ServerSync).
class_name Equipment
extends Node

signal changed

const _BUFF_TICK_S := 1.0   # période de purge des bonus expirés (serveur)

var weapon_card_id: StringName               # répliqué par ServerSync (visuel en main chez tous)

var _slots: Dictionary = {}                  # int (CardDef.Slot) → int (uid de la pile dans le livre)
var _buffs: Array[Dictionary] = []           # {"stat": StringName, "amount": float, "expires_at": float (Game.server_time)}


func _ready() -> void:
	if Net.is_server():
		var timer := Timer.new()
		timer.name = "BuffTimer"
		timer.wait_time = _BUFF_TICK_S
		timer.autostart = true
		timer.timeout.connect(_prune_buffs)
		add_child(timer)
	else:
		var p := _player()
		if p != null and p.peer_id == Net.local_id():
			_req_sync.rpc_id(1)


## -1 si vide.
func get_uid(slot: CardDef.Slot) -> int:
	return int(_slots.get(int(slot), -1))


## null si vide.
func get_card(slot: CardDef.Slot) -> CardDef:
	var uid := get_uid(slot)
	if uid < 0:
		return null
	var book := _book()
	if book == null:
		return null
	var stack := book.get_stack(uid)
	return stack.def() if stack != null else null


func get_weapon() -> CardDef:
	return get_card(CardDef.Slot.WEAPON)


func is_equipped(uid: int) -> bool:
	return uid >= 0 and _slots.values().has(uid)


## Union des tags des cartes équipées.
func get_tags() -> Array[StringName]:
	var out: Array[StringName] = []
	for slot: int in _slots:
		var def := get_card(slot as CardDef.Slot)
		if def == null:
			continue
		for t: StringName in def.tags:
			if not out.has(t):
				out.append(t)
	return out


## base + stat_mods des cartes équipées + bonus temporaires en cours.
func get_stat(stat: StringName, base: float) -> float:
	var value := base
	for slot: int in _slots:
		var def := get_card(slot as CardDef.Slot)
		if def == null:
			continue
		if def.stat_mods.has(stat):
			value += float(def.stat_mods[stat])
		elif def.stat_mods.has(String(stat)):
			value += float(def.stat_mods[String(stat)])
	var now := Game.server_time()
	for b: Dictionary in _buffs:
		if StringName(b["stat"]) == stat and float(b["expires_at"]) > now:
			value += float(b["amount"])
	return value


# --- SERVEUR ---

## Équipe la pile uid (remplace l'occupant de son emplacement), ou la retire si elle est déjà équipée.
func toggle(uid: int) -> bool:
	if not Net.is_server():
		push_error("Equipment.toggle appelé hors serveur")
		return false
	var book := _book()
	if book == null:
		push_error("Equipment.toggle : aucun livre (Equipment hors d'un Player ?)")
		return false
	var stack := book.get_stack(uid)
	if stack == null:
		push_warning("Equipment.toggle : uid %d absent du livre" % uid)
		return false
	var def := stack.def()
	if def == null or def.use_mode != CardDef.UseMode.EQUIP or def.equip_slot == CardDef.Slot.NONE:
		push_warning("Equipment.toggle : carte '%s' non équipable" % [stack.card_id])
		return false
	var slot := int(def.equip_slot)
	if get_uid(def.equip_slot) == uid:
		_clear_slot(slot)
	else:
		if _slots.has(slot):
			_clear_slot(slot)
		_slots[slot] = uid
		if slot == CardDef.Slot.WEAPON:
			weapon_card_id = def.id
		_emit_equipped(def.id, slot, true)
	_after_change()
	return true


func unequip_uid(uid: int) -> void:
	if not Net.is_server():
		push_error("Equipment.unequip_uid appelé hors serveur")
		return
	var found := false
	for slot: int in _slots.keys():
		if int(_slots[slot]) == uid:
			_clear_slot(slot)
			found = true
	if found:
		_after_change()


func to_dict() -> Dictionary:
	var slots := {}
	for slot: int in _slots:
		slots[str(slot)] = int(_slots[slot])
	var buffs: Array = []
	for b: Dictionary in _buffs:
		buffs.append({"stat": String(b["stat"]), "amount": float(b["amount"]), "expires_at": float(b["expires_at"])})
	return {"slots": slots, "buffs": buffs, "weapon": String(weapon_card_id)}


## SERVEUR. Le livre doit être chargé AVANT (Player.from_dict) : c'est ici, et non dans Book.from_dict, que
## l'équipement est confronté au livre. Toute entrée dont l'uid n'est pas dans le livre, dont la carte n'est pas
## EQUIP ou n'appartient pas à cet emplacement est écartée avec un push_warning. weapon_card_id vient de la pile
## équipée, pas du champ "weapon" du dictionnaire.
func from_dict(d: Dictionary) -> void:
	if not Net.is_server():
		push_error("Equipment.from_dict appelé hors serveur")
		return
	var book := _book()
	if book == null:
		push_error("Equipment.from_dict : aucun livre (Equipment hors d'un Player ?), équipement non chargé")
		return
	var slots := _read_slots(d)
	for slot: int in slots.keys():
		var uid := int(slots[slot])
		var stack := book.get_stack(uid)
		if stack == null:
			push_warning("Equipment.from_dict : uid %d (emplacement %d) absent du livre, écarté" % [uid, slot])
			slots.erase(slot)
			continue
		var def := stack.def()
		if def == null or def.use_mode != CardDef.UseMode.EQUIP:
			push_warning("Equipment.from_dict : carte '%s' (uid %d) non équipable, écartée" % [stack.card_id, uid])
			slots.erase(slot)
			continue
		if int(def.equip_slot) != slot:
			push_warning("Equipment.from_dict : carte '%s' (uid %d) dans l'emplacement %d au lieu de %d, écartée"
				% [stack.card_id, uid, slot, int(def.equip_slot)])
			slots.erase(slot)
	_slots = slots
	_buffs = _read_buffs(d)
	var weapon := get_weapon()
	weapon_card_id = weapon.id if weapon != null else &""
	var saved_weapon := StringName(str(d.get("weapon", "")))
	if saved_weapon != weapon_card_id:
		push_warning("Equipment.from_dict : arme sauvegardée '%s' incohérente avec l'emplacement (%s), corrigée"
			% [saved_weapon, weapon_card_id])
	book.sync_lifetimes()   # une torche sauvegardée en main se rallume avec son temps restant
	changed.emit()


## SERVEUR (BuffEffect). Ajoute un bonus temporaire de amount sur stat pendant duration_s (temps serveur) ;
## get_stat l'additionne tant qu'il dure. Faux (et push_error) hors serveur, stat vide ou durée ≤ 0.
func add_buff(stat: StringName, amount: float, duration_s: float) -> bool:
	if not Net.is_server():
		push_error("Equipment.add_buff appelé hors serveur")
		return false
	if stat == &"" or duration_s <= 0.0:
		push_error("Equipment.add_buff : stat vide ou duration_s <= 0 (stat '%s', durée %s)" % [stat, duration_s])
		return false
	_buffs.append({"stat": stat, "amount": amount, "expires_at": Game.server_time() + duration_s})
	_after_change()
	return true


# --- Interne ---


## Emplacements lus d'un dictionnaire to_dict (int → uid), sans confrontation au livre.
func _read_slots(d: Dictionary) -> Dictionary:
	var out := {}
	var raw: Variant = d.get("slots", {})
	if not (raw is Dictionary):
		push_error("Equipment : champ 'slots' illisible %s" % [raw])
		return out
	var slots := raw as Dictionary
	for key: Variant in slots:
		var slot := int(str(key))
		if slot <= CardDef.Slot.NONE or slot > CardDef.Slot.GLOVES:
			push_error("Equipment : emplacement invalide %s" % [key])
			continue
		out[slot] = int(slots[key])
	return out


## Bonus temporaires lus d'un dictionnaire to_dict.
func _read_buffs(d: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw: Variant = d.get("buffs", [])
	if not (raw is Array):
		push_error("Equipment : champ 'buffs' illisible %s" % [raw])
		return out
	for b: Variant in raw as Array:
		if not (b is Dictionary) or not (b as Dictionary).has_all(["stat", "amount", "expires_at"]):
			push_error("Equipment : bonus illisible %s" % [b])
			continue
		var bd := b as Dictionary
		out.append({"stat": StringName(str(bd["stat"])), "amount": float(bd["amount"]),
			"expires_at": float(bd["expires_at"])})
	return out


func _prune_buffs() -> void:
	var now := Game.server_time()
	var kept: Array[Dictionary] = []
	for b: Dictionary in _buffs:
		if float(b["expires_at"]) > now:
			kept.append(b)
	if kept.size() != _buffs.size():
		_buffs = kept
		_after_change()


func _clear_slot(slot: int) -> void:
	var uid := int(_slots[slot])
	_slots.erase(slot)
	if slot == CardDef.Slot.WEAPON:
		weapon_card_id = &""
	var book := _book()
	var stack := book.get_stack(uid) if book != null else null
	_emit_equipped(stack.card_id if stack != null else _card_id_hint(uid), slot, false)


## Carte d'une pile qui vient de sortir du livre (le livre garde la trace des piles retirées pendant sa mutation).
func _card_id_hint(uid: int) -> StringName:
	var book := _book()
	var card_id := book.removed_card_id(uid) if book != null else &""
	if card_id == &"":
		push_warning("Equipment : carte inconnue pour la pile retirée %d" % uid)
	return card_id


func _emit_equipped(card_id: StringName, slot: int, equipped: bool) -> void:
	var p := _player()
	if p == null:
		push_error("Equipment : événement card_equipped sans joueur")
		return
	Events.emit_game(&"card_equipped", p.peer_id, {"card_id": card_id, "slot": slot, "equipped": equipped})


## SERVEUR. Après chaque changement : signal, décompte des cartes qui ne s'usent qu'équipées (Book.sync_lifetimes :
## la torche brûle en main, son temps est figé une fois rangée), synchronisation du propriétaire.
func _after_change() -> void:
	changed.emit()
	var book := _book()
	if book != null:
		book.sync_lifetimes()
	var p := _player()
	if p == null or p.peer_id == 0:
		return
	_sync_owner(p.peer_id)


func _player() -> Player:
	return get_parent() as Player


func _book() -> Book:
	var p := _player()
	return p.book if p != null else null


## Envoie l'état au propriétaire owner_peer, sauf s'il est local (changed est déjà émis ici).
func _sync_owner(owner_peer: int) -> void:
	if owner_peer != Net.local_id():
		_cl_sync.rpc_id(owner_peer, to_dict())


@rpc("any_peer", "call_local", "reliable")
func _req_sync() -> void:
	var p := _player()
	if p == null:
		push_error("Equipment._req_sync : équipement hors d'un Player")
		return
	if not Net.accept_owner_request(p.peer_id, "Equipment._req_sync"):
		return
	_sync_owner(p.peer_id)


@rpc("authority", "call_local", "reliable")
func _cl_sync(data: Dictionary) -> void:
	if Net.is_server():
		return
	# Copie du propriétaire : l'état vient du serveur, déjà validé ; la copie locale du livre peut être en retard.
	_slots = _read_slots(data)
	_buffs = _read_buffs(data)
	weapon_card_id = StringName(str(data.get("weapon", "")))
	changed.emit()
