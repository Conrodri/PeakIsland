# Rôle : monstre d'essai de la porte G1 — scène réelle créée par Game.spawn_entity, sans IA (T12 livrera Monster).
# Renseigne ce que le squelette de Monster laisse vide : def et PV depuis MonsterDef, centre du corps, Hurtbox body.
# Exécution : tests (tous les pairs ; PV fixés par le serveur).
extends Monster

const AIM_HEIGHT := 0.6


func net_setup(params: Dictionary) -> void:
	net_id = int(params.get("net_id", 0))
	def = Db.monster(StringName(str(params.get("monster_id", ""))))


func _ready() -> void:
	if def == null:
		push_error("DummyMonster : aucun MonsterDef (params monster_id)")
		return
	health.default_multiplier = def.default_multiplier
	health.rules = def.damage_rules
	health.max_hp = def.max_hp
	if Net.is_server():
		health.hp = def.max_hp


func get_aim_point() -> Vector3:
	return global_position + Vector3(0.0, AIM_HEIGHT, 0.0)


func get_body_hurtbox() -> Hurtbox:
	return $Body as Hurtbox
