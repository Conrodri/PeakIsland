# Rôle : classe de base des actions (dialogues, récompenses de quête) — ARCHI §5.2.
# Exécution : serveur ; sous-classes dans core/defs/actions/.
class_name Action
extends Resource


## SERVEUR. À surcharger.
func execute(player: Player) -> void:
	pass
