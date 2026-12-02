# Rôle : recherche de la cible d'interaction du joueur local, touche E, choix de dialogue — ARCHI §12, §13.
# Exécution : recherche et demandes côté CLIENT, validation et effets côté SERVEUR.
class_name Interactor
extends Node3D

const FACING_MIN_DOT := 0.2           # une cible doit être au moins à peu près devant le joueur (client, confort)

## CLIENT propriétaire : réponse du serveur à chaque request_dialogue_choice. node_id = nœud courant du serveur
## pour ce PNJ (le `next` du choix s'il est accepté, l'ancien nœud s'il est refusé, &"" = dialogue terminé).
signal dialogue_synced(npc_net_id: StringName, node_id: StringName, accepted: bool)

var _player: Player
var _target: Interactable
var _hint_target: Interactable        # objet le plus proche devant le joueur, même non interactif (indice d'invite)
var _ui_blocking: bool = false
var _session_npc: StringName = &""    # SERVEUR : PNJ avec lequel ce joueur est en dialogue
var _session_node: StringName = &""   # SERVEUR : nœud de dialogue courant
var _trade_station: StringName = &""  # SERVEUR : magasin ouvert par OpenTradeAction pendant cette session


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		push_error("Interactor : le parent n'est pas un Player")
		return
	_ui_blocking = Events.is_ui_blocking()
	Events.ui_blocking_changed.connect(_on_ui_blocking_changed)


func _process(_delta: float) -> void:
	if _player == null:
		return
	if Net.is_server() and _session_npc != &"":
		_check_session()
	if not _player.is_local():
		return
	if _ui_blocking:
		_set_target(null)
		_hint_target = null
		return
	var found := _find_targets(_facing())
	_set_target(found[0])
	_hint_target = found[1]


## Cible courante du joueur local.
func get_target() -> Interactable:
	return _target


## Objet le plus proche à portée et devant le joueur local, même non interactif (can_interact faux) ; null si
## aucun. Sert à afficher son get_prompt comme indice (« Il faut une Canne à pêche équipée »).
func get_hint_target() -> Interactable:
	return _hint_target


## CLIENT : touche E.
func request_interact() -> void:
	if _player == null or _target == null or not is_instance_valid(_target):
		return
	var target := _target
	if not target.can_interact(_player):
		return
	# interact_local ouvre en général une interface (dialogue, commerce) : ui_blocking_changed vide alors _target
	# de façon synchrone. La demande serveur part donc de la cible capturée avant l'appel (bogue vu en G2).
	target.interact_local(_player)
	_req_interact.rpc_id(1, target.net_id)


## CLIENT : un choix de dialogue (index dans DialogueNode.choices, non filtré). Réponse : dialogue_synced.
func request_dialogue_choice(npc_net_id: StringName, node_id: StringName, choice: int) -> void:
	_req_dialogue_choice.rpc_id(1, npc_net_id, node_id, choice)


## CLIENT : le joueur ferme sa fenêtre de dialogue / de commerce ; le serveur ferme la session (end_dialogue).
func request_end_dialogue() -> void:
	if _player == null:
		return
	_req_end_dialogue.rpc_id(1)


## CLIENT propriétaire : émise par le serveur après chaque choix de dialogue (voir dialogue_synced).
@rpc("authority", "call_local", "reliable")
func _cl_dialogue_synced(npc_net_id: StringName, node_id: StringName, accepted: bool) -> void:
	dialogue_synced.emit(npc_net_id, node_id, accepted)


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or not _player.is_local() or _ui_blocking:
		return
	if event.is_action_pressed(&"interact"):
		request_interact()
		get_viewport().set_input_as_handled()


func _on_ui_blocking_changed(blocking: bool) -> void:
	_ui_blocking = blocking
	if blocking:
		_set_target(null)


func _set_target(t: Interactable) -> void:
	if t == _target:
		return
	_target = t
	Events.interact_target_changed.emit(t)


## En un seul parcours du groupe, à portée et devant le joueur (forward = _facing()) : [objet le plus proche dont
## can_interact est vrai (la cible), objet le plus proche même non interactif (l'indice)] ; null si aucun.
func _find_targets(forward: Vector3) -> Array[Interactable]:
	var usable: Interactable = null
	var usable_d := INF
	var nearest: Interactable = null
	var nearest_d := INF
	for n: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var it := n as Interactable
		if it == null or not it.is_inside_tree():
			continue
		var offset := it.global_position - _player.global_position
		var d := offset.length()
		if d > it.max_distance or (d >= nearest_d and d >= usable_d):
			continue
		offset.y = 0.0
		if offset.length() > 0.001 and forward.dot(offset.normalized()) < FACING_MIN_DOT:
			continue
		if d < nearest_d:
			nearest = it
			nearest_d = d
		if d < usable_d and it.can_interact(_player):
			usable = it
			usable_d = d
	return [usable, nearest]


