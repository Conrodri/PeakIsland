// Rôle : ciel météo stylisé — dégradé du ProceduralSkyMaterial du monde, nuages 2D procéduraux sur un plan qui
// défilent au vent, voile gris sous la pluie et l'orage, soleil/lune voilés, étoiles par nuit claire, lueur des éclairs
// dans la masse nuageuse et trait d'éclair ramifié pour les flashs forts. Piloté par WeatherFx (weather_fx.gd).
// Coût : 2 fbm de 4 octaves (bruit de valeur) par pixel du ciel ; 2 octaves et ni étoiles ni éclair au calcul de la
// carte de rayonnement (AT_CUBEMAP_PASS).
// Carte de rayonnement : Godot la recalcule dès qu'un uniform du matériau change, qu'une lumière lue par le ciel
// (LIGHT0_*) bouge, ou à chaque image si le shader lit TIME. Le ciel ne lit donc ni les lumières ni TIME : soleil
// (sun_dir, sun_light) et réglages viennent d'uniforms que WeatherFx ne pousse qu'au-delà d'un seuil ; la dérive
// fluide des nuages à l'écran passe par le global sky_cloud_offset (sans effet sur la carte), la carte prend
// cloud_offset, mis à jour par pas.
shader_type sky;
render_mode use_debanding;

// --- Ciel de base (valeurs reprises du ProceduralSkyMaterial remplacé) ---
uniform vec4 sky_top_color : source_color = vec4(0.22, 0.45, 0.82, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.62, 0.74, 0.88, 1.0);
uniform float sky_curve = 0.15;
uniform float sky_energy = 1.0;
uniform vec4 ground_bottom_color : source_color = vec4(0.22, 0.26, 0.2, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.62, 0.74, 0.88, 1.0);
uniform float ground_curve = 0.02;
uniform float ground_energy = 1.0;
uniform float sun_angle_max = 0.5236;   // rad (30°)
uniform float sun_curve = 0.15;

// --- Météo (WeatherFx.apply) ---
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_darkness : hint_range(0.0, 1.0) = 0.0;   // pluie / orage : nuages et ciel gris sombre
uniform float day_amount : hint_range(0.0, 1.0) = 1.0;
uniform vec2 cloud_offset = vec2(0.0);                         // défilement (carte de rayonnement, mis à jour par pas)
global uniform vec2 sky_cloud_offset;                          // défilement fluide (passe à l'écran, chaque image)
uniform bool sun_enabled = true;                               // soleil / lune (remplace LIGHT0, voir en-tête)
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);                    // direction monde vers l'astre (unitaire)
uniform vec3 sun_light = vec3(1.0);                            // couleur linéaire × énergie de l'astre
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_dir = vec3(0.0, 1.0, 0.0);
uniform float bolt : hint_range(0.0, 1.0) = 0.0;              // visibilité du trait d'éclair
uniform float bolt_seed = 0.0;
uniform float energy_comp = 1.0;   // 1 / background_energy_multiplier : éclair et étoiles gardent leur éclat la nuit

// --- Palette ---
uniform vec4 cloud_lit_color : source_color = vec4(1.0, 0.99, 0.96, 1.0);
uniform vec4 cloud_shade_color : source_color = vec4(0.74, 0.79, 0.9, 1.0);
uniform vec4 storm_lit_color : source_color = vec4(0.52, 0.55, 0.62, 1.0);
uniform vec4 storm_shade_color : source_color = vec4(0.25, 0.27, 0.33, 1.0);
uniform vec4 overcast_color : source_color = vec4(0.66, 0.7, 0.77, 1.0);
uniform vec4 storm_overcast_color : source_color = vec4(0.3, 0.32, 0.38, 1.0);
uniform vec4 night_cloud_lit_color : source_color = vec4(0.52, 0.6, 0.86, 1.0);
uniform vec4 night_cloud_shade_color : source_color = vec4(0.27, 0.34, 0.62, 1.0);
uniform vec4 flash_color : source_color = vec4(0.82, 0.86, 1.0, 1.0);
uniform vec4 moon_color : source_color = vec4(0.93, 0.95, 1.0, 1.0);
uniform float cloud_scale = 1.35;
uniform float sun_disc_size = 0.03;    // rad
uniform float moon_disc_size = 0.035;  // rad

