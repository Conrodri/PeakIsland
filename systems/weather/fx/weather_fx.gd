# Rôle : effets visuels de la météo — ciel à nuages (shader de ciel), éclairs (lueur dans les nuages, trait, lumière
# brève), pluie qui suit la caméra (traits inclinés par le vent, arrêtée par les toits, impacts au sol).
# Exécution : client avec affichage seulement (local, sans effet sur le jeu). Sur un serveur sans affichage
# (Vfx.has_display() faux), setup() et apply() ne font rien : aucun nœud, aucun matériau.
# Contrat : setup(env, sun) une fois (remplace le matériau de env.sky), puis apply(échantillon, caméra) à chaque image.
# Ne touche ni au soleil, ni à l'ambiante, ni au brouillard, ni au vent global (modèle météo).
class_name WeatherFx
extends Node3D

const SKY_SHADER: Shader = preload("res://systems/weather/fx/weather_sky.gdshader")
const RAIN_SHADER: Shader = preload("res://systems/weather/fx/rain_drop.gdshader")
const SPLASH_SHADER: Shader = preload("res://systems/weather/fx/rain_splash.gdshader")

const CLOUD_DRIFT := 0.01          # unités du plan de nuages par seconde et par unité de vent
const MAX_DT := 0.1                # s : plafond d'intégration (gel, chargement)

const RAIN_AMOUNT := 7000          # gouttes vivantes à pluie = 1
const COLLIDER_STEP := 8.0        # m : pas de recentrage de la carte de hauteur de la pluie (marge de 6 m > demi-pas)
const RAIN_HALF_SIZE := 22.0       # m : demi-côté de la zone de pluie autour de la caméra
const RAIN_HEIGHT := 16.0          # m au-dessus de la caméra où naissent les gouttes
const RAIN_SPEED := 24.0           # m/s de chute
const RAIN_LIFETIME := 1.7         # s : de quoi descendre ~40 m
const WIND_TO_RAIN := 4.5          # m/s horizontaux par unité de vent
const RAIN_MAX_SLANT := 0.5        # pente horizontale max (m par m de chute)
const RAIN_DAY_TINT := Color(0.85, 0.9, 0.98, 0.5)
const RAIN_NIGHT_TINT := Color(0.42, 0.48, 0.62, 0.36)
const SPLASH_AMOUNT := 2500

const FLASH_ENERGY := 1.8          # énergie de la lumière d'éclair à flash = 1
const FLASH_COLOR := Color(0.8, 0.85, 1.0)
const BOLT_FLASH_FROM := 0.75      # le trait d'éclair apparaît au-delà (plein à BOLT_FLASH_FULL)
const BOLT_FLASH_FULL := 0.9

var _env: Environment
var _sun: DirectionalLight3D
var _sky_mat: ShaderMaterial
var _rain: GPUParticles3D
var _rain_process: ParticleProcessMaterial
var _rain_mat: ShaderMaterial
var _splash: GPUParticles3D
var _splash_mat: ShaderMaterial
var _collider: GPUParticlesCollisionHeightField3D
var _collider_pos: Vector3 = Vector3.INF   # dernier centre (monde) de la carte de hauteur de la pluie
var _flash_light: DirectionalLight3D
var _cloud_offset := Vector2.ZERO
var _last_usec: int = -1
var _prev_flash: float = 0.0
var _bolt_seed: float = 0.0


## Une fois : remplace le matériau du ciel de `env` et crée pluie et lumière d'éclair. `sun` : soleil du monde (lu seulement).
func setup(env: Environment, sun: DirectionalLight3D) -> void:
	if not Vfx.has_display():
		return
	if env == null:
		push_error("WeatherFx.setup : environnement absent, effets météo désactivés")
		return
	if _sky_mat != null:
		push_warning("WeatherFx.setup appelé deux fois : ignoré")
		return
	_env = env
	_sun = sun
	if _env.sky == null:
		_env.sky = Sky.new()
	_sky_mat = _make_sky_material(_env.sky.sky_material)
	_env.sky.sky_material = _sky_mat
	_build_rain()
	_build_flash_light()


