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
	float t = TIME * mix(0.72,0.26,lake);
	// Aperiodic advection and distance filtering replace the crossed sine grid.
	vec2 flow = vec2(0.19,-0.62)*t;
	vec2 warp = vec2(noise2(p*0.025),noise2(p*0.025+vec2(14.7,8.1)))*5.8;
	vec2 u = p*0.18+warp+flow;
	vec2 v = mat2(vec2(0.62,0.78),vec2(-0.78,0.62))*p*0.43 + warp*0.7-flow*0.54;
	float n1 = noise2(u);
	float n2 = noise2(v);
	float near_water = 1.0-smoothstep(32.0,190.0,length(VERTEX));
	float ripple = (n1-0.5)*0.42+(n2-0.5)*0.22*near_water;
	float wave = (noise2(u+vec2(3.9,7.2))-0.5)*0.42+(noise2(v+vec2(4.8,1.4))-0.5)*0.22*near_water;
	float force = mix(0.035,0.12,quality)*(1.0+storm*0.55);
	vec3 n = normalize(vec3(ripple*force,1.0,wave*force));
	NORMAL = normalize((VIEW_MATRIX*vec4(n,0.0)).xyz);
	float fresnel = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),4.0);
	vec3 shallow = mix(vec3(0.43,0.42,0.25),vec3(0.27,0.46,0.35),smoothstep(0.0,1.1,depth));
	vec3 water = mix(shallow,vec3(0.055,0.18,0.17),deep);
	float foam = (1.0-smoothstep(0.08,0.43,depth)) * smoothstep(0.65,0.91,noise2(p * 0.75 + vec2(t*0.1)));
	water = mix(water,vec3(0.68,0.70,0.59),foam*0.32);
	ALBEDO = mix(water + ripple*0.012,reflection_tint.rgb,fresnel*0.64+0.025);
	ROUGHNESS = mix(0.32,0.14,quality) + storm*0.19;
	SPECULAR = 0.36 + quality*0.12;
}
