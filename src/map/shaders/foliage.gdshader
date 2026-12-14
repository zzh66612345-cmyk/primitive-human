shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D silhouette : filter_linear_mipmap, repeat_disable;
uniform float leaf_loss : hint_range(0.0, 1.0) = 0.0;
uniform vec4 season_tint : source_color = vec4(1.0);

void fragment() {
	bool leaf = UV.x >= 0.0;
	float mask = leaf ? texture(silhouette, UV).r : 1.0;
	ALPHA = mask;
	ALPHA_SCISSOR_THRESHOLD = mix(0.40, 0.90, leaf_loss);
	ALBEDO = COLOR.rgb * (leaf ? season_tint.rgb * mix(0.74, 1.03, mask) : vec3(1.0));
	ROUGHNESS = 1.0;
	if (leaf) {
		vec3 upper = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		NORMAL = normalize(mix(upper, FRONT_FACING ? NORMAL : -NORMAL, 0.38));
	}
}
