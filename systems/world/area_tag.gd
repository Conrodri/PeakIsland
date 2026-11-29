# Rôle : zone nommée posée dans une scène de site (test de distance horizontale, pas de physique) — ARCHI §15, §6.1.
# Exécution : les deux. S'enregistre dans le groupe GROUP ; World.area_at renvoie la plus petite zone contenant le point.
class_name AreaTag
extends Marker3D

const GROUP := &"area_tags"

@export var area_id: StringName                   # ex. &"cimetiere_blemont", &"vieux_chene"
@export var radius: float = 8.0


func _ready() -> void:
	add_to_group(GROUP)
