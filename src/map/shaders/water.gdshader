shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

varying vec3 water_position;
uniform float quality : hint_range(0.0, 1.0) = 0.55;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform vec4 reflection_tint : source_color = vec4(0.52,0.68,0.77,1.0);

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
	water_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p = water_position.xz;
	float depth = COLOR.r * 12.0;
	float deep = smoothstep(0.3,6.5,depth);
	float lake = COLOR.g;
	float t = TIME * mix(1.0,0.55,lake);
	float variation = noise2(p * 0.024);
	float a = dot(p,vec2(0.38,0.71)) + variation * 5.0 - t * 1.08;
	float b = dot(p,vec2(-0.93,0.32)) + variation * 2.7 - t * 1.52;
	float c = dot(p,vec2(1.63,1.05)) - t * 2.2;
	float ripple = sin(a) * 0.45 + sin(b) * 0.32 + sin(c) * 0.15 * quality;
	float wave = cos(a) * 0.28 + cos(b) * 0.45 + cos(c) * 0.16 * quality;
	float force = mix(0.026,0.069,quality) * (1.0+storm*0.65);
	vec3 n = normalize(vec3(ripple*force,1.0,wave*force));
	NORMAL = normalize((VIEW_MATRIX * vec4(n,0.0)).xyz);
	float fresnel = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),4.0);
	vec3 shallow = mix(vec3(0.43,0.42,0.25),vec3(0.27,0.46,0.35),smoothstep(0.0,1.1,depth));
	vec3 water = mix(shallow,vec3(0.075,0.27,0.28),deep);
	float foam = (1.0-smoothstep(0.08,0.43,depth)) * smoothstep(0.65,0.91,noise2(p * 0.75 + vec2(t*0.1)));
	water = mix(water,vec3(0.68,0.70,0.59),foam*0.32);
	ALBEDO = mix(water + ripple*0.012,reflection_tint.rgb,fresnel*0.74+0.08);
	ROUGHNESS = mix(0.32,0.14,quality) + storm*0.19;
	SPECULAR = 0.55 + quality*0.18;
}
