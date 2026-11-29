# Rôle : monstre (couche MONSTER) piloté par une IA serveur et un MonsterDef — ARCHI §14.
# Exécution : IA et dégâts SERVEUR ; apparition par Game.spawn_entity, position synchronisée.
# T0 : squelette ; rempli par T12.
class_name Monster
extends CharacterBody3D

## Instant d'impact de l'animation d'attaque, en secondes (§14.4).
const ATTACK_IMPACT_T := 0.4

var def: MonsterDef
var net_id: int                                # identifiant réseau (params["net_id"])
var target_peer: int                           # répliqué : joueur actuellement visé (0 = aucun)
var anim_state: StringName = &"idle"           # répliqué : le setter joue l'animation (corps laissé à T12)

@onready var health: Health = $Health


## {"monster_id": StringName, "spawner_id": StringName, "net_id": int}
func net_setup(params: Dictionary) -> void:
	pass


## Centre du corps (visée des cibles sélectionnées).
func get_aim_point() -> Vector3:
	return Vector3.ZERO


## La Hurtbox de zone &"body".
func get_body_hurtbox() -> Hurtbox:
	return null


## SERVEUR.
func add_threat(peer_id: int, amount: float) -> void:
	pass


func get_threat(peer_id: int) -> float:
	return 0.0


## Joueurs présents dans la table de menace.
func get_engaged_peers() -> Array[int]:
	return []
