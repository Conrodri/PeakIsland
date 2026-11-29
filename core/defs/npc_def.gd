# Rôle : schéma d'un PNJ (le rôle est une donnée, pas une classe) — ARCHI §5.3.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name NPCDef
extends Resource

@export var id: StringName
@export var display_name: String
@export var role: StringName        # &"tavernkeeper" &"villager" &"adventurer" &"smuggler" &"cook" &"vendor"
@export var dialogue_id: StringName
@export var visual: PackedScene     # scène de visuals/characters/
@export var tint: Color = Color.WHITE
