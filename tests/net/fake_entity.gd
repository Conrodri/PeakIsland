# Rôle : entité d'essai pour Game.spawn_entity — mémorise les paramètres de net_setup et l'ordre d'appel.
# Exécution : tests.
extends Node3D

var setup_params: Dictionary = {}
var setup_calls: int = 0
var setup_before_ready: bool = false
var ready_done: bool = false


func net_setup(params: Dictionary) -> void:
	setup_calls += 1
	setup_params = params
	setup_before_ready = not ready_done


func _ready() -> void:
	ready_done = true
