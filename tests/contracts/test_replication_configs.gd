# Rôle : contrat de réplication — chaque scène répliquée (joueur, monstres, projectiles, dangers) porte, dès
# l'instanciation et AVANT add_child, une replication_config non vide sur chacun de ses MultiplayerSynchronizer.
# Un synchroniseur sans propriété (ou configuré trop tard chez un client) donne « props.is_empty() » au moteur.
# Exécution : lanceur de tests headless.
extends TestCase

const SCENES: Array[String] = [
	"res://systems/player/player.tscn",
	"res://systems/monsters/monster_base.tscn",
	"res://systems/monsters/cyclope/cyclope.tscn",
	"res://systems/monsters/feu_follet/feu_follet.tscn",
	"res://systems/monsters/golem_de_pierre/golem_de_pierre.tscn",
	"res://systems/monsters/loup/loup.tscn",
	"res://systems/monsters/monstre_arbre/monstre_arbre.tscn",
	"res://systems/monsters/pantin/pantin.tscn",
	"res://systems/combat/projectiles/pebble.tscn",
	"res://systems/combat/projectiles/sling_stone.tscn",
	"res://systems/combat/projectiles/net.tscn",
	"res://systems/combat/projectiles/fireball.tscn",
	"res://systems/combat/projectiles/boulder.tscn",
]


func _synchronizers(n: Node, out: Array[MultiplayerSynchronizer]) -> void:
	if n is MultiplayerSynchronizer:
		out.append(n)
	for c in n.get_children():
		_synchronizers(c, out)


func test_every_synchronizer_has_config_at_instantiation() -> void:
	for path in SCENES:
		var ps := load(path) as PackedScene
		assert_not_null(ps, "scène chargeable : " + path)
		if ps == null:
			continue
		var root := ps.instantiate()
		var syncs: Array[MultiplayerSynchronizer] = []
		_synchronizers(root, syncs)
		assert_true(not syncs.is_empty(), "%s : au moins un MultiplayerSynchronizer" % path)
		for s in syncs:
			var cfg := s.replication_config
			assert_not_null(cfg, "%s : %s a une replication_config avant add_child" % [path, s.name])
			if cfg != null:
				assert_true(not cfg.get_properties().is_empty(), "%s : %s a des propriétés répliquées" % [path, s.name])
		root.free()


func test_no_unlisted_replicated_scene() -> void:
	# Garde-fou : toute scène .tscn de systems/ contenant un MultiplayerSynchronizer doit figurer dans SCENES
	# (ou être héritée d'une scène listée).
	var found: Array[String] = []
	_scan("res://systems", found)
	for path in found:
		var listed := SCENES.has(path)
		if not listed:
			var text := FileAccess.get_file_as_string(path)
			for s in SCENES:
				if text.contains(s):
					listed = true
		assert_true(listed, "%s contient un MultiplayerSynchronizer : l'ajouter à SCENES" % path)


func _scan(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tscn") and FileAccess.get_file_as_string(dir + "/" + f).contains("MultiplayerSynchronizer"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_scan(dir + "/" + d, out)
