# Rôle : PNJ posé dans une scène de site ; interaction = ouverture de son dialogue — ARCHI §13.
# Exécution : les deux (non répliqué : chargé à l'identique sur chaque pair).
class_name NPC
extends Interactable

@export var npc_id: StringName               # la définition vient de Db.npc(npc_id)

@onready var _visual: Node3D = $Visual
@onready var _name_label: Label3D = $NameLabel


func _ready() -> void:
	var def := get_def()
	if def == null:
		return
	prompt = "Parler à %s" % def.display_name
	_name_label.text = def.display_name
	if def.visual == null:
		push_error("NPC '%s' : NPCDef sans visuel" % npc_id)
		return
	var instance := def.visual.instantiate()
	_visual.add_child(instance)
	_tint(instance, def.tint)
	_play_idle(instance)


## Repos : s'il y a un AnimationPlayer avec idle, la joue en boucle avec un décalage de départ aléatoire.
func _play_idle(root: Node) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or not ap.has_animation(&"idle"):
		return
	var idle := ap.get_animation(&"idle")
	idle.loop_mode = Animation.LOOP_LINEAR
	ap.play(&"idle")
	ap.seek(randf() * idle.length, true)


func get_def() -> NPCDef:
	return Db.npc(npc_id)


## Client : ouvre l'interface de dialogue (le parcours du texte est local).
func interact_local(player: Player) -> void:
	var def := get_def()
	if def == null:
		return
	var dialogue := Db.dialogue(def.dialogue_id)
	if dialogue == null:
		return
	Events.dialogue_open_requested.emit(self, dialogue)


## Serveur : ouvre la session de dialogue du joueur et émet npc_talked.
func interact_server(player: Player) -> void:
	if not Net.is_server():
		return
	var def := get_def()
	if def == null:
		return
	var dialogue := Db.dialogue(def.dialogue_id)
	if dialogue == null:
		return
	if player.interactor == null:
		push_error("NPC '%s' : joueur %d sans Interactor, dialogue non ouvert côté serveur" % [npc_id, player.peer_id])
		return
	player.interactor.begin_dialogue(net_id, dialogue.start)
	Events.emit_game(&"npc_talked", player.peer_id, {"npc_id": def.id})


## Multiplie la couleur de chaque surface par la teinte (matériaux dupliqués, jamais partagés).
func _tint(root: Node, tint: Color) -> void:
	if tint == Color.WHITE:
		return
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var src: Material = mi.get_active_material(s)
			var mat: StandardMaterial3D
			if src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				mat = StandardMaterial3D.new()
			mat.albedo_color = mat.albedo_color * tint
			mi.set_surface_override_material(s, mat)
