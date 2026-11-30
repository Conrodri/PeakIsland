# Rôle : bus d'événements (autoload Events) — ARCHI §4.1, §6. Aucune logique de jeu ; seul état : l'ensemble des
# panneaux qui bloquent le curseur (set_ui_blocking), agrégé en un booléen pour ui_blocking_changed.
# Exécution : game_event sur le SERVEUR uniquement ; signaux d'interface sur le CLIENT uniquement.
extends Node

# --- Flux gameplay : SERVEUR uniquement (voir catalogue §6) ---
signal game_event(event: StringName, peer_id: int, payload: Dictionary)

# --- Signaux locaux d'interface : CLIENT uniquement ---
signal toast(text: String)
signal interact_target_changed(target: Interactable)          # null = plus de cible
signal dialogue_open_requested(npc: NPC, dialogue: DialogueDef)
signal dialogue_closed
signal trade_open_requested(station_id: StringName, station_net_id: StringName)
signal ui_blocking_changed(blocking: bool)                    # vrai = curseur libre, entrées gameplay coupées ; émis
                                                              # par set_ui_blocking quand l'agrégat change, jamais directement
signal card_obtained_local(card_id: StringName, count: int)
signal quest_log_changed
signal death_screen_requested(options: Dictionary)           # voir §8.2
signal death_screen_closed                                   # réapparition reçue : l'écran de mort se ferme (§8.2)
signal respawn_refused(text: String)                         # demande de réapparition refusée ou différée (§8.2)
signal book_completed_local                                  # le joueur local vient de compléter son livre (§9.3)
signal target_changed(target: Node3D)                        # cible du joueur local (§11.1) ; null = plus de cible
signal ui_close_requested                                    # Échap : tout panneau à curseur libre ouvert se ferme (§8.1)
signal options_open_requested                                # ouvrir le menu Options


var _ui_blockers: Dictionary = {}                            # source (StringName) → true : panneaux ouverts qui bloquent


## CLIENT. Un panneau à curseur libre s'ouvre (blocking vrai) ou se ferme (faux), sous un nom de source qui lui
## est propre (&"book_ui", &"dialogue", &"options"…). Idempotent. ui_blocking_changed n'est émis que quand
## l'agrégat change : deux panneaux empilés, le premier fermé ne débloque pas.
func set_ui_blocking(source: StringName, blocking: bool) -> void:
	if source == &"":
		push_error("Events.set_ui_blocking : source vide")
		return
	var before := is_ui_blocking()
	if blocking:
		_ui_blockers[source] = true
	else:
		_ui_blockers.erase(source)
	var after := is_ui_blocking()
	if after != before:
		ui_blocking_changed.emit(after)


## CLIENT. Vrai tant qu'au moins une source bloque (état initial des nœuds créés après l'ouverture d'un panneau).
func is_ui_blocking() -> bool:
	return not _ui_blockers.is_empty()


## CLIENT. Oublie toutes les sources (fin de session : le HUD et ses panneaux sont libérés ; lanceur de tests).
func clear_ui_blocking() -> void:
	var before := is_ui_blocking()
	_ui_blockers.clear()
	if before:
		ui_blocking_changed.emit(false)


## SERVEUR. Émet game_event. Appelé hors serveur : erreur journalisée, rien n'est émis.
func emit_game(event: StringName, peer_id: int, payload: Dictionary = {}) -> void:
	if not Net.is_server():
		push_error("Events.emit_game('%s', %d) appelé hors serveur : ignoré" % [event, peer_id])
		return
	game_event.emit(event, peer_id, payload)
