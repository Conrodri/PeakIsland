# Rôle : zone nommée posée dans une scène de site (test de distance, pas de physique) — ARCHI §15, §6.1.
# Exécution : les deux.
# T0 : squelette ; rempli par T3.
class_name AreaTag
extends Marker3D

@export var area_id: StringName                   # ex. &"cimetiere_blemont", &"vieux_chene"
@export var radius: float = 8.0
