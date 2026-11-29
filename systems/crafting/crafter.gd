# Rôle : composant du joueur qui fabrique, fusionne, achète et vend via les recettes — ARCHI §5.5, §12.
# Exécution : demande CLIENT (request_craft), validation et exécution SERVEUR ; can_craft / refusal_for servent
# aussi à l'interface (copie du livre du propriétaire).
# Opération tout ou rien : tout est vérifié (entrées, outils, conditions, place, station) avant le moindre retrait.
class_name Crafter
extends Node

signal craft_result(recipe_id: StringName, ok: bool, reason: StringName)

const SOURCE := &"craft"                                  # source de card_obtained (ARCHI §6)
const SERVER_DISTANCE_MARGIN := 1.0                       # ARCHI §7.4 : distance serveur ≤ max_distance + 1 m

# Raisons de refus (craft_result.reason ; &"" = succès).
const R_UNKNOWN_RECIPE := &"unknown_recipe"
const R_DEAD := &"dead"
const R_NO_STATION := &"no_station"                      # station introuvable
const R_TOO_FAR := &"too_far"
const R_WRONG_STATION := &"wrong_station"                # la station ne propose pas cette recette
const R_MISSING_INPUTS := &"missing_inputs"
const R_MISSING_TOOL := &"missing_tool"
const R_CONDITIONS := &"conditions"
const R_BOOK_FULL := &"book_full"
const R_ERROR := &"error"                                # donnée ou composant invalide (journalisé)

var _player: Player


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		push_error("Crafter : le parent n'est pas un Player")


## Vrai si le livre du joueur permet la recette maintenant (entrées, outils, conditions, place), proximité de la
## station non comprise. Client (affichage) et serveur.
func can_craft(recipe: RecipeDef) -> bool:
	return refusal_for(recipe) == &""


## Première raison qui empêche la recette (hors proximité de la station), &"" si elle est possible.
func refusal_for(recipe: RecipeDef) -> StringName:
	if recipe == null:
		push_error("Crafter.refusal_for : recette nulle")
		return R_UNKNOWN_RECIPE
	if _player == null or _player.book == null:
		push_error("Crafter.refusal_for('%s') : pas de joueur ou de livre" % recipe.id)
		return R_ERROR
	var book := _player.book
	var needs := _totals(recipe.inputs, recipe.id)
	var gives := _totals(recipe.outputs, recipe.id)
	if needs.is_empty() or gives.is_empty():
		push_error("Crafter : recette '%s' sans entrée ou sans sortie valide" % recipe.id)
		return R_ERROR
	for card_id: StringName in needs:
		if book.count_of(card_id) < int(needs[card_id]):
			return R_MISSING_INPUTS
	for tag: StringName in recipe.tool_tags:
		if not book.has_tag(tag):
			return R_MISSING_TOOL
	if not Condition.all_met(recipe.conditions, _player):
		return R_CONDITIONS
	for card_id: StringName in gives:
		if book.room_for(card_id) < int(gives[card_id]):
			return R_BOOK_FULL
	return &""


## CLIENT : demande la recette. station_net_id = net_id de l'établi (CraftStation) ou du PNJ du magasin.
## Réponse : craft_result chez le propriétaire.
func request_craft(recipe_id: StringName, station_net_id: StringName) -> void:
	_req_craft.rpc_id(1, recipe_id, station_net_id)


## Noms des cartes qui portent le tag (« Canne à pêche ou Canne à pêche v2 ») ; le tag lui-même s'il n'y en a aucune.
static func card_names_for_tag(tag: StringName) -> String:
	var names: Array[String] = []
	for def: CardDef in Db.all_cards():
		if def != null and def.tags.has(tag):
			names.append(def.display_name if def.display_name != "" else String(def.id))
	if names.is_empty():
		return String(tag)
	return " ou ".join(names)


# --- RPC -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _req_craft(recipe_id: StringName, station_net_id: StringName) -> void:
	if not Net.is_server():
		return
	if _player == null:
		push_error("Crafter._req_craft : aucun Player parent")
		return
	if Net.sender_id() != _player.peer_id:
		push_warning("Crafter._req_craft : expéditeur %d n'est pas le propriétaire (joueur %d)"
				% [Net.sender_id(), _player.peer_id])
		return
	var reason := _server_craft(recipe_id, station_net_id)
	if reason != &"":
		push_warning("Crafter : fabrication '%s' refusée au joueur %d (%s)" % [recipe_id, _player.peer_id, reason])
	_cl_craft_result.rpc_id(_player.peer_id, recipe_id, reason == &"", reason)


