# Rôle : sept emplacements d'équipement référant des cartes du livre (par uid) — ARCHI §10.
# Exécution : état SERVEUR, copie chez le propriétaire ; weapon_card_id visible de tous.
# T0 : squelette ; rempli par T5.
class_name Equipment
extends Node

signal changed

var weapon_card_id: StringName               # répliqué par ServerSync (visuel en main chez tous)


## -1 si vide.
func get_uid(slot: CardDef.Slot) -> int:
	return -1


## null si vide.
func get_card(slot: CardDef.Slot) -> CardDef:
	return null


func get_weapon() -> CardDef:
	return null


func is_equipped(uid: int) -> bool:
	return false


## Union des tags des cartes équipées.
func get_tags() -> Array[StringName]:
	return []


func get_stat(stat: StringName, base: float) -> float:
	return base


# --- SERVEUR ---

func toggle(uid: int) -> bool:
	return false


func unequip_uid(uid: int) -> void:
	pass


func to_dict() -> Dictionary:
	return {}


func from_dict(d: Dictionary) -> void:
	pass
