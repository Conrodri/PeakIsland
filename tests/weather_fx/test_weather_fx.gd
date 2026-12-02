# Rôle : tests des effets visuels de la météo (WeatherFx) — ciel remplacé, uniforms, pluie, lumière d'éclair, sans affichage.
# Exécution : lanceur de tests headless. L'affichage est simulé par Vfx.force_display (remis à false après chaque test).
extends TestCase

const SCENE := "res://systems/weather/fx/weather_fx.tscn"
const SKY_SHADER_PATH := "res://systems/weather/fx/weather_sky.gdshader"


func after_each() -> void:
	Vfx.force_display = false


func _env() -> Environment:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.45, 0.82)
	sky_mat.sky_horizon_color = Color(0.62, 0.74, 0.88)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	return env


func _sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	return sun


func _fx() -> WeatherFx:
	var fx := (load(SCENE) as PackedScene).instantiate() as WeatherFx
	add_child(fx)
	return fx


func _camera() -> Camera3D:
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(3.0, 10.0, -4.0)
	return cam


func _sample(cover: float = 0.0, rain: float = 0.0, storm: float = 0.0, flash: float = 0.0) -> WeatherSample:
	var s := WeatherSample.new()
	s.cloud_cover = cover
	s.rain = rain
	s.storm = storm
	s.flash = flash
	return s


func test_scene_root_is_weather_fx() -> void:
	var fx := _fx()
	assert_not_null(fx, "la racine de weather_fx.tscn est un WeatherFx")


func test_setup_replaces_sky_material_and_keeps_world_colors() -> void:
	Vfx.force_display = true
	var env := _env()
	var fx := _fx()
	fx.setup(env, _sun())
	var mat := env.sky.sky_material as ShaderMaterial
	assert_not_null(mat, "matériau du ciel remplacé par un ShaderMaterial")
	assert_true(mat == fx.get_sky_material(), "le ciel utilise le matériau de WeatherFx")
	assert_eq(mat.shader.resource_path, SKY_SHADER_PATH, "shader de ciel météo")
	assert_eq(mat.get_shader_parameter(&"sky_top_color"), Color(0.22, 0.45, 0.82), "couleur du zénith reprise du ciel d'origine")
	assert_eq(mat.get_shader_parameter(&"sky_horizon_color"), Color(0.62, 0.74, 0.88), "couleur d'horizon reprise")


func test_setup_creates_sky_when_missing() -> void:
	Vfx.force_display = true
	var env := Environment.new()
	var fx := _fx()
	fx.setup(env, _sun())
	assert_not_null(env.sky, "un Sky est créé s'il manque")
	assert_true(env.sky.sky_material == fx.get_sky_material(), "le ciel créé porte le shader météo")


func test_sky_uniforms_follow_sample() -> void:
	Vfx.force_display = true
	var env := _env()
	var fx := _fx()
	fx.setup(env, _sun())
	var s := _sample(0.42, 0.0, 0.7)
	s.day_amount = 0.3
	fx.apply(s, null)
	var mat := fx.get_sky_material()
	assert_eq(mat.get_shader_parameter(&"cloud_cover"), 0.42, "cloud_cover transmis au ciel")
	assert_eq(mat.get_shader_parameter(&"day_amount"), 0.3, "day_amount transmis au ciel")
	assert_eq(mat.get_shader_parameter(&"cloud_darkness"), 0.7, "orage : nuages assombris")
	s.cloud_cover = 0.9
	fx.apply(s, null)
	assert_eq(mat.get_shader_parameter(&"cloud_cover"), 0.9, "cloud_cover suivi à chaque apply")


func test_clouds_drift_downwind_without_jump() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.setup(_env(), _sun())
	var s := _sample(0.5)
	s.wind = Vector2(2.0, 0.0)
	fx.apply(s, null)
	var a := fx.get_cloud_offset()
	await wait_seconds(0.05)
	fx.apply(s, null)
	var b := fx.get_cloud_offset()
	assert_true(b.x < a.x, "le motif des nuages défile avec le vent (décalage %s → %s)" % [a, b])
	assert_true(absf(b.x - a.x) < 0.01, "défilement intégré, sans saut")
	assert_eq(b.y, a.y, "vent sans composante z : pas de défilement en z")


