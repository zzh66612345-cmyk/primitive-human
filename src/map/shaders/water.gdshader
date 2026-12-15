shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

varying vec3 water_position;
uniform sampler2D flow_map : filter_linear_mipmap, repeat_enable;
uniform float quality : hint_range(0.0, 1.0) = 0.55;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform vec4 reflection_tint : source_color = vec4(0.49, 0.63, 0.70, 1.0);

void vertex() {
	water_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = water_position.xz;
	float depth = COLOR.r * 12.0;
	float near_water = 1.0 - smoothstep(45.0, 220.0, length(VERTEX));
	float t = TIME * mix(0.039, 0.014, COLOR.g);
	vec2 wave = texture(flow_map, p * 0.024 - vec2(0.13, 1.0) * t, 0.6).rg - vec2(0.5);
	if (quality > 0.39 && near_water > 0.0) {
		vec2 rotation = vec2(0.62 * p.x + 0.78 * p.y, -0.78 * p.x + 0.62 * p.y);
		wave += (texture(flow_map, rotation * 0.051 + vec2(t * 0.21, t * 0.46), 0.85).rg - vec2(0.5)) * (0.36 + storm * 0.31) * near_water;
	}
	// Calm lakes retain smaller ripples; flowing reaches show directional texture.
	float ripple_strength = mix(0.48, 0.26, COLOR.g) * (0.86 + storm * 0.54);
	vec3 local_normal = normalize(vec3(wave.x * quality * ripple_strength, 1.0, wave.y * quality * ripple_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(local_normal, 0.0)).xyz);
	float fresnel = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	fresnel *= fresnel;
	fresnel *= fresnel;
	// Opaque depth-colour approximation, not screen-space refraction or a second render pass.
	float bed_detail = clamp(0.5 + wave.x * 0.85 + wave.y * 0.28, 0.0, 1.0);
	// Match the ground shader's damp brown silt at the waterline.
	vec3 sediment = mix(vec3(0.17,0.13,0.095), vec3(0.27,0.215,0.155), bed_detail);
	vec3 shallows = mix(sediment, vec3(0.15,0.27,0.22), smoothstep(0.02,1.45,depth));
	vec3 water = mix(shallows, vec3(0.035,0.085,0.073), smoothstep(0.65,7.2,depth));
	float ripple_light = clamp(wave.x * 0.10 + wave.y * 0.06, -0.09, 0.09) * near_water;
	water *= 1.0 + ripple_light;
	float reflection = (0.04 + fresnel * (0.50 - storm * 0.10)) * mix(0.32, 1.0, smoothstep(0.0, 1.8, depth));
	ALBEDO = mix(water, reflection_tint.rgb * (0.61 - storm * 0.12), reflection);
	ROUGHNESS = mix(0.36,0.24,quality) + storm * 0.23;
	SPECULAR = 0.24 + quality * 0.10;
}
