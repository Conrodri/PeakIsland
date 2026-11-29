# Rôle : anneau au sol — « shock_ring » (s'élargit puis s'efface) ou « ground_marker » (pulse, marque l'endroit où ça tombe) — ARCHI §11.2.
# Exécution : les deux (local, sans effet sur le jeu).
class_name RingFx
extends OneShotFx

@export var color: Color = Color(1.0, 0.85, 0.5, 0.8)
@export var start_radius: float = 0.3
@export var end_radius: float = 1.5          # remplacé par `radius` si une taille est demandée
@export var pulse: bool = false              # true : taille fixe qui pulse tant que l'effet vit (repère)
@export var expand_s: float = 0.45
@export var pulse_s: float = 0.5
@export var disc_alpha: float = 0.0          # > 0 : disque plein translucide sous l'anneau (repère)

var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D


func _play() -> void:
	var r := radius if radius > 0.0 else end_radius
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	_ring_mat = Vfx.glow_material(color, 1.5)
	torus.material = _ring_mat
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.position.y = 0.03
	add_child(_ring)
	if disc_alpha > 0.0:
		var disc := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.0
		cyl.height = 0.01
		cyl.radial_segments = 32
		cyl.rings = 1
		cyl.material = Vfx.glow_material(Color(color.r, color.g, color.b, disc_alpha), 1.0)
		disc.mesh = cyl
		disc.scale = Vector3(r, 1.0, r)
		disc.position.y = 0.02
		add_child(disc)
	var tw := create_tween()
	if pulse:
		_ring.scale = Vector3(r, 1.0, r)
		tw.set_loops()
		tw.tween_method(_set_pulse.bind(r), 0.0, 1.0, pulse_s)
		tw.tween_method(_set_pulse.bind(r), 1.0, 0.0, pulse_s)
	else:
		_ring.scale = Vector3(start_radius, 1.0, start_radius)
		tw.set_parallel(true)
		tw.tween_property(_ring, "scale", Vector3(r, 1.0, r), expand_s).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(_ring_mat, "albedo_color:a", 0.0, expand_s)
		tw.tween_property(_ring_mat, "emission_energy_multiplier", 0.0, expand_s)


## t de 0 à 1 : l'anneau gonfle de 8 % et s'éclaircit.
func _set_pulse(t: float, r: float) -> void:
	var s := r * (1.0 + 0.08 * t)
	_ring.scale = Vector3(s, 1.0, s)
	_ring_mat.albedo_color.a = lerpf(0.55, 1.0, t)
