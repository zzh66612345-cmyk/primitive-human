shader_type sky;
uniform vec4 zenith : source_color = vec4(0.22,0.45,0.70,1.0);
uniform vec4 horizon : source_color = vec4(0.68,0.77,0.82,1.0);
uniform float cloud_cover : hint_range(0.0,1.0) = 0.30;
uniform float cloud_dark : hint_range(0.0,1.0) = 0.0;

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
void sky() {
	float height = max(EYEDIR.y,0.0);
	vec3 colour = mix(horizon.rgb,zenith.rgb,pow(height,0.60));
	vec2 p = EYEDIR.xz / max(0.13,height+0.14) * 3.4;
	float clouds = noise2(p)*0.50 + noise2(p*2.2+vec2(6.4))*0.28 + noise2(p*4.6-vec2(3.1))*0.15 + noise2(p*9.2+vec2(8.1))*0.07;
	float edge = mix(0.77,0.26,cloud_cover);
	float mask = smoothstep(edge-0.08,edge+0.12,clouds) * smoothstep(0.015,0.16,height);
	vec3 cloud = mix(vec3(0.91,0.92,0.91),vec3(0.30,0.35,0.42),cloud_dark);
	float cloud_light = noise2(p+vec2(0.13,0.09));
	cloud *= mix(0.77,1.12,smoothstep(0.26,0.68,cloud_light));
	cloud = mix(cloud, horizon.rgb, (1.0-smoothstep(0.025,0.25,height))*0.55);
	colour = mix(colour,cloud,mask);
	if (LIGHT0_ENABLED) {
		float sun = max(0.0,dot(EYEDIR,LIGHT0_DIRECTION));
		colour += vec3(0.95,0.77,0.47) * (pow(sun,52.0)*0.11+smoothstep(0.9996,0.9999,sun)*0.65) * (1.0-mask) * (1.0-cloud_dark);
	}
	COLOR = mix(vec3(0.43,0.49,0.44),colour,smoothstep(-0.13,0.015,EYEDIR.y));
}
