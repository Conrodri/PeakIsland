# Rôle : point de récolte ; émet l'événement gathered (ne donne aucune carte) — ARCHI §12, §6.
# Exécution : les deux ; récolte validée par le SERVEUR, épuisement via WorldState (état = instant Unix de
# réapparition, visible chez tous y compris les joueurs arrivés après). Les cartes viennent des quêtes cachées.
class_name GatherNode
extends Interactable

@export var kind: StringName                 # &"wheat", &"goujon"…
@export var required_tool_tag: StringName    # &"" = à mains nues ; sinon tag d'une carte ÉQUIPÉE
@export var conditions: Array[Condition] = []   # ex. ContextCondition(NIGHT) pour le champignon lunaire
@export var duration_s: float = 0.0          # 0 = instantané ; sinon le joueur doit rester à portée
@export var respawn_s: float = 60.0          # 0 = inépuisable (lac)

const HIDDEN_RULE_TEXT := "Rien à récolter ici pour l'instant."   # évasif : ne dévoile ni l'heure ni la règle
const REFRESH_MARGIN_S := 0.05

var _sessions: Dictionary = {}      # SERVEUR : peer_id → {"player": Player, "elapsed": float}


func _init() -> void:
	prompt = "Récolter"


func _ready() -> void:
	set_process(false)
	WorldState.state_changed.connect(_on_state_changed)
	_refresh_visual()


## Vrai tant que le point est épuisé (instant de réapparition dans le futur du temps serveur).
func is_exhausted() -> bool:
	if respawn_s <= 0.0 or net_id == &"":
		return false
	return float(WorldState.get_state(net_id, 0.0)) > Game.server_time()


func get_prompt(player: Player) -> String:
	if is_exhausted():
		return HIDDEN_RULE_TEXT
	if not _has_tool(player):
		return "Il faut %s équipé" % Crafter.card_names_for_tag(required_tool_tag)
	if not Condition.all_met(conditions, player):
		return HIDDEN_RULE_TEXT
	return prompt


## Évaluée sur le client (affichage) et sur le serveur (validation) : point disponible, outil équipé, conditions.
func can_interact(player: Player) -> bool:
	if player == null:
		return false
	return not is_exhausted() and _has_tool(player) and Condition.all_met(conditions, player)


## Serveur, après validation : récolte immédiate, ou début d'une session (le joueur doit rester à portée).
func interact_server(player: Player) -> void:
	if not Net.is_server():
		return
	if not can_interact(player):
		push_warning("GatherNode '%s' : récolte refusée au joueur %d" % [net_id, player.peer_id if player != null else 0])
		return
	if duration_s <= 0.0:
		_complete(player)
		return
	if _sessions.has(player.peer_id):
		return
	_sessions[player.peer_id] = {"player": player, "elapsed": 0.0}
	set_process(true)


func _process(delta: float) -> void:
	if not Net.is_server():
		set_process(false)
		return
	for peer_id: int in _sessions.keys():
		var s: Dictionary = _sessions[peer_id]
		var player := s["player"] as Player
		var why := _interruption(player)
		if why != "":
			_sessions.erase(peer_id)
			if is_instance_valid(player):
				Game.notify(peer_id, "Récolte interrompue.")
			push_warning("GatherNode '%s' : récolte du joueur %d annulée (%s)" % [net_id, peer_id, why])
			continue
		s["elapsed"] = float(s["elapsed"]) + delta
		if float(s["elapsed"]) >= duration_s:
			_sessions.erase(peer_id)
			_complete(player)
	if _sessions.is_empty():
		set_process(false)


## Raison d'annuler une session en cours (vide = continuer).
func _interruption(player: Player) -> String:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return "joueur absent"
	if player.health != null and player.health.is_dead():
		return "joueur mort"
	if player.global_position.distance_to(global_position) > max_distance + Interactor.SERVER_DISTANCE_MARGIN:
		return "joueur éloigné"
	if not can_interact(player):
		return "récolte devenue impossible"
	return ""


## SERVEUR : épuise le point (si non inépuisable) puis émet gathered.
func _complete(player: Player) -> void:
	if respawn_s > 0.0:
		WorldState.set_state(net_id, Game.server_time() + respawn_s)
	var tool_card := _tool_card(player)
	var tags: Array[StringName] = player.equipment.get_tags() if player.equipment != null else []
	Events.emit_game(&"gathered", player.peer_id, {
		"kind": kind, "node_id": net_id, "tool_card": tool_card, "tags": tags})


func _has_tool(player: Player) -> bool:
	if required_tool_tag == &"":
		return true
	return player != null and _tool_card(player) != &""


## Carte ÉQUIPÉE qui porte required_tool_tag (&"" si aucune, ou si le point se récolte à mains nues).
func _tool_card(player: Player) -> StringName:
	if required_tool_tag == &"" or player == null or player.equipment == null:
		return &""
	for slot: int in CardDef.Slot.values():
		var def := player.equipment.get_card(slot as CardDef.Slot)
		if def != null and def.tags.has(required_tool_tag):
			return def.id
	return &""


func _on_state_changed(id: StringName, _value: Variant) -> void:
	if id == net_id:
		_refresh_visual()


## Cache les enfants 3D tant que le point est épuisé et programme la réapparition visuelle (tous les pairs).
func _refresh_visual() -> void:
	var exhausted := is_exhausted()
	for c: Node in get_children():
		var n3 := c as Node3D
		if n3 != null:
			n3.visible = not exhausted
	if exhausted and is_inside_tree():
		var remaining := float(WorldState.get_state(net_id, 0.0)) - Game.server_time()
		get_tree().create_timer(maxf(remaining, 0.0) + REFRESH_MARGIN_S).timeout.connect(_refresh_visual)
