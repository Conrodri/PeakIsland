# Rôle : contexte passé aux effets de carte lors d'un usage (objet d'exécution, non Resource) — ARCHI §5.1.
# Exécution : serveur.
class_name EffectContext
extends RefCounted

var user: Player
var card: CardDef
var origin: Vector3          # point de départ (œil/main du joueur)
var aim_dir: Vector3
var target_pos: Vector3      # point d'impact du rayon de visée (validé serveur)
var target: Node3D           # entité touchée par le rayon, ou null
var locked: bool = false     # vrai si la cible a été sélectionnée (visée du centre du corps, zone body) — §9, §11.1
