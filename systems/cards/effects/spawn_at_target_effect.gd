# Rôle : effet de carte — fait apparaître une scène au point visé + offset (ex. Rocher au-dessus de la cible) — ARCHI §5.1.
# Exécution : serveur (apply). Corps rempli par T5.
class_name SpawnAtTargetEffect
extends CardEffect

@export_file("*.tscn") var scene_path: String
@export var offset: Vector3
@export var params: Dictionary = {}


func apply(ctx: EffectContext) -> bool:
	return false
