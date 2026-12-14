shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 land_position;
uniform float map_half = 1000.0;
uniform float detail : hint_range(0.0, 1.0) = 0.75;
uniform vec4 season_tint : source_color = vec4(1.0);
uniform float snow : hint_range(0.0, 1.0) = 0.0;

float ground_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(ground_hash(i), ground_hash(i + vec2(1.0, 0.0)), f.x),
		mix(ground_hash(i + vec2(0.0, 1.0)), ground_hash(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	land_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float mottled = value_noise(land_position.xz * 0.37);
	float grain = value_noise(land_position.xz * 3.72);
	float distance_mask = 1.0 - smoothstep(25.0, 190.0, length(VERTEX));
	float value = 0.88 + mottled * 0.24 + (grain - 0.5) * 0.17 * detail * distance_mask;
	float apron = smoothstep(115.0, 735.0, max(abs(land_position.x), abs(land_position.z)) - map_half);
	vec3 seasonal = COLOR.rgb * season_tint.rgb * value;
	ALBEDO = mix(seasonal, vec3(0.78, 0.83, 0.86), snow * smoothstep(0.12, 0.73, mottled)) * (1.0 - apron);
	EMISSION = vec3(0.397, 0.429, 0.361) * apron;
	ROUGHNESS = 0.94;
	SPECULAR = 0.22;
}
