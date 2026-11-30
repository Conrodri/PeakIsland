# Rôle : doublures pour les tests du moteur de quêtes (livre, équipement, vie, joueur d'essai hors arbre).
# Exécution : lanceur de tests headless (serveur, pair hors-ligne id 1).
extends RefCounted


class FakeBook:
	extends Book
	var counts: Dictionary = {}
	var sources: Array[StringName] = []
	var room: int = 1000000           # place libre pour toute carte (0 = livre plein)

	func count_of(card_id: StringName) -> int:
		return int(counts.get(card_id, 0))

	func has_card(card_id: StringName, count: int = 1) -> bool:
		return count_of(card_id) >= count

	func room_for(_card_id: StringName) -> int:
		return room

	func can_hold(wants: Dictionary, _removing: Dictionary = {}) -> bool:
		var total := 0
		for c: StringName in wants:
			total += int(wants[c])
		return total <= room

	func add_card(card_id: StringName, count: int = 1, source: StringName = &"") -> int:
		var n := mini(count, room)
		if n <= 0:
			return 0
		counts[card_id] = count_of(card_id) + n
		sources.append(source)
		return n

	func remove_card(card_id: StringName, count: int = 1) -> bool:
		if count_of(card_id) < count:
			return false
		counts[card_id] = count_of(card_id) - count
		return true


class FakeEquipment:
	extends Equipment
	var tags: Array[StringName] = []

	func get_tags() -> Array[StringName]:
		return tags.duplicate()


class FakeHealth:
	extends Health

	func heal(amount: float) -> void:
		hp = minf(hp + amount, max_hp)


## Joueur d'essai : script Player sans scène, jamais ajouté à l'arbre (pas de _ready, les composants sont
## des doublures enfants). À libérer par l'appelant (free()).
static func make_player(peer_id: int) -> Player:
	var p := Player.new()
	p.name = str(peer_id)
	p.peer_id = peer_id
	var book := FakeBook.new()
	book.name = "Book"
	var equipment := FakeEquipment.new()
	equipment.name = "Equipment"
	var health := FakeHealth.new()
	health.name = "Health"
	health.max_hp = 100.0
	health.hp = 100.0
	p.add_child(book)
	p.add_child(equipment)
	p.add_child(health)
	p.book = book
	p.equipment = equipment
	p.health = health
	return p


## Action d'essai : compte ses exécutions.
class CountAction:
	extends Action
	var runs: int = 0

	func execute(_player: Player) -> bool:
		runs += 1
		return true


## Action d'essai : pré-vérification vraie, exécution qui échoue.
class FailAction:
	extends Action

	func execute(_player: Player) -> bool:
		return false