## Perf : chaque uniform poussé au ciel fait recalculer la carte de rayonnement. Un ciel stable ne pousse rien d'une
## image à l'autre, la dérive des nuages à l'écran ne passe pas par le matériau, la carte suit par pas.
func test_stable_sky_pushes_nothing_per_frame() -> void:
	Vfx.force_display = true
	var fx := _fx()
	var sun := _sun()
	fx.setup(_env(), sun)
	var s := _sample(0.5)
	s.wind = Vector2(1.0, 0.0)
	fx.apply(s, null)
	var first := fx.get_sky_push_count()
	assert_true(first > 0, "premier apply : uniforms poussés")
	var cubemap_offset: Vector2 = fx.get_sky_material().get_shader_parameter(&"cloud_offset")
	for i in range(20):
		await wait_frames(1)
		fx.apply(s, null)
	assert_eq(fx.get_sky_push_count(), first, "échantillon stable : aucun uniform repoussé")
	assert_true(fx.get_cloud_offset().x < cubemap_offset.x, "les nuages défilent quand même à l'écran")
	# Petits écarts sous le seuil : rien ; au-delà : poussé.
	s.cloud_cover = 0.502
	fx.apply(s, null)
	assert_eq(fx.get_sky_push_count(), first, "écart sous le seuil : pas de recalcul du ciel")
	s.cloud_cover = 0.52
	fx.apply(s, null)
	assert_eq(fx.get_sky_material().get_shader_parameter(&"cloud_cover"), 0.52, "écart notable : poussé")
	# Soleil : la lumière suit l'horloge, le ciel par pas de 0,1°.
	var pushes := fx.get_sky_push_count()
	sun.rotate_x(deg_to_rad(0.05))
	fx.apply(s, null)
	assert_eq(fx.get_sky_push_count(), pushes, "astre déplacé de 0,05° : ciel inchangé")
	sun.rotate_x(deg_to_rad(0.1))
	fx.apply(s, null)
	var dir: Vector3 = fx.get_sky_material().get_shader_parameter(&"sun_dir")
	assert_true(dir.distance_to(sun.global_basis.z) < 0.0001, "astre déplacé de 0,15° : direction du ciel recalée")


## Après des heures de dérive (décalage ~5000), la carte de rayonnement suit encore la dérive par pas absolus (un seuil
## relatif ne la pousserait plus qu'à 25 unités près) ; l'écran (global) et la carte partent de la même valeur ; la
## dérive est intégrée en double précision (des pas d'une image de 1,7e-4 ne se perdent pas à 4000 unités).
func test_cloud_offset_stays_fine_after_hours() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.setup(_env(), _sun())
	var s := _sample(0.5)
	s.wind = Vector2.ZERO
	fx.set("_cloud_x", 5000.0)
	fx.apply(s, null)
	var mat := fx.get_sky_material()
	assert_eq(mat.get_shader_parameter(&"cloud_offset"), Vector2(5000.0, 0.0), "carte : décalage de départ")
	fx.set("_cloud_x", 5000.0 - 0.01)
	fx.apply(s, null)
	var pushed: Vector2 = mat.get_shader_parameter(&"cloud_offset")
	assert_true(absf(pushed.x - (5000.0 - 0.01)) < 0.001, "pas de 0,01 suivi à 5000 unités (%s)" % pushed)
	assert_eq(pushed, fx.get_cloud_offset(), "écran (global, chaque image) et carte : même décalage à la poussée")
	assert_false(WeatherFx._changed(Vector2(5000.0, 0.0), Vector2(5000.004, 0.0), WeatherFx.CLOUD_OFFSET_EPS, true),
			"sous le pas absolu : pas de recalcul")
	# Intégration : 60 images de 1/60 s au vent 1 à 4000 unités → ~0,01 de dérive, pas zéro.
	s.wind = Vector2(1.0, 0.0)
	fx.set("_cloud_x", 4000.0)
	for i in range(60):
		fx.set("_last_usec", Time.get_ticks_usec() - 16667)
		fx.apply(s, null)
	var drift := 4000.0 - float(fx.get("_cloud_x"))
	assert_true(drift > 0.009 and drift < 0.02, "dérive intégrée sans perte (%.5f)" % drift)


