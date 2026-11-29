# Rôle : racine de tout effet ponctuel : se joue à l'entrée dans l'arbre puis se libère seul — ARCHI §11.2.
# Exécution : les deux (local, sans effet sur le jeu). Les sous-classes surchargent _play().
class_name OneShotFx
extends Node3D

@export var life_s: float = 0.6

## Taille demandée par celui qui joue l'effet (0 = taille propre à la scène) ; transmise aux effets enfants.
var radius: float = 0.0


func _enter_tree() -> void:
	# Avant le _ready des enfants : un effet composé passe sa taille à ses effets enfants.
	if radius > 0.0:
		for child: Node in get_children():
			var sub := child as OneShotFx
			if sub != null and sub.radius <= 0.0:
				sub.radius = radius


func _ready() -> void:
	_play()
	get_tree().create_timer(life_s).timeout.connect(queue_free)


## À surcharger : construit et lance l'effet (appelé une fois, dans _ready).
func _play() -> void:
	pass