## Chaque image : applique l'échantillon. `camera` nulle : pas de pluie (rien à suivre).
func apply(s: WeatherSample, camera: Camera3D) -> void:
	if _sky_mat == null or s == null:
		return
	var now := Time.get_ticks_usec()
	var dt := 0.0 if _last_usec < 0 else minf(float(now - _last_usec) / 1000000.0, MAX_DT)
	_last_usec = now
	# Défilement intégré : un changement de vent infléchit la course des nuages sans saut.
	_cloud_offset -= s.wind * CLOUD_DRIFT * dt
	var darkness := clampf(maxf(s.rain * 0.8, s.storm), 0.0, 1.0)
	var energy_comp := 1.0 / maxf(_env.background_energy_multiplier, 0.05)
	if s.flash > 0.0 and _prev_flash <= 0.0:
		_bolt_seed = float(randi() % 1000)   # entier : graine du hachage entier du shader   # nouvel éclair, nouveau tracé
	_prev_flash = s.flash
	var flash_dir := _flash_dir(s)
	_sky_mat.set_shader_parameter(&"cloud_cover", s.cloud_cover)
	_sky_mat.set_shader_parameter(&"cloud_darkness", darkness)
	_sky_mat.set_shader_parameter(&"day_amount", s.day_amount)
	_sky_mat.set_shader_parameter(&"cloud_offset", _cloud_offset)
	_sky_mat.set_shader_parameter(&"flash", s.flash)
	_sky_mat.set_shader_parameter(&"flash_dir", flash_dir)
	_sky_mat.set_shader_parameter(&"bolt", smoothstep(BOLT_FLASH_FROM, BOLT_FLASH_FULL, s.flash))
	_sky_mat.set_shader_parameter(&"bolt_seed", _bolt_seed)
	_sky_mat.set_shader_parameter(&"energy_comp", energy_comp)
	_apply_flash_light(s.flash, flash_dir)
	_apply_rain(s, camera, darkness)


func get_sky_material() -> ShaderMaterial:
	return _sky_mat


func get_rain() -> GPUParticles3D:
	return _rain


func get_flash_light() -> DirectionalLight3D:
	return _flash_light


# --- Ciel -----------------------------------------------------------------------------------------

# Reprend les réglages du ProceduralSkyMaterial remplacé : par temps clair, le ciel reste celui du monde.
func _make_sky_material(old: Material) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SKY_SHADER
	var p := old as ProceduralSkyMaterial
	if p != null:
		m.set_shader_parameter(&"sky_top_color", p.sky_top_color)
		m.set_shader_parameter(&"sky_horizon_color", p.sky_horizon_color)
		m.set_shader_parameter(&"sky_curve", p.sky_curve)
		m.set_shader_parameter(&"sky_energy", p.sky_energy_multiplier)
		m.set_shader_parameter(&"ground_bottom_color", p.ground_bottom_color)
		m.set_shader_parameter(&"ground_horizon_color", p.ground_horizon_color)
		m.set_shader_parameter(&"ground_curve", p.ground_curve)
		m.set_shader_parameter(&"ground_energy", p.ground_energy_multiplier)
		m.set_shader_parameter(&"sun_angle_max", deg_to_rad(p.sun_angle_max))
		m.set_shader_parameter(&"sun_curve", p.sun_curve)
	elif old != null:
		push_warning("WeatherFx : ciel %s remplacé sans reprise de ses couleurs" % old.get_class())
	m.set_shader_parameter(&"cloud_cover", 0.0)
	return m


static func _flash_dir(s: WeatherSample) -> Vector3:
	var d := s.flash_dir
	if d.length_squared() < 0.0001:
		return Vector3.UP
	d = d.normalized()
	if d.y < 0.05:   # toujours au-dessus de l'horizon
		d = Vector3(d.x, 0.05, d.z).normalized()
	return d


# --- Éclair ---------------------------------------------------------------------------------------

func _build_flash_light() -> void:
	_flash_light = DirectionalLight3D.new()
	_flash_light.name = "FlashLight"
	_flash_light.top_level = true
	_flash_light.light_color = FLASH_COLOR
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	_flash_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY   # le ciel garde le soleil en LIGHT0
	_flash_light.visible = false
	add_child(_flash_light)


func _apply_flash_light(flash: float, flash_dir: Vector3) -> void:
	var on := flash > 0.001
	_flash_light.visible = on
	_flash_light.light_energy = flash * FLASH_ENERGY if on else 0.0
	if on:
		# Lumière venue de l'éclair, redressée vers le zénith pour éclairer le sol et pas seulement les flancs.
		var from := (flash_dir + Vector3.UP).normalized()
		_flash_light.basis = Basis.looking_at(-from, Vector3.FORWARD if absf(from.y) > 0.99 else Vector3.UP)


# --- Pluie ----------------------------------------------------------------------------------------

