# Rôle : classe de base des actions (dialogues, récompenses de quête) — ARCHI §5.2.
# Exécution : serveur ; sous-classes dans core/defs/actions/.
# Atomicité : une liste d'actions (choix de dialogue, récompenses d'une quête) ne s'exécute que si TOUTES passent
# can_execute ; execute_all pré-vérifie la liste entière puis exécute, et s'arrête au premier échec.
class_name Action
extends Resource


## SERVEUR. Vrai si execute(player) réussira entièrement maintenant (aucun effet). À surcharger par les actions
## qui peuvent échouer (livre plein, carte manquante, hors dialogue) ; une donnée invalide est journalisée ici.
func can_execute(_player: Player) -> bool:
	return true


## SERVEUR. Cartes que l'action ajoutera au livre (card_id → exemplaires) ; vide par défaut. all_can_execute les
## cumule sur toute la liste pour vérifier la place de l'ensemble.
func card_wants() -> Dictionary:
	return {}


## SERVEUR. Vrai si l'action a eu lieu. À surcharger ; appelée seulement après can_execute vrai.
func execute(_player: Player) -> bool:
	return true


## Garde commune des méthodes SERVEUR des actions : vrai sur le serveur ; sinon push_error « <Classe>.<what> appelée
## hors serveur » et faux.
func _check_server(what: StringName) -> bool:
	if Net.is_server():
		return true
	push_error("%s.%s appelée hors serveur" % [get_script().get_global_name(), what])
	return false


## SERVEUR. Vrai si chaque action de la liste peut s'exécuter (une action nulle est une erreur de données).
## context nomme la liste dans les messages (« quête 'x' », « choix 0 du nœud 'start' »).
static func all_can_execute(list: Array[Action], player: Player, context: String) -> bool:
	for a: Action in list:
		if a == null:
			push_error("Action : action nulle dans %s" % context)
			return false
		if not a.can_execute(player):
			return false
	# La place est vérifiée action par action ci-dessus ; plusieurs dons se disputent les mêmes emplacements.
	var wants: Dictionary = {}
	var gives := 0
	for a: Action in list:
		for card_id: StringName in a.card_wants():
			wants[card_id] = int(wants.get(card_id, 0)) + int(a.card_wants()[card_id])
			gives += 1
	if gives > 1 and not player.book.can_hold(wants):
		push_warning("Action : le livre du joueur %d n'a pas la place pour toutes les cartes de %s" % [player.peer_id, context])
		return false
	return true


## SERVEUR. Pré-vérifie toute la liste (all_can_execute) puis l'exécute ; faux sans rien exécuter si une action
## ne peut pas avoir lieu. Une action qui échoue malgré sa pré-vérification (deux actions concurrentes sur la même
## place du livre, par ex.) arrête la liste : erreur journalisée, les actions déjà faites restent faites.
static func execute_all(list: Array[Action], player: Player, context: String) -> bool:
	if not all_can_execute(list, player, context):
		return false
	for i in range(list.size()):
		if not list[i].execute(player):
			push_error("Action : l'action %d (%s) de %s a échoué après sa pré-vérification, actions suivantes annulées"
					% [i, list[i].get_script().resource_path.get_file(), context])
			return false
	return true
