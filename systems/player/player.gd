# Rôle : joueur (corps, composants, déplacement local, mort et réapparition) — ARCHI §8.
# Exécution : les deux ; déplacement par le client propriétaire, tout le reste décidé par le serveur.
# T0 : squelette (arbre de player.tscn figé) ; rempli par T2.
class_name Player
extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0

var peer_id: int                          # = name.to_int(), fixé dans _enter_tree
var rest_site: StringName                 # ville de la dernière taverne où le joueur s'est reposé (&"" = aucune)
var last_town: StringName                 # dernière ville visitée (jamais vide : ville d'apparition au départ)

@onready var health: Health = $Health
@onready var book: Book = $Book
@onready var equipment: Equipment = $Equipment
@onready var crafter: Crafter = $Crafter
@onready var interactor: Interactor = $Interactor
@onready var melee: MeleeAttack = $MeleeAttack
@onready var target_selector: TargetSelector = $TargetSelector
@onready var camera_rig: CameraRig = $CameraRig


func is_local() -> bool:
	return false


func get_eye_position() -> Vector3:
	return Vector3.ZERO


## {"origin": Vector3, "dir": Vector3} — rayon caméra, joueur local.
func get_aim() -> Dictionary:
	return {}


func set_input_blocked(blocked: bool) -> void:
	pass


## SERVEUR → RPC vers le propriétaire.
func teleport(pos: Vector3) -> void:
	pass


## Délègue à equipment + buffs.
func get_stat(stat: StringName, base: float) -> float:
	return base


## CLIENT : &"tavern" ou &"cemetery".
func request_respawn(choice: StringName) -> void:
	pass


## Position, hp, rest_site, last_town, book, equipment.
func to_dict() -> Dictionary:
	return {}


func from_dict(d: Dictionary) -> void:
	pass
