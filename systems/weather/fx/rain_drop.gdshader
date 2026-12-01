// Rôle : goutte de pluie en trait fin — quad orienté selon la chute (rain_dir) et tourné vers la caméra autour de cet
// axe, bords et bouts fondus. Sans éclairage : la teinte (jour/nuit, éclair) vient de WeatherFx.
// Le quad source est une QuadMesh 1 × 1 : VERTEX.x = largeur, VERTEX.y = longueur.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform vec3 rain_dir = vec3(0.0, -1.0, 0.0);   // direction monde de la chute (unitaire)
uniform float drop_length = 0.7;
uniform float drop_width = 0.026;
uniform vec4 tint : source_color = vec4(0.78, 0.84, 0.95, 0.32);

varying vec2 v_uv;
varying float v_fade;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 axis = normalize((VIEW_MATRIX * vec4(rain_dir, 0.0)).xyz);
	vec3 side = cross(axis, normalize(center));
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	// Plus large au loin : un trait d'au moins ~1 pixel, sans scintillement.
	float w = drop_width * max(1.0, -center.z * 0.06);
	VERTEX = center + side * VERTEX.x * w + axis * VERTEX.y * drop_length;
	NORMAL = -normalize(center);
	v_uv = UV;
	v_fade = smoothstep(1.5, 5.0, -center.z);   // pas de grand trait collé à l'objectif
}

void fragment() {
	float across = 1.0 - abs(v_uv.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.35, v_uv.y) * smoothstep(1.0, 0.75, v_uv.y);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * across * along * v_fade;
}
