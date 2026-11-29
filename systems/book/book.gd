# Rôle : livre de cartes, seul inventaire du joueur (pages numérotées + emplacements libres) — ARCHI §9.
# Exécution : état SERVEUR, copie chez le propriétaire, is_open visible de tous.
# T0 : squelette (le setter de is_open est en place) ; rempli par T5.
class_name Book
extends Node

const FREE_CAPACITY := 45                              # emplacements libres (piles) ; les pages numérotées viennent en plus

signal changed                                         # contenu modifié (serveur et propriétaire)
signal open_changed(is_open: bool)                     # tous les pairs
signal selection_changed(uid: int)                     # local
signal use_result(uid: int, ok: bool, reason: StringName)   # propriétaire
signal progress_changed(owned: int, total: int)        # pages numérotées remplies / total (serveur et propriétaire)

var completed: bool = false                            # vrai dès que le livre a été complet une fois (sauvegardé)
var is_open: bool = false:                             # répliqué par ServerSync ; le setter émet open_changed
	set(value):
		if is_open == value:
			return
		is_open = value
		open_changed.emit(is_open)
var selected_uid: int = -1                             # local


# --- Lecture (serveur et propriétaire) ---

func get_stacks() -> Array[CardStack]:
	return []


func get_stack(uid: int) -> CardStack:
	return null


func count_of(card_id: StringName) -> int:
	return 0


func has_card(card_id: StringName, count: int = 1) -> bool:
	return false


func has_tag(tag: StringName) -> bool:
	return false


func cooldown_left(uid: int) -> float:
	return 0.0


## null si la page est vide.
func get_page(number: int) -> CardStack:
	return null


func get_free_stacks() -> Array[CardStack]:
	return []


## (pages remplies, total)
func get_progress() -> Vector2i:
	return Vector2i.ZERO


func free_slots_left() -> int:
	return 0


# --- Mutations SERVEUR ---

## Nombre réellement ajouté.
func add_card(card_id: StringName, count: int = 1, source: StringName = &"") -> int:
	return 0


func remove_card(card_id: StringName, count: int = 1) -> bool:
	return false


func remove_stack(uid: int) -> void:
	pass


func set_open(open: bool) -> void:
	pass


func to_dict() -> Dictionary:
	return {}


func from_dict(d: Dictionary) -> void:
	pass


# --- Demandes CLIENT (propriétaire) ---

func request_set_open(open: bool) -> void:
	pass


func request_use(uid: int, aim_origin: Vector3, aim_dir: Vector3) -> void:
	pass


## Jeter des cartes pour faire de la place.
func request_discard(uid: int, count: int) -> void:
	pass


func select(uid: int) -> void:
	pass


func select_step(step: int) -> void:
	pass
