# Rôle : établi / autel / magasin ; ouvre l'interface commune d'artisanat et de commerce — ARCHI §12.
# Exécution : les deux ; interact_local côté client. Aucune logique serveur : le Crafter revérifie la proximité.
class_name CraftStation
extends Interactable

@export var station: StringName              # ouvre l'interface de commerce/artisanat sur cette station


func _init() -> void:
	prompt = "Utiliser"


## Client propriétaire : demande l'ouverture de l'interface (TradeUI l'écoute).
func interact_local(player: Player) -> void:
	if station == &"":
		push_error("CraftStation '%s' : station vide, interface non ouverte" % net_id)
		return
	Events.trade_open_requested.emit(station, net_id)
