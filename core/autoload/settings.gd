# Rôle : réglages du poste, touches remappables (autoload Settings) — ARCHI §4.8.
# Exécution : CLIENT uniquement ; fichier user://settings.cfg (ConfigFile).
# T0b : squelette ; rempli par la tâche Options.
extends Node

signal bindings_changed


## Dans l'ordre d'affichage.
func get_remappable_actions() -> Array[StringName]:
	return []


## Libellé français.
func get_action_label(action: StringName) -> String:
	return ""


## « Clic droit », « Tab », « Maj+Tab »…
func get_binding_text(action: StringName) -> String:
	return ""


## Remplace la touche, applique à InputMap, sauvegarde.
func rebind(action: StringName, event: InputEvent) -> void:
	pass


## Recharge les valeurs de project.godot.
func reset_defaults() -> void:
	pass
