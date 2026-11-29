# Rôle : bus d'événements (autoload Events) — ARCHI §4.1, §6. Aucune logique.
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
signal ui_blocking_changed(blocking: bool)                    # vrai = curseur libre, entrées gameplay coupées
signal card_obtained_local(card_id: StringName, count: int)
signal quest_log_changed
signal death_screen_requested(options: Dictionary)           # voir §8.2
signal death_screen_closed
signal book_completed_local                                  # le joueur local vient de compléter son livre (§9.3)
signal target_changed(target: Node3D)                        # cible du joueur local (§11.1) ; null = plus de cible
signal ui_close_requested                                    # Échap : tout panneau à curseur libre ouvert se ferme (§8.1)
signal options_open_requested                                # ouvrir le menu Options


## SERVEUR. Émet game_event. Appelé hors serveur : erreur journalisée, rien n'est émis.
func emit_game(event: StringName, peer_id: int, payload: Dictionary = {}) -> void:
	if not Net.is_server():
		push_error("Events.emit_game('%s', %d) appelé hors serveur : ignoré" % [event, peer_id])
		return
	game_event.emit(event, peer_id, payload)
