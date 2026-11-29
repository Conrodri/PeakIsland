# Rôle : effet ponctuel de particules en gerbe (éclat de départ, bouffée de poussière, étincelles d'impact) — ARCHI §11.2.
# Exécution : les deux (local, sans effet sur le jeu).
class_name PuffFx
extends OneShotFx

@export var color: Color = Color(0.78, 0.72, 0.6, 0.7)
@export var count: int = 12
@export var particle_size: float = 0.1
@export var speed_min: float = 0.6
@export var speed_max: float = 1.6
@export var lifetime_s: float = 0.5
@export var spread_deg: float = 80.0
@export var gravity_y: float = -2.0
@export var emission_radius: float = 0.1
@export var energy: float = 1.0
@export var ring_radius: float = 0.0          # > 0 : émission en anneau au sol (poussière autour d'un rocher), poussée vers l'extérieur
@export var radial_accel: float = 0.0


func _play() -> void:
	var k := radius if radius > 0.0 else 1.0     # une taille demandée agrandit toute la gerbe
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = lifetime_s
	p.one_shot = true
	p.explosiveness = 1.0
	if ring_radius > 0.0:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_height = 0.05
		p.emission_ring_radius = ring_radius * k
		p.emission_ring_inner_radius = ring_radius * k * 0.8
		p.radial_accel_min = radial_accel * k
		p.radial_accel_max = radial_accel * k
	else:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = emission_radius * k
	p.direction = Vector3.UP
	p.spread = spread_deg
	p.initial_velocity_min = speed_min * k
	p.initial_velocity_max = speed_max * k
	p.gravity = Vector3(0.0, gravity_y, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.scale_amount_curve = Vfx.shrink_curve()
	p.color_ramp = Vfx.fade_ramp(color)
	var mesh := SphereMesh.new()
	mesh.radius = particle_size * k
	mesh.height = particle_size * k * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = Vfx.glow_material(color, energy, true)
	p.mesh = mesh
	add_child(p)
	p.emitting = true