## Pendant un éclair, flash et trait suivent l'échantillon à chaque image ; à la fin, flash revient exactement à 0.
func test_flash_pushed_every_frame_then_reset() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.setup(_env(), _sun())
	var mat := fx.get_sky_material()
	for f: float in [0.3, 0.9, 0.6, 0.002]:
		var s := _sample(1.0, 1.0, 1.0, f)
		s.flash_dir = Vector3(0.3, 0.5, 0.1).normalized()
		fx.apply(s, null)
		assert_eq(mat.get_shader_parameter(&"flash"), f, "flash %.3f transmis tout de suite" % f)
	fx.apply(_sample(1.0, 1.0, 1.0, 0.0), null)
	assert_eq(mat.get_shader_parameter(&"flash"), 0.0, "fin de l'éclair : flash remis à 0 exactement")
	assert_eq(mat.get_shader_parameter(&"bolt"), 0.0, "fin de l'éclair : plus de trait")


func test_apply_without_camera_does_not_rain() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.setup(_env(), _sun())
	fx.apply(_sample(1.0, 1.0, 1.0), null)
	assert_false(fx.get_rain().emitting, "sans caméra, pas de pluie positionnée")


func test_rain_emission_follows_intensity() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.setup(_env(), _sun())
	var cam := _camera()
	fx.apply(_sample(0.8, 0.0), cam)
	assert_false(fx.get_rain().emitting, "rain = 0 : émission coupée")
	fx.apply(_sample(0.8, 0.6), cam)
	assert_true(fx.get_rain().emitting, "rain > 0 : émission")
	assert_eq(fx.get_rain().amount_ratio, 0.6, "densité proportionnelle à rain")
	assert_true(fx.get_rain().global_position.y > cam.global_position.y, "les gouttes naissent au-dessus de la caméra")
	assert_true(fx.get_rain().global_position.distance_to(cam.global_position) < 40.0, "la pluie suit la caméra")
	fx.apply(_sample(0.8, 0.0), cam)
	assert_false(fx.get_rain().emitting, "retour à rain = 0 : émission coupée")


func test_flash_light_on_then_off() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.setup(_env(), _sun())
	var light := fx.get_flash_light()
	assert_not_null(light, "lumière d'éclair créée")
	assert_false(light.visible, "éteinte au départ")
	var s := _sample(1.0, 1.0, 1.0, 0.8)
	s.flash_dir = Vector3(0.6, 0.4, 0.2).normalized()
	fx.apply(s, null)
	assert_true(light.visible, "flash > 0 : lumière allumée")
	assert_true(light.light_energy > 0.0, "énergie proportionnelle au flash")
	assert_eq(fx.get_sky_material().get_shader_parameter(&"flash"), 0.8, "flash transmis au ciel")
	var forward := -light.global_basis.z
	assert_true(forward.y < 0.0, "la lumière d'éclair descend du ciel")
	var half := _sample(1.0, 1.0, 1.0, 0.4)
	half.flash_dir = s.flash_dir
	var e_full := light.light_energy
	fx.apply(half, null)
	assert_true(is_equal_approx(light.light_energy, e_full * 0.5), "énergie ∝ flash")
	fx.apply(_sample(1.0, 1.0, 1.0, 0.0), null)
	assert_false(light.visible, "flash = 0 : lumière éteinte")
	assert_eq(light.light_energy, 0.0, "énergie nulle hors éclair")
	assert_eq(light.sky_mode, DirectionalLight3D.SKY_MODE_LIGHT_ONLY, "la lumière d'éclair ne prend pas la place du soleil dans le ciel")


func test_headless_setup_and_apply_are_noops() -> void:
	Vfx.force_display = false
	var env := _env()
	var original := env.sky.sky_material
	var fx := _fx()
	fx.setup(env, _sun())
	fx.apply(_sample(1.0, 1.0, 1.0, 1.0), _camera())
	assert_true(env.sky.sky_material == original, "sans affichage, le ciel n'est pas touché")
	assert_eq(fx.get_child_count(), 0, "sans affichage, aucun nœud créé")
	assert_null(fx.get_rain(), "pas de pluie")
	assert_null(fx.get_flash_light(), "pas de lumière d'éclair")


func test_apply_before_setup_is_harmless() -> void:
	Vfx.force_display = true
	var fx := _fx()
	fx.apply(_sample(1.0, 1.0, 1.0, 1.0), _camera())
	assert_null(fx.get_sky_material(), "rien n'est créé sans setup")
