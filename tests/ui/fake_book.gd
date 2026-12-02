# Rôle : doublure de Book pour les tests d'interface (état réglable, demandes enregistrées dans calls).
# Exécution : lanceur de tests headless. Jamais ajoutée à l'arbre (aucun _ready du vrai Book n'est exécuté).
extends Book

var favorites: Array[StringName] = []
var counts: Dictionary = {}                  # card_id → quantité
var stacks: Array[CardStack] = []            # toutes les piles (pages comprises)
var progress: Vector2i = Vector2i.ZERO
var free_left: int = 45
var calls: Array[String] = []


## Pile d'essai : ajoutée à stacks et aux quantités.
func add_test_stack(uid: int, card_id: StringName, count: int = 1, in_page: bool = false) -> CardStack:
	var s := CardStack.new()
	s.uid = uid
	s.card_id = card_id
	s.count = count
	s.in_page = in_page
	stacks.append(s)
	counts[card_id] = int(counts.get(card_id, 0)) + count
	return s


func get_stacks() -> Array[CardStack]:
	return stacks


func get_stack(uid: int) -> CardStack:
	for s in stacks:
		if s.uid == uid:
			return s
	return null


func count_of(card_id: StringName) -> int:
	return int(counts.get(card_id, 0))


func get_favorites() -> Array[StringName]:
	var out: Array[StringName] = favorites.duplicate()
	while out.size() < QUICK_SLOTS:
		out.append(&"")
	return out


func uid_for_card(card_id: StringName) -> int:
	for s in stacks:
		if s.card_id == card_id:
			return s.uid
	return -1


func get_page(number: int) -> CardStack:
	for s in stacks:
		if s.in_page and Db.card(s.card_id).number == number:
			return s
	return null


func get_free_stacks() -> Array[CardStack]:
	var out: Array[CardStack] = []
	for s in stacks:
		if not s.in_page:
			out.append(s)
	return out


func get_progress() -> Vector2i:
	return progress


func free_slots_left() -> int:
	return free_left


func request_set_open(open: bool) -> void:
	calls.append("set_open:%s" % open)


func use_slot(slot: int) -> void:
	calls.append("use_slot:%d" % slot)


func use_stack(uid: int) -> void:
	calls.append("use_stack:%d" % uid)


func request_set_favorite(slot: int, card_id: StringName) -> void:
	calls.append("set_favorite:%d:%s" % [slot, card_id])


func request_discard(uid: int, count: int) -> void:
	calls.append("discard:%d:%d" % [uid, count])


func select_step(step: int) -> void:
	calls.append("select_step:%d" % step)