## Direction horizontale du regard (vecteur unitaire). Seul le lacet de la caméra compte : l'inclinaison est ignorée
## (le vecteur de visée y mis à 0 puis normalisé donne exactement (-sin lacet, -cos lacet)), donc ni raycast ni
## recalage du rig. Sans caméra active (joueur pas encore prêt), l'avant du joueur.
func _facing() -> Vector3:
	var rig := _player.camera_rig
	var dir: Vector3 = -rig.get_yaw_basis().z if rig != null and rig.is_active() else -_player.global_basis.z
	dir.y = 0.0
	return dir.normalized()


# --- SERVEUR -------------------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _req_interact(target_net_id: StringName) -> void:
	if not Net.accept_owner_request(_owner_id(), "Interactor._req_interact"):
		return
	_server_interact(target_net_id)


@rpc("any_peer", "call_local", "reliable")
func _req_end_dialogue() -> void:
	if not Net.accept_owner_request(_owner_id(), "Interactor._req_end_dialogue"):
		return
	end_dialogue()


@rpc("any_peer", "call_local", "reliable")
func _req_dialogue_choice(npc_net_id: StringName, node_id: StringName, choice: int) -> void:
	if not Net.accept_owner_request(_owner_id(), "Interactor._req_dialogue_choice"):
		return
	_server_dialogue_choice(npc_net_id, node_id, choice)


## Pair du joueur parent ; 0 sans Player parent (toute demande est alors refusée).
func _owner_id() -> int:
	return _player.peer_id if _player != null else 0


## SERVEUR : valide (joueur vivant, cible connue, distance, can_interact) puis interact_server. Vrai si exécutée.
func _server_interact(target_net_id: StringName) -> bool:
	if not Net.is_server():
		return false
	var target := _validated_target(target_net_id, "interaction")
	if target == null:
		return false
	target.interact_server(_player)
	return true


## SERVEUR : applique le choix (voir _apply_dialogue_choice) puis renvoie au seul propriétaire le nœud courant
## du serveur pour ce PNJ, accepté ou non : l'interface s'y recale. Vrai si exécuté.
func _server_dialogue_choice(npc_net_id: StringName, node_id: StringName, choice: int) -> bool:
	if not Net.is_server():
		return false
	if _player == null:
		push_error("Interactor._server_dialogue_choice : aucun Player parent")
		return false
	var ok := _apply_dialogue_choice(npc_net_id, node_id, choice)
	var current: StringName = _session_node if _session_npc == npc_net_id else &""
	_cl_dialogue_synced.rpc_id(_player.peer_id, npc_net_id, current, ok)
	return ok


## SERVEUR : revérifie proximité, session et conditions, exécute les actions (toutes ou aucune, Action.execute_all),
## avance la session, émet dialogue_choice. Vrai si exécuté ; sur refus, la session reste sur son nœud.
func _apply_dialogue_choice(npc_net_id: StringName, node_id: StringName, choice: int) -> bool:
	if not Net.is_server():
		return false
	var target := _validated_target(npc_net_id, "choix de dialogue")
	if target == null:
		return false
	var npc := target as NPC
	if npc == null:
		push_warning("Interactor : choix de dialogue refusé, '%s' n'est pas un PNJ" % npc_net_id)
		return false
	if _session_npc != npc_net_id or _session_node != node_id:
		push_warning("Interactor : choix hors dialogue en cours du joueur %d (pnj '%s', nœud '%s' ; session '%s', '%s')"
				% [_player.peer_id, npc_net_id, node_id, _session_npc, _session_node])
		return false
	var def := npc.get_def()
	if def == null:
		push_warning("Interactor : choix refusé, PNJ '%s' sans définition" % npc_net_id)
		return false
	var dialogue := Db.dialogue(def.dialogue_id)
	if dialogue == null:
		push_warning("Interactor : choix refusé, dialogue '%s' du PNJ '%s' introuvable" % [def.dialogue_id, def.id])
		return false
	var node := dialogue.get_node_by_id(node_id)
	if node == null:
		push_warning("Interactor : choix refusé, nœud '%s' absent du dialogue '%s'" % [node_id, dialogue.id])
		return false
	if choice < 0 or choice >= node.choices.size() or node.choices[choice] == null:
		push_warning("Interactor : choix %d invalide au nœud '%s'" % [choice, node_id])
		return false
	var picked: DialogueChoice = node.choices[choice]
	if not Condition.all_met(picked.conditions, _player):
		push_warning("Interactor : choix %d du nœud '%s' refusé au joueur %d, conditions non remplies"
				% [choice, node_id, _player.peer_id])
		return false
	var context := "choix %d du nœud '%s' (dialogue '%s')" % [choice, node_id, dialogue.id]
	if not Action.execute_all(picked.actions, _player, context):
		push_warning("Interactor : %s refusé au joueur %d, une action ne peut pas avoir lieu" % [context, _player.peer_id])
		return false
	_session_node = picked.next
	# Un choix qui ouvre un magasin (OpenTradeAction → set_trade_station) garde le PNJ comme « vendeur en cours »
	# (session sans nœud : plus aucun choix accepté) jusqu'à end_dialogue() ou la prochaine interaction.
	if picked.next == &"" and _trade_station == &"":
		_session_npc = &""
	Events.emit_game(&"dialogue_choice", _player.peer_id, {"npc_id": def.id, "node_id": node_id, "choice": choice})
	return true


