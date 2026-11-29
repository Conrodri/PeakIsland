# Rôle : condition de contexte (heure, site, zone) lue dans Game.get_context ; un champ vide est indifférent — ARCHI §5.2, §6.1.
# Exécution : serveur (validation) et client (affichage). Corps rempli par T7.
class_name ContextCondition
extends Condition

enum TimeOfDay { ANY, DAY, NIGHT }

@export var time: TimeOfDay = TimeOfDay.ANY
@export var site: StringName     # &"" = indifférent
@export var area: StringName     # &"" = indifférent


func _is_met(player: Player) -> bool:
	return false
