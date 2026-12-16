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
uniform bool use_forest_floor = false;
uniform sampler2D forest_cover_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D forest_floor_detail : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D variation_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap, repeat_enable;

// World-space projections preserve scale on vertical and diagonal slopes.
vec3 rock_triplanar(vec3 position, vec3 normal, float bias) {
	vec3 weight = pow(abs(normal), vec3(4.0));
	weight /= max(dot(weight, vec3(1.0)), 0.0001);
	vec3 result = vec3(0.0);
	if (weight.x > 0.025) {
		result += texture(rock_albedo, position.zy / 8.2, bias).rgb * weight.x;
	}
	if (weight.y > 0.025) {
		result += texture(rock_albedo, position.xz / 8.2, bias).rgb * weight.y;
	}
	if (weight.z > 0.025) {
		result += texture(rock_albedo, position.xy / 8.2, bias).rgb * weight.z;
	}
	float used = (weight.x > 0.025 ? weight.x : 0.0) + (weight.y > 0.025 ? weight.y : 0.0) + (weight.z > 0.025 ? weight.z : 0.0);
	return result / max(used, 0.0001);
}
void vertex() {
	land_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = land_position.xz;
	vec2 patch = texture(variation_map, p / 390.0).rg;
	// A second world-space scale breaks up the uniform green carpet without extra geometry.
	float micro_patch = texture(variation_map, p / 43.0 + vec2(0.31, 0.67)).g;
	patch.r = mix(patch.r, micro_patch, 0.34);
	float exterior = max(0.0,max(abs(p.x),abs(p.y))-map_half);
	float outer_blend = smoothstep(0.0,220.0,exterior);
	vec3 smooth_normal = normalize(mix(land_normal,vec3(0.0,1.0,0.0),outer_blend*0.92));
	if (exterior > 0.0) {
		NORMAL = normalize((VIEW_MATRIX * vec4(smooth_normal,0.0)).xyz);
	}
	float slope = 1.0 - clamp(smooth_normal.y, 0.0, 1.0);
	float distance_m = length(VERTEX);
	float ground_fade = 1.0 - smoothstep(85.0, 310.0, distance_m);
	float stone = max(smoothstep(0.10, 0.32, slope), smoothstep(135.0, 250.0, land_position.y) * 0.74);
	// Shared signed bank distance covers rivers, tributaries and lakes.
	float bank_distance = UV.x + 8.0 * (patch.r - 0.5) + 3.0 * (micro_patch - 0.5);
	float bank_width = mix(31.0, 57.0, patch.g);
	float bank = 1.0 - smoothstep(bank_width * 0.48, bank_width, bank_distance);
	float shore_wet = 1.0 - smoothstep(3.0, bank_width * 0.78, bank_distance);
	// Meadow tufts and exposed soil form world-anchored, irregular patches.
	float meadow_patch = texture(variation_map,p/8.7+vec2(0.64,0.13)).r;
	float bare = smoothstep(0.58,0.84,0.67*meadow_patch+0.33*micro_patch);
	float green = smoothstep(0.22,0.73,UV.y*0.68+patch.g*0.42)*(1.0-bank);
	green *= 1.0-bare*0.42;
	vec3 turf = mix(vec3(0.145, 0.205, 0.115), vec3(0.34, 0.39, 0.24), patch.r);
	vec3 earth = mix(vec3(0.27, 0.215, 0.147), vec3(0.32, 0.25, 0.17), bank);
	vec3 damp_silt = mix(vec3(0.15, 0.115, 0.083), vec3(0.25, 0.195, 0.139), patch.r);
	vec3 mineral = mix(vec3(0.25, 0.255, 0.23), vec3(0.46, 0.445, 0.405), patch.g);
	if (use_surface_maps && ground_fade > 0.0) {
		float bias = mix(-0.10,0.55,smoothstep(22.0,180.0,distance_m));
		// Rock samples only where mineral cover is visible; grass and soil remain planar.
		turf = mix(turf, texture(grass_albedo, p / 7.8, bias).rgb * 0.83, ground_fade * 0.65);
		earth = mix(earth, texture(soil_albedo, p / 7.1, bias).rgb * mix(0.63, 0.69, bank), ground_fade * 0.68);
		// Normal detail fades continuously and mixes soil with grass.
		float bump_weight=smoothstep(0.48,0.8,detail)*(1.0-smoothstep(28.0,135.0,distance_m));
		if (bump_weight>0.0) {
			vec2 grassy=texture(grass_normal,p/3.1,0.30).rg*2.0-1.0;
			vec2 earthy=texture(soil_normal,p/3.4,0.45).rg*2.0-1.0;
			vec2 bump=mix(earthy,grassy,green);
			vec3 n=normalize(smooth_normal+vec3(bump.x,0.0,-bump.y)*0.24*bump_weight*(1.0-stone*0.7));
			NORMAL=normalize((VIEW_MATRIX*vec4(n,0.0)).xyz);
		}
	}
	// Distant exposed ridges retain coarse strata without expensive normal sampling.
	if (use_surface_maps && stone>0.04) {
		float far_mix=smoothstep(90.0,420.0,distance_m);
		float ridge=texture(variation_map,p/67.0+vec2(land_position.y/83.0,0.17)).r;
		vec3 rock_tex=rock_triplanar(land_position,smooth_normal,mix(0.20,1.6,far_mix));
		float strata=texture(rock_albedo,p/43.0,0.5).r;
		mineral=mix(mineral,rock_tex*mix(0.83,0.90,far_mix),mix(0.75,0.46,far_mix)*smoothstep(0.04,0.16,stone));
		mineral*=mix(1.0,mix(0.82,1.15,ridge)*mix(0.85,1.15,strata),far_mix);
	}
	// Geological layers follow height and lateral folds, rather than a flat
	// grey mountain tint. Broad bands remain readable at strategic zoom.
	float folded_height=land_position.y+sin(p.x*0.009+p.y*0.004)*18.0+(patch.r-0.5)*24.0;
	float bands=sin(folded_height*0.29+sin(p.y*0.027)*0.72);
	float seam=smoothstep(0.67,0.98,bands);
	float rock_exposure=stone*smoothstep(0.08,0.29,slope);
	mineral*=mix(1.0,0.74+0.20*(1.0-seam)+0.13*patch.g,rock_exposure*0.34);
	// Keep the existing soil texture visible under the semi-realistic wet tint.
	earth = mix(earth, mix(damp_silt, earth * vec3(0.68, 0.63, 0.58), 0.42), shore_wet * 0.88);
	vec3 land = mix(earth, turf * season_tint.rgb, green);
	land *= 1.0-0.12*bare*(1.0-bank)*(1.0-stone);
	land = mix(land, COLOR.rgb * 0.66, (1.0 - ground_fade) * 0.38 * (1.0 - bank * 0.88));
	land = mix(land, mineral, stone * (1.0 - bank));
	if (use_forest_floor && max(abs(p.x), abs(p.y)) < map_half) {
		vec2 woodland = texture(forest_cover_map, p / (2.0 * map_half) + 0.5).rg;
		float cover = woodland.r * smoothstep(5.0, 25.0, bank_distance) * (1.0 - shore_wet * 0.82);
		if (cover > 0.018) {
			vec3 humus = mix(earth * 0.77, vec3(0.24, 0.187, 0.124), patch.r);
			if (distance_m < 145.0) {
				vec3 leaf_litter = texture(forest_floor_detail, p / 3.1).rgb;
				humus = mix(humus, leaf_litter, 0.66 * (1.0 - smoothstep(65.0, 145.0, distance_m)));
			}
			float nearby = 1.0 - smoothstep(34.0, 136.0, distance_m);
			land = mix(land, humus, cover * mix(0.48, 0.74, nearby) * (0.83 + micro_patch * 0.17));
			land *= 1.0 - woodland.g * cover * 0.22 * nearby;
			vec3 canopy_tone = mix(vec3(0.13,0.21,0.11),vec3(0.24,0.30,0.15),micro_patch);
			// Distant crowns remain legible from the same deterministic forest mask.
			float far_canopy = smoothstep(550.0,1650.0,distance_m);
			float canopy_mask = clamp(cover*2.5,0.0,1.0);
			land = mix(land,canopy_tone,canopy_mask*far_canopy*0.92*(1.0-snow));
			land *= 1.0 - woodland.g * far_canopy * 0.23 * (1.0-snow);
		}
	}
	land *= 1.0 - wetness * 0.18;
	// Stable world-space thaw patches; snow depth follows elevation, exposure,
	// wind-scoured rock and wet banks rather than a uniform white overlay.
	float drift = texture(variation_map,p / 19.0 + vec2(0.17,0.41)).r;
	float shade_slope = max(0.0,smooth_normal.z) * 0.16;
	float elevation = clamp((land_position.y-35.0)/240.0,0.0,1.0);
	float accumulation = snow*(0.70+0.43*patch.r+0.40*drift+0.36*elevation+shade_slope);
	float threshold = 0.23+0.49*slope+0.30*micro_patch;
	float snow_cover = smoothstep(threshold-0.07,threshold+0.22,accumulation)*smoothstep(0.0,0.16,snow);
	snow_cover *= smoothstep(-1.0, 24.0, bank_distance);
	snow_cover *= 1.0-stone*0.42*smoothstep(0.13,0.40,slope);
	// Wind-scoured patches expose some meadow and leaf litter even in midwinter.
	snow_cover *= 1.0-0.20*smoothstep(0.60,0.87,drift)*(1.0-elevation);
	vec3 snow_tone = mix(vec3(0.58,0.65,0.71),vec3(0.88,0.89,0.89),mix(patch.g,drift,0.38));
	land = mix(land, snow_tone, snow_cover);
	float apron = smoothstep(0.0, 550.0, exterior);
	// The backdrop shares the same seasonal climate; fading toward a green
	// horizon in winter produces a visible square around the playable map.
	vec3 exterior_tone = mix(vec3(0.30,0.36,0.32),snow_tone,snow_cover);
	ALBEDO = mix(land, exterior_tone, apron * 0.82);
	float damp = max(shore_wet * 0.76, wetness) * (1.0 - snow_cover);
	ROUGHNESS = mix(0.96, 0.64, damp);
	SPECULAR = 0.12 + damp * 0.12;
}
