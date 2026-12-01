# Rôle : tests du balancement au vent (WindSway + visuals/shaders/wind_sway.gdshader) : remplacement des matériaux,
# cache partagé, maillage importé intact, rien sans vent ni sans affichage, décors végétaux équipés, uniformes globaux.
# Exécution : lanceur de tests headless.
extends TestCase

const VEGETAL: Array[String] = ["tree", "old_oak", "tall_grass", "wheat", "bush", "flower_patch", "fern", "birch", "pine",
	"heather", "gorse", "windswept_tree", "dry_grass", "reeds"]
const STILL: Array[String] = ["stump", "fallen_log", "mossy_boulder", "driftwood", "rock", "pebble_pile", "iron_vein", "moon_mushroom", "signpost", "grave", "market_stall"]


func after_each() -> void:
	Vfx.force_display = false


func _instance(prop: String) -> Node3D:
	return (load("res://visuals/props/%s.tscn" % prop) as PackedScene).instantiate() as Node3D


func _mesh(root: Node) -> MeshInstance3D:
	return root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func test_apply_replaces_materials_and_shares_them() -> void:
	var a := _instance("tree")
	var b := _instance("tree")
	var ma := _mesh(a)
	var surfaces := ma.mesh.get_surface_count()
	assert_eq(WindSway.apply(a, 0.25), surfaces, "toutes les surfaces au vent")
	var before := WindSway.cache_size()
	assert_eq(WindSway.apply(b, 0.25), surfaces)
	assert_eq(WindSway.cache_size(), before, "deuxième arbre : aucun matériau de plus")
	var mb := _mesh(b)
	for s in range(surfaces):
		var sm := ma.get_surface_override_material(s) as ShaderMaterial
		assert_not_null(sm, "surface %d : ShaderMaterial" % s)
		if sm == null:
			continue
		assert_eq(sm.shader, WindSway.SHADER)
		assert_true(sm == mb.get_surface_override_material(s), "matériau partagé entre instances")
		var src := ma.mesh.surface_get_material(s) as StandardMaterial3D
		assert_not_null(src, "maillage importé intact (StandardMaterial3D)")
		if src != null:
			assert_eq(sm.get_shader_parameter(&"albedo"), src.albedo_color, "couleur reprise")
			assert_eq(sm.get_shader_parameter(&"roughness"), src.roughness, "rugosité reprise")
		assert_eq(sm.get_shader_parameter(&"sway_strength"), 0.25)
	assert_eq(WindSway.apply(a, 0.25), 0, "déjà au vent : rien à refaire")
	var c := _instance("tree")
	WindSway.apply(c, 0.5)
	assert_true(_mesh(c).get_surface_override_material(0) != ma.get_surface_override_material(0), "autre force, autre matériau")
	for n: Node in [a, b, c]:
		n.free()


func test_height_reference_is_the_prop_foot() -> void:
	var g := _instance("tall_grass")
	WindSway.apply(g, 0.12)
	var mi := _mesh(g)
	var sm := mi.get_surface_override_material(0) as ShaderMaterial
	var axis: Vector4 = sm.get_shader_parameter(&"height_axis")
	var top: float = sm.get_shader_parameter(&"sway_height")
	var box := mi.mesh.get_aabb()
	var foot := Vector3(axis.x, axis.y, axis.z).dot(box.position) + axis.w
	var crown := Vector3(axis.x, axis.y, axis.z).dot(box.end) + axis.w
	assert_true(absf(foot) < 0.02, "pied du maillage à hauteur 0 (%.3f)" % foot)
	assert_true(absf(crown - top) < 0.02, "cime à sway_height (%.3f / %.3f)" % [crown, top])
	g.free()


func test_no_effect_without_wind_or_display() -> void:
	# Un décor sans WindSway, même posé dans l'arbre avec affichage forcé, garde ses matériaux.
	Vfx.force_display = true
	var rock := _instance("rock")
	add_child(rock)
	var rm := _mesh(rock)
	for s in range(rm.mesh.get_surface_count()):
		assert_null(rm.get_surface_override_material(s), "rocher immobile")
	# Un arbre (WindSway) sur un pair sans affichage : rien de remplacé.
	Vfx.force_display = false
	var still := _instance("tree")
	add_child(still)
	assert_null(_mesh(still).get_surface_override_material(0), "sans affichage : aucun remplacement")
	# Avec affichage : remplacé au _ready.
	Vfx.force_display = true
	var live := _instance("tree")
	add_child(live)
	var sm := _mesh(live).get_surface_override_material(0) as ShaderMaterial
	assert_not_null(sm, "avec affichage : matériau de vent posé au _ready")
	if sm != null:
		assert_eq(sm.get_shader_parameter(&"sway_strength"), (live.get_node("WindSway") as WindSway).strength)


func test_unconvertible_material_left_alone() -> void:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = glass
	root.add_child(mi)
	assert_eq(WindSway.apply(root, 0.2), 0, "transparent : non converti")
	assert_true(mi.material_override == glass, "matériau d'origine gardé")
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color(0.2, 0.5, 0.1)
	mi.material_override = plain
	assert_eq(WindSway.apply(root, 0.2), 1, "material_override converti")
	assert_eq((mi.material_override as ShaderMaterial).get_shader_parameter(&"albedo"), plain.albedo_color)
	root.free()


func test_vegetal_props_sway_others_do_not() -> void:
	for p: String in VEGETAL:
		var n := _instance(p)
		var w := n.get_node_or_null("WindSway") as WindSway
		assert_not_null(w, "%s : nœud WindSway" % p)
		if w != null:
			assert_true(w.strength > 0.0 and w.strength <= 0.5, "%s : force raisonnable (%.2f)" % [p, w.strength])
		n.free()
	for p: String in STILL:
		var n := _instance(p)
		assert_true(n.find_children("*", "WindSway", true, false).is_empty(), "%s : pas de vent" % p)
		n.free()
	var oak := _instance("old_oak")
	var tree := _instance("tree")
	assert_true((oak.get_node("WindSway") as WindSway).strength < (tree.get_node("WindSway") as WindSway).strength,
			"vieux chêne (10 m) moins agité qu'un arbre ordinaire")
	oak.free()
	tree.free()


func test_wind_globals_declared() -> void:
	for g: String in ["wind_direction", "wind_strength", "wind_speed"]:
		assert_true(ProjectSettings.has_setting("shader_globals/" + g), "uniforme global %s dans project.godot" % g)
	var dir: Dictionary = ProjectSettings.get_setting("shader_globals/wind_direction", {})
	assert_eq(dir.get("type"), "vec2")
	assert_true((dir.get("value", Vector2.ZERO) as Vector2).length() > 0.0, "direction non nulle")
	assert_eq(WindSway.SHADER.get_mode(), Shader.MODE_SPATIAL)
