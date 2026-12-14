shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

varying vec3 land_position;
varying vec3 land_normal;
uniform float map_half = 1000.0;
uniform float detail : hint_range(0.0, 1.0) = 0.75;
uniform vec4 season_tint : source_color = vec4(1.0);
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform bool use_surface_maps = false;
uniform sampler2D variation_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap, repeat_enable;

void vertex() {
	land_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = land_position.xz;
	vec2 patch = texture(variation_map, p / 390.0).rg;
	vec3 smooth_normal = normalize(land_normal);
	float slope = 1.0 - clamp(smooth_normal.y, 0.0, 1.0);
	float distance_m = length(VERTEX);
	float ground_fade = 1.0 - smoothstep(85.0, 310.0, distance_m);
	float stone = max(smoothstep(0.12, 0.36, slope), smoothstep(135.0, 250.0, land_position.y) * 0.74);
	float bank = 1.0 - smoothstep(0.0, 24.0, UV.x + 5.0 * (patch.r - 0.5));
	float green = smoothstep(0.22, 0.73, UV.y * 0.68 + patch.g * 0.42) * (1.0 - bank);
	vec3 turf = mix(vec3(0.21, 0.26, 0.13), vec3(0.35, 0.40, 0.22), patch.r);
	vec3 earth = mix(vec3(0.27, 0.215, 0.147), vec3(0.42, 0.35, 0.23), bank);
	vec3 mineral = mix(vec3(0.32, 0.32, 0.29), vec3(0.44, 0.43, 0.37), patch.g);
	if (use_surface_maps && distance_m < 310.0) {
		float bias = 0.95;
		vec2 slope_uv = mix(p, vec2(p.x + p.y * 0.4, land_position.y * 1.45 + p.y * 0.23), stone);
		turf = mix(turf, texture(grass_albedo, p / 7.8, bias).rgb * 0.83, ground_fade * 0.46);
		earth = mix(earth, texture(soil_albedo, p / 7.1, bias).rgb * mix(0.63, 0.85, bank), ground_fade * 0.57);
		mineral = mix(mineral, texture(rock_albedo, slope_uv / 8.2, bias).rgb * 0.83, ground_fade * 0.63);
		if (detail > 0.64 && distance_m < 115.0) {
			vec2 bump = texture(grass_normal, p / 5.8, 1.0).rg * 2.0 - 1.0;
			vec3 n = normalize(land_normal + vec3(bump.x, 0.0, -bump.y) * 0.13 * green * ground_fade);
			NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		}
	}
	vec3 land = mix(earth, turf * season_tint.rgb, green);
	land = mix(land, COLOR.rgb * 0.66, (1.0 - ground_fade) * 0.38);
	land = mix(land, mineral, stone * (1.0 - bank));
	land *= 1.0 - wetness * 0.18;
	float snow_cover = smoothstep(0.05, 0.85, snow * (0.72 + patch.r * 0.53 + land_position.y * 0.0011) - slope * 1.38);
	snow_cover *= smoothstep(-1.0, 9.0, UV.x);
	land = mix(land, mix(vec3(0.56, 0.65, 0.72), vec3(0.81, 0.85, 0.87), patch.g), snow_cover);
	float apron = smoothstep(map_half + 520.0, map_half + 3400.0, length(p));
	ALBEDO = mix(land, vec3(0.34, 0.40, 0.38), apron * 0.68);
	ROUGHNESS = mix(0.96, 0.73, wetness * (1.0 - snow_cover));
	SPECULAR = 0.12 + wetness * 0.12;
}
