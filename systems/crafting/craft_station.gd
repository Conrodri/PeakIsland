# Rôle : établi / autel / magasin ; ouvre l'interface commune d'artisanat et de commerce — ARCHI §12.
# Exécution : les deux ; interact_local côté client.
# T0 : squelette ; rempli par T13.
class_name CraftStation
extends Interactable

@export var station: StringName              # ouvre l'interface de commerce/artisanat sur cette station
