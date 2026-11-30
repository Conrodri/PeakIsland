# Rôle : registre des objets du monde (id → nœud) et état persistant de ces objets (blé récolté, etc.) — ARCHI §4.5.
# Exécution : les deux ; set_state est SERVEUR (diffusé à tous les pairs ; instantané complet envoyé à chaque
# nouveau client à sa connexion).
extends Node

signal state_changed(id: StringName, value: Variant)

var _nodes: Dictionary = {}    # StringName → Node
var _states: Dictionary = {}   # StringName → Variant


func _ready() -> void:
	Net.peer_joined.connect(_on_peer_joined)


## Chemin relatif au nœud World (ancêtre, sinon Game.get_world()) ; à défaut, relatif à la racine du sous-arbre
## du nœud (hors du monde réel : tests, scènes isolées). Stable sur tous les pairs.
func id_for(node: Node) -> StringName:
	if node == null:
		push_error("WorldState.id_for : nœud nul")
		return &""
	var base: Node = node
	while base != null and not (base is World):
		base = base.get_parent()
	if base == null:
		base = Game.get_world()
		if base != null and not base.is_ancestor_of(node):
			base = null
	if base == null:
		push_warning("WorldState.id_for : '%s' hors de World, chemin relatif à la racine de son sous-arbre" % node.name)
		base = node
		while base.get_parent() != null:
			base = base.get_parent()
	if base == node:
		push_error("WorldState.id_for : '%s' est la racine, aucun chemin relatif possible" % node.name)
		return &""
	var parts: PackedStringArray = []
	var n: Node = node
	while n != base:
		parts.append(String(n.name))
		n = n.get_parent()
	parts.reverse()
	return StringName("/".join(parts))


func register(id: StringName, node: Node) -> void:
	if id == &"" or node == null:
		push_error("WorldState.register : id vide ou nœud nul")
		return
	var existing: Variant = _nodes.get(id)
	if existing != null and is_instance_valid(existing) and existing != node:
		push_error("WorldState.register : id '%s' déjà pris par '%s'" % [id, (existing as Node).name])
		return
	_nodes[id] = node


func unregister(id: StringName) -> void:
	_nodes.erase(id)


## null si non chargé.
func find(id: StringName) -> Node:
	var n: Variant = _nodes.get(id)
	if n == null:
		return null
	if not is_instance_valid(n):
		_nodes.erase(id)
		return null
	return n as Node


func get_state(id: StringName, default: Variant = null) -> Variant:
	return _states.get(id, default)


## SERVEUR ; diffusé à tous + instantané à la connexion.
func set_state(id: StringName, value: Variant) -> void:
	if not Net.is_server():
		push_error("WorldState.set_state('%s') appelé hors serveur : ignoré" % id)
		return
	if id == &"":
		push_error("WorldState.set_state : id vide")
		return
	_cl_set_state.rpc(id, value)


## Vide l'état persistant, sans signal (les objets du monde sont déjà libérés). Appelé par Net à l'ouverture et à
## la fermeture de chaque session : une session ne voit jamais l'état de la précédente. Les nœuds enregistrés
## (_nodes) se désinscrivent d'eux-mêmes en sortant de l'arbre.
func clear() -> void:
	_states.clear()


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for id: StringName in _states:
		d[String(id)] = _states[id]
	return d


## Remplace tout l'état ; émet state_changed pour chaque valeur ajoutée, modifiée ou retirée (null).
func from_dict(d: Dictionary) -> void:
	var old: Dictionary = _states
	_states = {}
	for key: Variant in d:
		_states[StringName(str(key))] = d[key]
	for id: StringName in _states:
		if not old.has(id) or old[id] != _states[id]:
			state_changed.emit(id, _states[id])
	for id: StringName in old:
		if not _states.has(id):
			state_changed.emit(id, null)


func _on_peer_joined(peer_id: int, _info: Dictionary) -> void:
	if not Net.is_server() or peer_id == Net.local_id():
		return
	_cl_snapshot.rpc_id(peer_id, to_dict())


@rpc("authority", "call_local", "reliable")
func _cl_set_state(id: StringName, value: Variant) -> void:
	_states[id] = value
	state_changed.emit(id, value)


# Volontairement sans call_local : le serveur envoie l'instantané aux autres pairs seulement (il détient déjà l'état).
@rpc("authority", "reliable")
func _cl_snapshot(d: Dictionary) -> void:
	from_dict(d)
