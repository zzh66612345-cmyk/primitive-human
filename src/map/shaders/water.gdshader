shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

varying vec3 water_position;
uniform float quality : hint_range(0.0, 1.0) = 0.55;

void vertex() {
	water_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = water_position.xz;
	float clock = TIME;
	float ripples = sin(p.x * 0.54 + p.y * 0.29 - clock * 1.6)
		+ 0.52 * sin(p.y * 0.88 - p.x * 0.33 - clock * 2.3);
	float wave_y = cos(p.y * 1.09 + p.x * 0.51 - clock * 2.8);
	vec3 local_normal = normalize(vec3(ripples * 0.043 * quality, 1.0, wave_y * 0.079 * quality));
	NORMAL = normalize((VIEW_MATRIX * vec4(local_normal, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.3);
	float edge = smoothstep(0.0, 0.23, min(UV.x, 1.0 - UV.x));
	vec3 tint = mix(vec3(0.225, 0.332, 0.294), vec3(0.081, 0.223, 0.238), edge);
	ALBEDO = mix(tint + ripples * 0.008, vec3(0.49, 0.57, 0.56), fresnel * 0.70);
	ROUGHNESS = mix(0.44, 0.16, quality);
	SPECULAR = mix(0.28, 0.72, quality);
}