@rpc("authority", "call_local", "reliable")
func _cl_craft_result(recipe_id: StringName, ok: bool, reason: StringName) -> void:
	craft_result.emit(recipe_id, ok, reason)


# --- SERVEUR -------------------------------------------------------------------------------------

## Revérifie tout, retire les entrées, ajoute les sorties, émet crafted. Renvoie &"" si faite, sinon la raison.
func _server_craft(recipe_id: StringName, station_net_id: StringName) -> StringName:
	if not Net.is_server():
		push_error("Crafter._server_craft('%s') appelé hors serveur" % recipe_id)
		return R_ERROR
	if _player == null:
		push_error("Crafter._server_craft : aucun Player parent")
		return R_ERROR
	var recipe := Db.recipe(recipe_id)
	if recipe == null:
		return R_UNKNOWN_RECIPE
	if _player.health != null and _player.health.is_dead():
		return R_DEAD
	var station_reason := _check_station(recipe, station_net_id)
	if station_reason != &"":
		return station_reason
	var reason := refusal_for(recipe)
	if reason != &"":
		return reason
	var book := _player.book
	var needs := _totals(recipe.inputs, recipe.id)
	var gives := _totals(recipe.outputs, recipe.id)
	for card_id: StringName in needs:
		if not book.remove_card(card_id, int(needs[card_id])):
			push_error("Crafter : retrait de %d '%s' impossible alors que le livre en contient assez (recette '%s')"
					% [int(needs[card_id]), card_id, recipe.id])
			return R_ERROR
	for card_id: StringName in gives:
		var added := book.add_card(card_id, int(gives[card_id]), SOURCE)
		if added != int(gives[card_id]):
			push_error("Crafter : %d/%d '%s' ajoutées malgré la place vérifiée (recette '%s')"
					% [added, int(gives[card_id]), card_id, recipe.id])
			return R_ERROR
	Events.emit_game(&"crafted", _player.peer_id, {"recipe_id": recipe.id, "station": recipe.station})
	return &""


## Proximité et légitimité de la station : établi (CraftStation) de la bonne station, ou PNJ du dialogue en cours
## dont le dialogue ouvre le magasin de la recette.
func _check_station(recipe: RecipeDef, station_net_id: StringName) -> StringName:
	if station_net_id == &"":
		return R_NO_STATION
	var target := WorldState.find(station_net_id) as Interactable
	if target == null:
		return R_NO_STATION
	if _player.global_position.distance_to(target.global_position) > target.max_distance + SERVER_DISTANCE_MARGIN:
		return R_TOO_FAR
	if target is CraftStation:
		return &"" if (target as CraftStation).station == recipe.station else R_WRONG_STATION
	if target is NPC:
		if _player.interactor == null or _player.interactor.get_dialogue_npc_id() != station_net_id:
			return R_WRONG_STATION
		return &"" if _npc_offers(target as NPC, recipe.station) else R_WRONG_STATION
	return R_WRONG_STATION


## Vrai si le dialogue du PNJ contient une OpenTradeAction pour ce magasin.
func _npc_offers(npc: NPC, station: StringName) -> bool:
	var def := npc.get_def()
	if def == null:
		return false
	var dialogue := Db.dialogue(def.dialogue_id)
	if dialogue == null:
		return false
	for node: DialogueNode in dialogue.nodes:
		if node == null:
			continue
		for choice: DialogueChoice in node.choices:
			if choice == null:
				continue
			for action: Action in choice.actions:
				var trade := action as OpenTradeAction
				if trade != null and trade.station_id == station:
					return true
	return false


## Cartes distinctes → quantité totale (entrées ou sorties d'une recette). Une entrée nulle ou de quantité < 1
## est une erreur de données : journalisée, et le résultat est vide.
func _totals(list: Array[CardAmount], recipe_id: StringName) -> Dictionary:
	var out: Dictionary = {}
	for ca: CardAmount in list:
		if ca == null or ca.card_id == &"" or ca.count < 1:
			push_error("Crafter : CardAmount invalide dans la recette '%s'" % recipe_id)
			return {}
		out[ca.card_id] = int(out.get(ca.card_id, 0)) + ca.count
	return out
