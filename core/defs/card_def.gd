# Rôle : schéma d'une carte (seul objet d'inventaire du jeu) — ARCHI §5.1, CARDS §2.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name CardDef
extends Resource

enum UseMode { NONE, INSTANT, EQUIP }      # NONE = matériau ; INSTANT = exécute effects ; EQUIP = bascule un slot
enum Targeting { NONE, SELF, AIM }         # AIM = point/entité visé par la caméra (visée libre, au réticule, sauf homing)
enum Slot { NONE, WEAPON, HEAD, TORSO, AMULET, BOOTS, BELT, GLOVES }

@export var id: StringName
@export var number: int = -1               # ≥ 0 = carte NUMÉROTÉE (page réservée de ce numéro) ; -1 = carte LIBRE (§9.3)
@export var display_name: String
@export_multiline var description: String
@export var rank: StringName = &"H"
@export var category: StringName = &"special"   # combat, tool, equipment, food, material, special : tri du livre (§9.4)
@export var icon: Texture2D                # facultatif : l'UI sait dessiner une carte sans icône
@export var tags: Array[StringName] = []   # ex. &"weapon", &"axe", &"tool", &"fishing_rod", &"grinder"
@export var stack_max: int = 1             # > 1 interdit si charges > 1 ou lifetime_s > 0
@export var use_mode: UseMode = UseMode.NONE
@export var targeting: Targeting = Targeting.NONE
@export var homing: bool = false           # AIM seulement : vrai = AUTOGUIDÉ sur la cible sélectionnée (tir verrouillé, corps
                                           # seulement, §11.1) ; faux (défaut) = VISÉE LIBRE : le point sous le réticule, la
                                           # cible sélectionnée n'est jamais suivie
@export var range_m: float = 30.0
@export var cooldown_s: float = 0.0
@export var charges: int = 0               # 0 = définitive ; 1 = un exemplaire détruit par usage ; N > 1 = N usages par exemplaire
@export var lifetime_s: float = 0.0        # 0 = sans limite ; sinon la carte disparaît N s après obtention
@export var lifetime_while_equipped: bool = false   # vrai : lifetime_s ne s'écoule que pendant que la carte est équipée
                                                    # (torche : brûle en main) ; rangée, son temps restant est figé
@export var use_conditions: Array[Condition] = []   # toutes requises pour l'usage ; refus = &"conditions"
@export var effects: Array[CardEffect] = []         # peut être vide : « carte-clé »
@export var equip_slot: Slot = Slot.NONE
@export var weapon: WeaponDef              # si equip_slot == WEAPON
@export var stat_mods: Dictionary = {}     # StringName → float, actif tant que la carte est équipée
@export var held_visual: PackedScene       # facultatif : scène de visuals/items/ tenue en main quand la carte est l'arme équipée, ou pendant le geste quand on la lance (§8.3)
