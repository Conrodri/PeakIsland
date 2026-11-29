# Rôle : point d'accès unique du livre et des effets de carte aux services de Game (apparition d'entités,
# recherche d'entité par net_id, monde). Les tests y branchent des doublures ; en jeu, tout passe à Game.
# Exécution : serveur (appelé par Book et par les CardEffect).
class_name CardServices
extends RefCounted

# Doublures de test : Callable vide = service réel de Game. Les tests les remettent à vide (reset()).
static var spawn_override: Callable = Callable()    # func(scene_path: String, xform: Transform3D, params: Dictionary) -> Node
static var entity_override: Callable = Callable()   # func(net_id: int) -> Node
static var world_override: Callable = Callable()    # func() -> World


## Game.spawn_entity, ou la doublure de test.
static func spawn_entity(scene_path: String, xform: Transform3D, params: Dictionary) -> Node:
	if spawn_override.is_valid():
		return spawn_override.call(scene_path, xform, params) as Node
	return Game.spawn_entity(scene_path, xform, params)


## Game.get_entity, ou la doublure de test. null si absente.
static func get_entity(net_id: int) -> Node:
	if entity_override.is_valid():
		return entity_override.call(net_id) as Node
	return Game.get_entity(net_id)


## Game.get_world, ou la doublure de test.
static func get_world() -> World:
	if world_override.is_valid():
		return world_override.call() as World
	return Game.get_world()


## TESTS : retire toutes les doublures.
static func reset() -> void:
	spawn_override = Callable()
	entity_override = Callable()
	world_override = Callable()
