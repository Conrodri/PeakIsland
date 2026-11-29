# Rôle : effet ponctuel qui montre un modèle et change son échelle (le filet qui se referme à l'impact) — ARCHI §11.2.
# Exécution : les deux (local, sans effet sur le jeu).
class_name ModelFx
extends OneShotFx

@export var model: PackedScene
@export var from_scale: float = 1.0
@export var to_scale: float = 0.25
@export var change_s: float = 0.3


func _play() -> void:
	if model == null:
		push_error("ModelFx : aucun modèle")
		return
	var m := model.instantiate() as Node3D
	if m == null:
		push_error("ModelFx : le modèle %s n'a pas de racine Node3D" % model.resource_path)
		return
	m.scale = Vector3.ONE * from_scale
	add_child(m)
	create_tween().tween_property(m, "scale", Vector3.ONE * to_scale, change_s) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
