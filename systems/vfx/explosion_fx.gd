# Rôle : explosion — sphère émissive qui gonfle jusqu'à son rayon en grow_s puis s'efface, étincelles, éclair lumineux — ARCHI §11.2.
# Exécution : les deux (local, sans effet sur le jeu). Rayon = `radius` (celui de la carte), sinon default_radius.
class_name ExplosionFx
extends OneShotFx

@export var default_radius: float = 1.0
@export var grow_s: float = 0.25
@export var color: Color = Color(1.0, 0.45, 0.1, 0.85)
@export var core_color: Color = Color(1.0, 0.85, 0.4, 0.9)
@export var spark_count: int = 24
@export var flash_energy: float = 6.0


func _play() -> void:
	var r := radius if radius > 0.0 else default_radius
	_sphere(r, color, 1.0)
	_sphere(r, core_color, 0.55)
	_sparks(r)
	_flash(r)


## Sphère de couleur c qui gonfle jusqu'à `fraction` × r en grow_s puis s'efface sur le reste de la vie.
func _sphere(r: float, c: Color, fraction: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var mat := Vfx.glow_material(c, 3.0)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = Vector3.ONE * 0.05
	add_child(mi)
	var fade_s := maxf(life_s - grow_s, 0.05)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * r * fraction, grow_s).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, fade_s)
	tw.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, fade_s)


func _sparks(r: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = spark_count
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = r * 1.5
	p.initial_velocity_max = r * 4.0
	p.gravity = Vector3(0.0, -6.0, 0.0)
	p.scale_amount_curve = Vfx.shrink_curve()
	p.color_ramp = Vfx.fade_ramp(Color(1.0, 0.8, 0.3, 1.0))
	var mesh := SphereMesh.new()
	mesh.radius = 0.04
	mesh.height = 0.08
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = Vfx.glow_material(Color(1.0, 0.8, 0.3, 1.0), 3.0, true)
	p.mesh = mesh
	add_child(p)
	p.emitting = true


func _flash(r: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.omni_range = r * 4.0
	light.light_energy = flash_energy
	add_child(light)
	create_tween().tween_property(light, "light_energy", 0.0, grow_s * 1.6)
