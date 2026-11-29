# Rôle : schéma d'un monstre (comportement, dégâts reçus, butin) — ARCHI §5.6, §14.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name MonsterDef
extends Resource

enum Behavior { STATIONARY, WANDER, AGGRESSIVE }

@export var id: StringName
@export var display_name: String
@export_file("*.tscn") var scene_path: String
@export var max_hp: float = 50.0
@export var behavior: Behavior = Behavior.AGGRESSIVE
@export var move_speed: float = 3.0
@export var aggro_range: float = 14.0
@export var attack_range: float = 2.0
@export var attack_damage: float = 10.0
@export var attack_cooldown_s: float = 1.5
@export var default_multiplier: float = 1.0      # 0 = invulnérable hors règles
@export var damage_rules: Array[DamageRule] = []
@export var loot: Array[LootRule] = []
