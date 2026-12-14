shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 land_position;
varying vec3 land_normal;
uniform float map_half = 1000.0;
uniform float detail : hint_range(0.0, 1.0) = 0.75;
uniform vec4 season_tint : source_color = vec4(1.0);
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

float hash2(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	land_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = land_position.xz;
	float macro = noise2(p * 0.018);
	float patch = noise2(p * 0.11 + vec2(macro * 4.0));
	float fine = 0.5;
	float near_mask = 1.0 - smoothstep(32.0, 150.0, length(VERTEX));
	if (detail > 0.35 && near_mask > 0.03) {
		fine = noise2(p * 1.8 + vec2(patch));
	}
	float slope = 1.0 - clamp(normalize(land_normal).y, 0.0, 1.0);
	float bank = UV.x;
	float moisture = clamp(UV.y, 0.0, 1.0);
	float exposed = max(smoothstep(0.16, 0.43, slope), smoothstep(100.0, 185.0, land_position.y) * 0.66);
	float grass_mask = smoothstep(0.27, 0.69, patch * 0.68 + moisture * 0.32);
	vec3 grass = mix(vec3(0.28, 0.34, 0.13), vec3(0.40, 0.48, 0.23), macro);
	vec3 soil = mix(vec3(0.35, 0.26, 0.16), vec3(0.48, 0.38, 0.25), patch);
	vec3 land = mix(soil, grass, grass_mask);
	land = mix(land, COLOR.rgb, 0.40);
	float strata = noise2(vec2(p.x * 0.075 + p.y * 0.028, land_position.y * 0.46 + macro * 3.4));
	vec3 rock = mix(vec3(0.35, 0.34, 0.30), vec3(0.55, 0.53, 0.48), strata);
	land = mix(land * season_tint.rgb, rock, exposed);
	vec3 shore = mix(vec3(0.34, 0.27, 0.18), vec3(0.58, 0.49, 0.32), patch);
	land = mix(shore, land, smoothstep(0.0, 22.0, bank + patch * 7.0));
	land *= 0.92 + 0.16 * macro + (fine - 0.5) * 0.11 * near_mask * detail;
	land *= 1.0 - wetness * (0.12 + 0.10 * (1.0 - exposed));
	// Large, stable snow patches follow altitude and slope, not screen-space grain.
	float snow_cover = smoothstep(0.08, 0.82, snow * (0.78 + 0.48 * macro + 0.19 * smoothstep(50.0, 175.0, land_position.y)) - slope * 0.95);
	snow_cover *= smoothstep(-1.0, 7.0, bank);
	land = mix(land, mix(vec3(0.68,0.73,0.78),vec3(0.88,0.90,0.91),macro), snow_cover);
	// Near surface relief: inexpensive procedural detail, disabled on low quality.
	if (detail > 0.50 && near_mask > 0.03) {
		float dx = noise2((p + vec2(0.22,0.0)) * 1.8 + vec2(patch)) - fine;
		float dz = noise2((p + vec2(0.0,0.22)) * 1.8 + vec2(patch)) - fine;
		vec3 n = normalize(land_normal + vec3(dx,0.0,dz) * 0.16 * near_mask * detail);
		NORMAL = normalize((VIEW_MATRIX * vec4(n,0.0)).xyz);
	}
	float apron = smoothstep(150.0, 770.0, max(abs(p.x),abs(p.y)) - map_half);
	ALBEDO = mix(land, vec3(0.39,0.45,0.36), apron * 0.34);
	ROUGHNESS = mix(0.94,0.66,wetness * (1.0-snow_cover));
	SPECULAR = 0.18 + wetness * 0.10;
}