## SERVEUR : ferme la session si le joueur est mort, si son PNJ a disparu (libéré, tronçon déchargé) ou s'il s'en
## est éloigné (max_distance + marge).
func _check_session() -> void:
	if _player.health != null and _player.health.is_dead():
		end_dialogue()
		return
	var npc := WorldState.find(_session_npc) as Interactable
	if npc == null:
		push_warning("Interactor : PNJ '%s' disparu, session du joueur %d fermée" % [_session_npc, _player.peer_id])
		end_dialogue()
		return
	if not npc.in_reach(_player.global_position):
		end_dialogue()


## SERVEUR : ferme la session de dialogue / de commerce de ce joueur (magasin compris).
func end_dialogue() -> void:
	if not Net.is_server():
		push_error("Interactor.end_dialogue appelé hors serveur")
		return
	_session_npc = &""
	_session_node = &""
	_trade_station = &""


## SERVEUR : net_id (WorldState) du PNJ avec lequel ce joueur est en dialogue ; &"" hors dialogue.
## Valable pendant l'exécution des actions d'un choix (OpenTradeAction : le magasin est ce PNJ).
func get_dialogue_npc_id() -> StringName:
	return _session_npc


## SERVEUR : enregistre le magasin (RecipeDef.station) ouvert par le choix de dialogue en cours ; appelée par
## OpenTradeAction. Le Crafter n'accepte un achat au PNJ de la session que pour ce magasin. Effacé par
## end_dialogue et begin_dialogue.
func set_trade_station(station: StringName) -> void:
	if not Net.is_server():
		push_error("Interactor.set_trade_station('%s') appelé hors serveur" % station)
		return
	if _session_npc == &"" or station == &"":
		push_error("Interactor.set_trade_station('%s') : aucune session de dialogue ou station vide" % station)
		return
	_trade_station = station


## SERVEUR : magasin ouvert par le dialogue en cours (set_trade_station) ; &"" sinon.
func get_trade_station() -> StringName:
	return _trade_station


## SERVEUR : ouvre (ou rouvre) la session de dialogue de ce joueur avec le PNJ npc_net_id (WorldState), sur le
## nœud start_node ; les choix suivants (request_dialogue_choice) sont validés contre cette session. Le magasin
## d'une session précédente est oublié. Appelée par NPC.interact_server après validation de l'interaction.
func begin_dialogue(npc_net_id: StringName, start_node: StringName) -> void:
	if not Net.is_server():
		push_error("Interactor.begin_dialogue('%s', '%s') appelé hors serveur" % [npc_net_id, start_node])
		return
	if npc_net_id == &"" or start_node == &"":
		push_error("Interactor.begin_dialogue : PNJ ('%s') ou nœud ('%s') vide" % [npc_net_id, start_node])
		return
	_session_npc = npc_net_id
	_session_node = start_node
	_trade_station = &""


## SERVEUR : cible validée (joueur vivant, objet connu, à portée, can_interact) ; null + avertissement sinon.
func _validated_target(target_net_id: StringName, what: String) -> Interactable:
	if _player == null:
		push_error("Interactor : %s sur '%s' refusée, aucun Player parent" % [what, target_net_id])
		return null
	if _player.health != null and _player.health.is_dead():
		push_warning("Interactor : %s refusée, joueur %d mort" % [what, _player.peer_id])
		return null
	var target := WorldState.find(target_net_id) as Interactable
	if target == null:
		push_warning("Interactor : %s sur objet inconnu '%s'" % [what, target_net_id])
		return null
	if not target.in_reach(_player.global_position):
		push_warning("Interactor : %s refusée, '%s' hors de portée" % [what, target_net_id])
		return null
	if not target.can_interact(_player):
		push_warning("Interactor : %s refusée au joueur %d, '%s' n'accepte pas l'interaction (can_interact faux)"
				% [what, _player.peer_id, target_net_id])
		return null
	return target
