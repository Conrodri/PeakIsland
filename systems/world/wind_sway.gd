# Rôle : fait balancer au vent les maillages d'un décor — ARCHI §17.4. À poser en enfant de la racine d'une scène de
# visuals/ (nœud « WindSway », propriété strength) : au _ready, les StandardMaterial3D à couleur unie des maillages du
# décor sont remplacés (surcharge de surface, le maillage importé reste intact) par des ShaderMaterial du shader partagé
# visuals/shaders/wind_sway.gdshader, mises en cache par (matériau d'origine, force, hauteur, axe) : toutes les
# instances d'un même décor partagent les mêmes matériaux. Vent réglé une fois pour tout le jeu dans project.godot
# ([shader_globals] wind_direction, wind_strength, wind_speed).
# Exécution : client (rendu). Sans affichage (serveur dédié, tests headless) : ne fait rien (Vfx.has_display).
class_name WindSway
extends Node

const SHADER: Shader = preload("res://visuals/shaders/wind_sway.gdshader")

## Déplacement de la cime (m) sous un vent de force 1. Repères : herbe, blé 0.1 à 0.15 ; arbre 0.25 ; vieux chêne 0.12.
@export_range(0.0, 2.0, 0.01) var strength: float = 0.2

# Clé texte (id du matériau d'origine, force, hauteur, axe) → [matériau d'origine (gardé en vie), ShaderMaterial].
static var _cache: Dictionary = {}
static var _warned: Dictionary = {}


func _ready() -> void:
	if not Vfx.has_display():
		return
	var root := get_parent() as Node3D
	if root == null:
		push_error("WindSway : le parent de '%s' n'est pas un Node3D (aucun balancement)" % get_path())
		return
	apply(root, strength)


## Passe au vent les surfaces des MeshInstance3D sous `root` (racine du décor, pied à y = 0) ; renvoie le nombre de
## surfaces converties. Un matériau non convertible (texture, transparence, couleur de sommet, non ombré) est
## laissé tel quel avec un avertissement unique.
static func apply(root: Node3D, sway_strength: float) -> int:
	var meshes: Array[MeshInstance3D] = []
	_collect(root, meshes)
	var xforms: Array[Transform3D] = []
	var top := 0.0
	for mi: MeshInstance3D in meshes:
		var xf := _local_xform(mi, root)
		xforms.append(xf)
		if mi.mesh != null:
			top = maxf(top, (xf * mi.mesh.get_aabb()).end.y)
	var converted := 0
	for k in range(meshes.size()):
		var mi := meshes[k]
		if mi.mesh == null:
			continue
		var xf := xforms[k]
		# Hauteur au-dessus du pied d'un sommet du maillage = composante y de (xf * sommet).
		var axis := Vector4(xf.basis.x.y, xf.basis.y.y, xf.basis.z.y, xf.origin.y)
		if mi.material_override != null:
			var mo := _sway_material(mi.material_override, sway_strength, top, axis)
			if mo != null:
				mi.material_override = mo
				converted += mi.mesh.get_surface_count()
			continue
		for s in range(mi.mesh.get_surface_count()):
			var src := mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			var m := _sway_material(src, sway_strength, top, axis)
			if m != null:
				mi.set_surface_override_material(s, m)
				converted += 1
	return converted


## Nombre de matériaux de vent en cache (tests).
static func cache_size() -> int:
	return _cache.size()


static func _sway_material(src: Material, sway_strength: float, top: float, axis: Vector4) -> ShaderMaterial:
	var sm := src as ShaderMaterial
	if sm != null and sm.shader == SHADER:
		return null   # déjà au vent
	var base := src as BaseMaterial3D
	if base == null or base.albedo_texture != null or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or base.vertex_color_use_as_albedo or base.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL:
		var what := "aucun matériau" if src == null else (src.resource_path if src.resource_path != "" else src.resource_name)
		if not _warned.has(what):
			_warned[what] = true
			push_warning("WindSway : matériau non convertible (%s) : surface laissée immobile" % what)
		return null
	var key := "%d|%.3f|%.2f|%.3f,%.3f,%.3f,%.3f" % [src.get_instance_id(), sway_strength, top, axis.x, axis.y, axis.z, axis.w]
	var hit: Array = _cache.get(key, [])
	if not hit.is_empty() and hit[0] == src:
		return hit[1] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.resource_name = "wind_" + base.resource_name
	mat.set_shader_parameter(&"albedo", base.albedo_color)
	mat.set_shader_parameter(&"roughness", base.roughness)
	mat.set_shader_parameter(&"metallic", base.metallic)
	mat.set_shader_parameter(&"specular", base.metallic_specular)
	mat.set_shader_parameter(&"sway_strength", sway_strength)
	mat.set_shader_parameter(&"sway_height", maxf(top, 0.01))
	mat.set_shader_parameter(&"height_axis", axis)
	_cache[key] = [src, mat]
	return mat


static func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c: Node in node.get_children():
		_collect(c, out)


static func _local_xform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur := node
	while cur != null and cur != root:
		t = cur.transform * t
		cur = cur.get_parent() as Node3D
	return t
