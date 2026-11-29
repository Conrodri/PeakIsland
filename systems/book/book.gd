# Rôle : livre de cartes, seul inventaire du joueur (pages numérotées + emplacements libres) — ARCHI §9.
# Exécution : état SERVEUR, copie chez le propriétaire, is_open visible de tous.
# T0 : squelette (le setter de is_open est en place) ; rempli par T5.
class_name Book
extends Node

const FREE_CAPACITY := 45                              # emplacements libres (piles) ; les pages numérotées viennent en plus
const QUICK_SLOTS := 9                                 # emplacements de la barre rapide = page Favoris

signal changed                                         # contenu modifié (serveur et propriétaire)
signal open_changed(is_open: bool)                     # tous les pairs
signal selection_changed(slot: int)                    # local : emplacement sélectionné de la barre rapide (0 à 8)
signal favorites_changed                               # serveur et propriétaire
signal use_result(uid: int, ok: bool, reason: StringName)   # propriétaire
signal progress_changed(owned: int, total: int)        # pages numérotées remplies / total (serveur et propriétaire)

var completed: bool = false                            # vrai dès que le livre a été complet une fois (sauvegardé)
var is_open: bool = false:                             # répliqué par ServerSync ; le setter émet open_changed
	set(value):
		if is_open == value:
			return
		is_open = value
		open_changed.emit(is_open)
var selected_slot: int = 0                             # local ; dernier emplacement lancé ou choisi à la molette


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


## QUICK_SLOTS entrées ; &"" = emplacement vide.
func get_favorites() -> Array[StringName]:
	return []


## Pile à utiliser pour cette carte (libre d'abord, page en dernier) ; -1 si aucune.
func uid_for_card(card_id: StringName) -> int:
	return -1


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


func request_use(uid: int, aim_origin: Vector3, aim_dir: Vector3, target_net_id: int = 0) -> void:
	pass


## Lance le favori de cet emplacement : visée de Player.get_aim(), cible de TargetSelector ; sélectionne l'emplacement.
func use_slot(slot: int) -> void:
	pass


## &"" = vider ; un card_id déjà favori ailleurs est déplacé.
func request_set_favorite(slot: int, card_id: StringName) -> void:
	pass


## Jeter des cartes pour faire de la place.
func request_discard(uid: int, count: int) -> void:
	pass


func select_slot(slot: int) -> void:
	pass


## Molette ; saute les emplacements vides.
func select_step(step: int) -> void:
	pass
