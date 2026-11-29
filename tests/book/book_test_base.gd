# Rôle : base commune des tests du livre, de l'équipement et des effets (joueur d'essai, cartes construites en code,
# doublures d'effet et de cible, capture des événements).
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur).
extends TestCase

const PLAYER_SCENE := preload("res://systems/player/player.tscn")
const NUM_BASE := 1000          # numéros de page des cartes d'essai : loin des numéros du contenu réel

var player: Player
var book: Book
var events: Array[Dictionary] = []      # {"event", "peer", "payload"}
var results: Array[Dictionary] = []     # {"uid", "ok", "reason"}
var entities: Dictionary = {}           # net_id → Node (doublure de Game.get_entity)


## Effet d'essai : enregistre chaque contexte et renvoie ok.
class RecordEffect extends CardEffect:
	var ok: bool = true
	var calls: Array[EffectContext] = []

	func apply(ctx: EffectContext) -> bool:
		calls.append(ctx)
		return ok


## Condition toujours fausse.
class NeverCondition extends Condition:
	func _is_met(_player: Player) -> bool:
		return false


## Cible d'essai : point de visée au centre du corps.
class FakeTarget extends Node3D:
	func get_aim_point() -> Vector3:
		return global_position + Vector3(0, 0.9, 0)


func before_each() -> void:
	CardServices.reset()
	CardServices.entity_override = func(id: int) -> Node: return entities.get(id) as Node
	Events.game_event.connect(_on_game_event)


func after_each() -> void:
	CardServices.reset()
	if Events.game_event.is_connected(_on_game_event):
		Events.game_event.disconnect(_on_game_event)


func _on_game_event(event: StringName, peer_id: int, payload: Dictionary) -> void:
	events.append({"event": event, "peer": peer_id, "payload": payload})


func _on_use_result(uid: int, ok: bool, reason: StringName) -> void:
	results.append({"uid": uid, "ok": ok, "reason": reason})


## Joueur d'essai (pair 1) placé à l'origine.
func make_player() -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.name = "1"
	p.peer_id = 1
	add_child(p)
	player = p
	book = p.book
	book.use_result.connect(_on_use_result)
	return p


## Cible d'essai ajoutée à l'arbre, portant l'identifiant réseau que Game.spawn_entity lui aurait attribué
## (méta Game.NET_ID_META, lue par Game.net_id_of).
func fake_target(net_id: int) -> FakeTarget:
	var t := FakeTarget.new()
	t.set_meta(Game.NET_ID_META, net_id)
	add_child(t)
	return t


func events_of(name: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if e["event"] == name:
			out.append(e["payload"])
	return out


## Usage de la carte uid par le pipeline réel (_req_use local) ; renvoie la raison (&"" = succès).
func use(uid: int, target_net_id: int = 0, dir: Vector3 = Vector3.FORWARD) -> StringName:
	var before := results.size()
	book.request_use(uid, player.global_position + Vector3(0, 1.6, 0), dir, target_net_id)
	if results.size() != before + 1:
		fail("use_result non émis pour uid %d" % uid)
		return &"<aucun>"
	var r: Dictionary = results[-1]
	assert_eq(r["ok"], r["reason"] == &"", "ok cohérent avec la raison")
	return r["reason"]


# --- Fabriques de cartes (enregistrées dans la surcouche de tests de Db) ---

func make_card(id: StringName, category: StringName = &"special", stack_max: int = 1) -> CardDef:
	var c := CardDef.new()
	c.id = id
	c.display_name = String(id)
	c.category = category
	c.stack_max = stack_max
	Db.register_test_def(c)
	return c


func material(id: StringName, stack_max: int = 99) -> CardDef:
	return make_card(id, &"material", stack_max)


func numbered(id: StringName, offset: int, stack_max: int = 1) -> CardDef:
	var c := make_card(id, &"material", stack_max)
	c.number = NUM_BASE + offset
	return c


func instant(id: StringName, charges: int, stack_max: int, fx: Array[CardEffect] = []) -> CardDef:
	var c := make_card(id, &"combat", stack_max)
	c.use_mode = CardDef.UseMode.INSTANT
	c.targeting = CardDef.Targeting.AIM
	c.charges = charges
	c.effects = fx
	return c


func equip_card(id: StringName, slot: CardDef.Slot, mods: Dictionary = {}) -> CardDef:
	var c := make_card(id, &"equipment", 1)
	c.use_mode = CardDef.UseMode.EQUIP
	c.equip_slot = slot
	c.stat_mods = mods
	return c


func fx_list(fx: CardEffect) -> Array[CardEffect]:
	var out: Array[CardEffect] = [fx]
	return out
