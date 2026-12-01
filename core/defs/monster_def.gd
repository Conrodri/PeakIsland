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
@export var attack_windup_s: float = 0.4          # délai armement -> impact, calé sur l'animation (§14.4)
@export var default_multiplier: float = 1.0      # 0 = invulnérable hors règles
@export var leash_range: float = 40.0            # distance max au point d'apparition avant abandon (§14.1)
@export var pack_radius: float = 0.0             # > 0 : la meute s'engage avec lui (§14.1)
@export var hp_per_extra_player: float = 0.5     # PV max en plus par joueur engagé supplémentaire (§14.3)
@export var loot_share_threshold: float = 0.2    # part minimale des dégâts pour être bénéficiaire du butin (§14.2)
@export var min_hp: float = 0.0                  # > 0 : les PV ne descendent jamais sous ce seuil, le monstre ne meurt pas (pantin, §14)
@export var heal_after_s: float = 0.0            # > 0 : PV remis au maximum après N s sans coup reçu (§14)
@export var damage_rules: Array[DamageRule] = []
@export var loot: Array[LootRule] = []
@export var active_range_m: float = 80.0         # IA inactive si aucun joueur plus près (§14)
@export var despawn_delay_s: float = 4.0         # délai entre la mort et la disparition du cadavre
@export var wander_radius_m: float = 6.0         # rayon d'errance autour du point d'origine
@export var wander_speed_factor: float = 0.5     # part de move_speed pendant l'errance
@export var rest_min_s: float = 2.0              # repos entre deux errances : durée minimale
@export var rest_max_s: float = 5.0              # idem, maximale
@export var wander_max_slope: float = 0.7        # pente maximale (m/m) entre deux points du trajet d'errance
@export var wander_sideways: bool = false        # marche latérale en errance (crabe)
@export var look_min_s: float = 2.0              # repos : délai minimal entre deux « regards autour »
@export var look_max_s: float = 5.0              # idem, maximal ; <= 0 : le monstre ne regarde jamais autour
@export var look_turn_deg: float = 120.0         # écart maximal d'un regard autour (degrés)
