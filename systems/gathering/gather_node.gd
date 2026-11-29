# Rôle : point de récolte ; émet l'événement gathered (ne donne aucune carte) — ARCHI §12.
# Exécution : les deux ; récolte validée par le SERVEUR, épuisement via WorldState.
# T0 : squelette ; rempli par T13.
class_name GatherNode
extends Interactable

@export var kind: StringName                 # &"wheat", &"goujon"…
@export var required_tool_tag: StringName    # &"" = à mains nues ; sinon tag d'une carte ÉQUIPÉE
@export var conditions: Array[Condition] = []   # ex. ContextCondition(NIGHT) pour le champignon lunaire
@export var duration_s: float = 0.0          # 0 = instantané ; sinon le joueur doit rester à portée
@export var respawn_s: float = 60.0          # 0 = inépuisable (lac)
