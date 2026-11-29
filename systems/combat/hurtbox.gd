# Rôle : zone de touche nommée (couche HURTBOX) qui transmet les coups à un Health — ARCHI §11.
# Exécution : serveur (receive_hit) ; la zone existe sur tous les pairs.
class_name Hurtbox
extends Area3D

@export var zone: StringName = &"body"
@export var health_path: NodePath


func _init() -> void:
	collision_layer = Layers.HURTBOX
	collision_mask = 0
	monitoring = false


## Fixe info.zone puis appelle Health.apply_damage.
func receive_hit(info: DamageInfo) -> float:
	if not Net.is_server():
		push_error("Hurtbox.receive_hit appelé hors serveur (%s)" % get_path())
		return 0.0
	if info == null:
		push_error("Hurtbox.receive_hit : info null (%s)" % get_path())
		return 0.0
	var health := _health()
	if health == null:
		return 0.0
	info.zone = zone
	return health.apply_damage(info)


## Racine de l'entité (Player ou Monster) : le parent du Health visé.
func get_entity() -> Node:
	var health := _health()
	return health.get_parent() if health != null else null


func _health() -> Health:
	var health := get_node_or_null(health_path) as Health
	if health == null:
		push_error("Hurtbox %s : health_path %s ne désigne aucun Health" % [get_path(), health_path])
	return health
