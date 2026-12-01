// Rôle : balancement au vent des décors végétaux (pied fixe, cime qui bouge) — ARCHI §17.4.
// Exécution : rendu seulement (client). Posé par WindSway (systems/world/wind_sway.gd) à la place des
// StandardMaterial3D à couleur unie des modèles : même ombrage (burley, schlick-ggx, double face comme l'import glTF).
// Vent : uniformes GLOBAUX de project.godot ([shader_globals]) wind_direction (xz monde), wind_strength, wind_speed.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec2 wind_direction;
global uniform float wind_strength;
global uniform float wind_speed;

// Repris du matériau d'origine.
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

// Réglés par WindSway pour un décor donné.
uniform float sway_strength = 0.2;                     // m de déplacement de la cime par vent 1
uniform float sway_height = 1.0;                       // hauteur du décor (m) : la cime
uniform vec4 height_axis = vec4(0.0, 1.0, 0.0, 0.0);  // hauteur au-dessus du pied = dot(xyz, VERTEX) + w

void vertex() {
	float h = dot(height_axis.xyz, VERTEX) + height_axis.w;
	float hn = clamp(h / max(sway_height, 0.001), 0.0, 1.0);
	float bend = hn * hn;                              // pied fixe, la cime plie le plus
	vec2 dir = wind_direction;
	float len = length(dir);
	dir = len > 0.0001 ? dir / len : vec2(1.0, 0.0);
	vec3 origin = NODE_POSITION_WORLD;
	float tw = TIME * wind_speed;
	// Les petites plantes oscillent plus vite que les grands arbres.
	float t = tw * clamp(1.6 / sqrt(max(sway_height, 0.1)), 0.6, 2.0);
	// Phase : une rafale commune qui traverse le paysage dans le sens du vent + un décalage propre à chaque décor.
	float travel = dot(origin.xz, dir) * 0.07;
	float rnd = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831853;
	float gust = 0.5 + 0.5 * sin(tw * 0.43 - travel);
	float sway = sin(t * 1.30 + rnd - travel * 0.5) * 0.6 + sin(t * 2.70 + rnd * 1.7) * 0.25;
	float push = wind_strength * sway_strength * bend * (0.35 + 0.65 * gust);
	vec3 offset = vec3(dir.x, 0.0, dir.y) * push * (0.6 + sway);   // penche sous le vent et oscille
	offset += vec3(-dir.y, 0.0, dir.x) * push * 0.3 * sin(t * 2.10 + rnd * 2.3);
	// Frémissement : petit, fonction de la position de repos du sommet (pas de déchirure entre faces).
	vec3 rest = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	offset.y += push * 0.1 * sin(t * 6.0 + dot(rest, vec3(3.1, 1.7, 2.3)));
	VERTEX += (inverse(MODEL_MATRIX) * vec4(offset, 0.0)).xyz;
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
}