func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.top_level = true
	_rain.amount = RAIN_AMOUNT
	_rain.amount_ratio = 0.0
	_rain.lifetime = RAIN_LIFETIME
	_rain.local_coords = false
	_rain.emitting = false
	_rain.fixed_fps = 0
	_rain.collision_base_size = 0.05
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-RAIN_HALF_SIZE - 16.0, -60.0, -RAIN_HALF_SIZE - 16.0),
			Vector3(2.0 * RAIN_HALF_SIZE + 32.0, 64.0, 2.0 * RAIN_HALF_SIZE + 32.0))
	_rain_process = ParticleProcessMaterial.new()
	_rain_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_process.emission_box_extents = Vector3(RAIN_HALF_SIZE, 1.5, RAIN_HALF_SIZE)
	_rain_process.direction = Vector3.DOWN
	_rain_process.spread = 1.5
	_rain_process.initial_velocity_min = RAIN_SPEED * 0.92
	_rain_process.initial_velocity_max = RAIN_SPEED * 1.08
	_rain_process.gravity = Vector3.ZERO
	_rain_process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_rain_process.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
	_rain_process.sub_emitter_amount_at_collision = 1
	_rain.process_material = _rain_process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = RAIN_SHADER
	quad.material = _rain_mat
	_rain.draw_pass_1 = quad
	add_child(_rain)

	_splash = GPUParticles3D.new()
	_splash.name = "Splash"
	_splash.amount = SPLASH_AMOUNT
	_splash.lifetime = 0.35
	_splash.local_coords = false
	_splash.emitting = true   # n'émet qu'aux impacts des gouttes (sous-émetteur)
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.visibility_aabb = _rain.visibility_aabb
	var sp := ParticleProcessMaterial.new()
	sp.gravity = Vector3.ZERO
	sp.initial_velocity_min = 0.0
	sp.initial_velocity_max = 0.0
	sp.scale_min = 0.6
	sp.scale_max = 1.2
	_splash.process_material = sp
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.5, 0.5)
	plane.center_offset = Vector3(0.0, 0.12, 0.0)   # au-dessus de la hauteur échantillonnée (carte 256²)
	_splash_mat = ShaderMaterial.new()
	_splash_mat.shader = SPLASH_SHADER
	plane.material = _splash_mat
	_splash.draw_pass_1 = plane
	_rain.add_child(_splash)
	_rain.sub_emitter = NodePath("Splash")

	# Toits, arbres et sol arrêtent les gouttes (carte de hauteur rendue du dessus, recalculée quand la caméra bouge).
	_collider = GPUParticlesCollisionHeightField3D.new()
	_collider.name = "RainCollider"
	_collider.size = Vector3(2.0 * RAIN_HALF_SIZE + 12.0, 90.0, 2.0 * RAIN_HALF_SIZE + 12.0)
	_collider.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	_collider.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	# Recentrage manuel par paliers (le suivi de caméra intégré refait la carte à chaque texel parcouru).
	_collider.follow_camera_enabled = false
	_collider.top_level = true
	_collider.visible = false
	_rain.add_child(_collider)


func _apply_rain(s: WeatherSample, camera: Camera3D, darkness: float) -> void:
	var amount := clampf(s.rain, 0.0, 1.0)
	var raining := amount > 0.001 and camera != null and camera.is_inside_tree() and is_inside_tree()
	_rain.emitting = raining
	_collider.visible = raining
	if not raining:
		_rain.amount_ratio = 0.0
		return
	_rain.amount_ratio = amount
	var horiz := s.wind * WIND_TO_RAIN
	var max_h := RAIN_SPEED * RAIN_MAX_SLANT
	if horiz.length() > max_h:
		horiz = horiz.normalized() * max_h
	var vel := Vector3(horiz.x, -RAIN_SPEED, horiz.y)
	var dir := vel.normalized()
	_rain_process.direction = dir
	# Émetteur au-dessus de la caméra, décalé contre le vent : les gouttes arrivent autour d'elle.
	var fall_time := RAIN_HEIGHT / RAIN_SPEED
	_rain.position = camera.global_position + Vector3(-horiz.x * fall_time, RAIN_HEIGHT, -horiz.y * fall_time)
	var c := camera.global_position
	var centre := Vector3(snappedf(c.x, COLLIDER_STEP), snappedf(c.y, COLLIDER_STEP), snappedf(c.z, COLLIDER_STEP))
	if centre != _collider_pos:
		_collider_pos = centre
		_collider.global_position = centre
	var tint := RAIN_NIGHT_TINT.lerp(RAIN_DAY_TINT, clampf(s.day_amount, 0.0, 1.0))
	var shade := 1.0 - 0.25 * darkness * s.day_amount
	tint = Color(tint.r * shade, tint.g * shade, tint.b * shade, tint.a * lerpf(0.75, 1.0, amount))
	if s.flash > 0.0:
		tint = tint.lerp(Color(0.95, 0.97, 1.0, tint.a + 0.15), clampf(s.flash, 0.0, 1.0) * 0.7)
	_rain_mat.set_shader_parameter(&"rain_dir", dir)
	_rain_mat.set_shader_parameter(&"tint", tint)
	_splash_mat.set_shader_parameter(&"tint", tint)
