// Rôle : impact de goutte au sol — anneau à plat qui s'élargit et s'efface sur la vie de la particule
// (INSTANCE_CUSTOM.y = fraction de vie). Sans éclairage : la teinte vient de WeatherFx.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.78, 0.84, 0.95, 0.32);

varying float v_life;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float radius = mix(0.25, 0.9, v_life);
	float ring = smoothstep(0.2, 0.0, abs(r - radius));
	ALBEDO = tint.rgb;
	ALPHA = min(tint.a * 2.2 * ring * (1.0 - v_life), 1.0);
}