// Hachages entiers (PCG) : exacts, donc le bruit reste continu aux bords des cellules. Un hachage flottant
// (fract(p * k)) y donne des arêtes droites visibles : le compilateur fusionne (i + 1) * k en fma, arrondi différent.
uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

// p : coordonnées entières (sorties de floor).
float hash12(vec2 p) {
	ivec2 q = ivec2(p);
	return float(pcg(uint(q.x) + pcg(uint(q.y)))) * (1.0 / 4294967296.0);
}

float hash13(vec3 p) {
	ivec3 q = ivec3(p);
	return float(pcg(uint(q.x) + pcg(uint(q.y) + pcg(uint(q.z))))) * (1.0 / 4294967296.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	float norm = 0.0;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < octaves; i++) {
		v += a * vnoise(p);
		norm += a;
		p = rot * p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return v / norm;
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	return mix(hash12(vec2(i, bolt_seed)), hash12(vec2(i + 1.0, bolt_seed)), u) * 2.0 - 1.0;
}

// Décalage latéral (rad) du trait d'éclair à la hauteur t (0 = base du nuage, 1 = sol), ligne brisée.
float bolt_path(float t, float salt) {
	float x = noise1(t * 7.0 + salt) * 0.045 + noise1(t * 19.0 + salt * 3.1) * 0.018 + noise1(t * 47.0 + salt * 5.7) * 0.006;
	return x * smoothstep(0.0, 0.08, t);
}

// Couche de nuages : x = densité (0..1, bords nets), y = épaisseur, z = éclairage stylisé (0 ombre .. 1 lumière).
// L'éclairage compare la densité vers le zénith (bord « haut » à l'écran) et vers la source de lumière.
vec3 clouds(vec2 uv, vec2 up_shift, vec2 sun_shift, int octaves) {
	float n = fbm(uv, octaves);
	float thr = mix(0.76, 0.18, cloud_cover);
	float dens = smoothstep(thr, thr + 0.045, n);
	float thick = smoothstep(thr + 0.05, thr + 0.3, n);
	int lo = max(octaves - 1, 1);
	float n_up = fbm(uv + up_shift, lo);
	float n_sun = fbm(uv + sun_shift, lo);
	float light = 0.5 + (n - n_up) * 9.0 * 0.65 + (n - n_sun) * 9.0 * 0.35;
	return vec3(dens, thick, clamp(light, 0.0, 1.0));
}

void sky() {
	vec3 dir = EYEDIR;
	float v_angle = acos(clamp(dir.y, -1.0, 1.0));
	float c = 1.0 - v_angle / (PI * 0.5);
	vec3 sky_col = mix(sky_horizon_color.rgb, sky_top_color.rgb, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	sky_col *= sky_energy;

	float dark = cloud_darkness;
	float night = 1.0 - day_amount;
	// Voile gris : le ciel lui-même se couvre au-delà d'une demi-couverture.
	float veil = smoothstep(0.35, 1.0, cloud_cover);
	vec3 overcast = mix(overcast_color.rgb, storm_overcast_color.rgb, dark);
	overcast = mix(overcast, mix(sky_col, overcast, 0.7) * vec3(0.8, 0.85, 1.0), night * 0.5);
	sky_col = mix(sky_col, overcast, veil * 0.92);

	// Étoiles : nuit claire seulement (masquées par les nuages plus bas).
	float stars = 0.0;
	if (!AT_CUBEMAP_PASS && night > 0.01 && dir.y > 0.0) {
		vec3 g = dir * 160.0;
		vec3 cell = floor(g);
		float h = hash13(cell);
		if (h > 0.985) {
			vec3 jitter = vec3(hash13(cell + 11.0), hash13(cell + 23.0), hash13(cell + 37.0)) * 0.6 + 0.2;
			float d = length(fract(g) - jitter);
			stars = smoothstep(0.22, 0.0, d) * (0.4 + 0.6 * hash13(cell + 5.0)) * smoothstep(0.05, 0.3, dir.y);
		}
		stars *= night * (1.0 - veil);
	}

	// Soleil / lune : halo du ProceduralSkyMaterial, puis disque stylisé.
	float sun_vis = 1.0 - veil * 0.95;
	float sun_disc = 0.0;
	vec3 disc_col = vec3(0.0);
	if (sun_enabled) {
		float sun_angle = acos(clamp(dot(sun_dir, dir), -1.0, 1.0));
		vec3 light = sun_light;
		if (sun_angle < sun_angle_max) {
			float c2 = sun_angle / sun_angle_max;
			float k = clamp(1.0 - pow(1.0 - c2, 1.0 / sun_curve), 0.0, 1.0);
			sky_col = mix(sky_col, mix(sky_col, light, 1.0 - k), sun_vis);
		}
		float sun_r = mix(moon_disc_size, sun_disc_size, day_amount);
		sun_disc = smoothstep(sun_r, sun_r * 0.85, sun_angle);
		// Lune : disque pâle avec deux taches.
		vec3 moon = moon_color.rgb * 4.0 * energy_comp * 0.35;
		vec3 local = dir - sun_dir;
		float spots = smoothstep(0.012, 0.006, length(local.xz + vec2(0.008, -0.006))) * 0.18
				+ smoothstep(0.008, 0.004, length(local.xz + vec2(-0.01, 0.009))) * 0.14;
		moon *= 1.0 - spots;
		disc_col = mix(moon, light * 6.0, day_amount);
	}

	vec3 col = sky_col;
	if (dir.y > 0.0) {
		// Plan de nuages : direction projetée, plus fine vers l'horizon puis fondue dans la brume.
		vec2 p = dir.xz / (dir.y + 0.25);
		vec2 uv = p * cloud_scale + (AT_CUBEMAP_PASS ? cloud_offset : sky_cloud_offset);
		int oct = AT_CUBEMAP_PASS ? 2 : 4;
		float pl = length(p);
		vec2 up_shift = pl > 1e-4 ? -p / pl * 0.07 : vec2(0.0);
		vec2 sun_shift = sun_enabled ? normalize(sun_dir.xz + vec2(1e-4)) * 0.07 : vec2(0.0);
		vec3 cl = clouds(uv, up_shift, sun_shift, oct);
		float horizon_fade = smoothstep(0.0, 0.25, dir.y);
		float dens = cl.x * horizon_fade;

		vec3 lit = mix(cloud_lit_color.rgb, storm_lit_color.rgb, dark);
		vec3 shade = mix(cloud_shade_color.rgb, storm_shade_color.rgb, dark);
		// Plus la couverture est forte, plus les nuages tirent vers la chape grise.
		shade = mix(shade, mix(overcast, storm_shade_color.rgb, 0.5) * 0.92, veil * 0.6);
		lit = mix(lit, overcast * 1.12, veil * 0.55);
		vec3 n_lit = mix(night_cloud_lit_color.rgb, storm_shade_color.rgb * 1.2, dark * 0.7);
		vec3 n_shade = mix(night_cloud_shade_color.rgb, storm_shade_color.rgb * 0.7, dark * 0.7);
		lit = mix(lit, n_lit, night);
		shade = mix(shade, n_shade, night);
		// Rendu « cel » : sommets clairs, bases ombrées en aplats, cœurs épais un peu plus sombres.
		// Sous la chape (pluie, orage), les contrastes s'adoucissent : masse grise et non damier.
		float tone = smoothstep(0.38, 0.5, cl.z);
		float contrast = 1.0 - 0.55 * veil * max(dark, 0.4);
		vec3 ccol = mix(shade, lit, mix(0.45, tone, contrast));
		ccol = mix(ccol, shade * 0.9, cl.y * (1.0 - tone) * 0.5 * contrast);

		col = mix(col, ccol, dens);
		sun_vis *= 1.0 - cl.x;
		stars *= 1.0 - cl.x;

		// Éclair : lueur dans la masse nuageuse autour de flash_dir.
		if (flash > 0.001) {
			float fa = acos(clamp(dot(dir, flash_dir), -1.0, 1.0));
			float core = exp(-fa * fa / 0.07);
			float wide = exp(-fa * fa / 0.5);
			// Lueur dans la masse : seuls les amas épais (bruit propre à l'éclair) s'allument fort.
			float lumps = smoothstep(0.35, 0.72, fbm(uv * 1.8 + vec2(mod(bolt_seed * 0.37, 23.0), mod(bolt_seed * 0.71, 19.0)), oct));
			float mass = max(dens, veil) * (0.15 + 1.85 * lumps * (0.5 + 0.5 * cl.y));
			vec3 glow = flash_color.rgb * flash * (core * mass * 2.4 + wide * 0.14);
			col += glow * energy_comp;
		}
	}
	col += disc_col * sun_disc * sun_vis * (dir.y > -0.02 ? 1.0 : 0.0);
	col += vec3(0.9, 0.93, 1.0) * stars * 2.4 * energy_comp;

	// Trait d'éclair ramifié sous les nuages (flashs forts).
	if (!AT_CUBEMAP_PASS && bolt > 0.001 && dir.y > -0.01) {
		float el_top = asin(clamp(flash_dir.y, 0.0, 1.0));
		float el = asin(clamp(dir.y, -1.0, 1.0));
		float t = 1.0 - el / max(el_top, 0.05);
		if (t > 0.0 && t < 1.02) {
			float az0 = atan(flash_dir.x, flash_dir.z);
			float az = atan(dir.x, dir.z);
			float daz = mod(az - az0 + PI, TAU) - PI;
			float x = daz * cos(el);
			float scale = max(el_top, 0.05) / 0.35;   // trait proportionné à sa hauteur apparente
			float main_d = abs(x - bolt_path(t, 0.0) * scale);
			float w = 0.0018 * (1.0 - 0.5 * t);
			float b = smoothstep(w, w * 0.3, main_d) + exp(-main_d / 0.006) * 0.35;
			// Deux branches qui partent du tronc et s'éteignent.
			for (int k = 0; k < 2; k++) {
				float t0 = 0.22 + float(k) * 0.24 + hash12(vec2(bolt_seed, float(k))) * 0.1;
				float side = hash12(vec2(float(k), bolt_seed + 3.0)) > 0.5 ? 1.0 : -1.0;
				float len = 0.25 + 0.15 * hash12(vec2(bolt_seed + 7.0, float(k)));
				if (t > t0 && t < t0 + len) {
					float s = (t - t0) / len;
					float bx = bolt_path(t0, 0.0) + side * s * 0.05 + bolt_path(t, 13.0 + float(k) * 7.0) * 0.6;
					float bd = abs(x - bx * scale);
					float bw = w * 0.6 * (1.0 - s);
					b += (smoothstep(bw, bw * 0.3, bd) + exp(-bd / 0.004) * 0.2) * (1.0 - s);
				}
			}
			b *= smoothstep(1.02, 0.95, t);
			col += flash_color.rgb * b * bolt * 6.0 * energy_comp;
		}
	}

	c = (v_angle - PI * 0.5) / (PI * 0.5);
	vec3 ground = mix(ground_horizon_color.rgb, ground_bottom_color.rgb, clamp(1.0 - pow(1.0 - c, 1.0 / ground_curve), 0.0, 1.0));
	ground *= ground_energy;
	ground = mix(ground, overcast * 0.8, veil * 0.8);
	ground += flash_color.rgb * flash * 0.1 * energy_comp;
	COLOR = dir.y >= 0.0 ? col : ground;
}
