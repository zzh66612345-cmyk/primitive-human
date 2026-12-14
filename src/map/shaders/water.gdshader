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
	vec3 local_normal = normalize(vec3(wave.x * quality * 0.38, 1.0, wave.y * quality * 0.38));
	NORMAL = normalize((VIEW_MATRIX * vec4(local_normal, 0.0)).xyz);
	float fresnel = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	fresnel *= fresnel;
	fresnel *= fresnel;
	vec3 shore = mix(vec3(0.37,0.32,0.20), vec3(0.21,0.36,0.29), smoothstep(0.0,1.2,depth));
	vec3 water = mix(shore, vec3(0.046,0.13,0.118), smoothstep(0.42,6.4,depth));
	ALBEDO = mix(water, reflection_tint.rgb * 0.74, fresnel * 0.58 + 0.03);
	ROUGHNESS = mix(0.41,0.29,quality) + storm * 0.17;
	SPECULAR = 0.32 + quality * 0.12;
}
