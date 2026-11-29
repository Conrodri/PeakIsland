# Rôle : générateur de terrain pur et déterministe, sans nœud ; source unique des hauteurs — ARCHI §15.
# Exécution : les deux (appelable depuis WorkerThreadPool).
# T0 : squelette ; rempli par T3.
class_name WorldGen
extends RefCounted


func _init(def: WorldDef) -> void:
	pass


func height_at(x: float, z: float) -> float:
	return 0.0


## null = mer.
func biome_at(x: float, z: float) -> BiomeDef:
	return null


func road_distance(x: float, z: float) -> float:
	return 0.0


func build_chunk_heights(cx: int, cz: int, resolution: int) -> PackedFloat32Array:
	return PackedFloat32Array()
