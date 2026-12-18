shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D coat_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D coat_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D coat_roughness : hint_default_white, filter_linear_mipmap;
uniform bool textured = false;
uniform bool vertex_paint = false;
uniform bool normal_mapped = false;
uniform bool roughness_mapped = false;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness_factor = 0.9;
uniform float normal_strength = 1.0;
uniform float metallic_factor = 0.0;
uniform int age_stage = 1;
uniform int gait = 0;
uniform float height_m = 1.0;
uniform float length_m = 1.0;
uniform float stride_m = 0.5;
varying vec3 local_pos;
void vertex() {
    local_pos = VERTEX;
    float pace = max(0.0, INSTANCE_CUSTOM.y);
    float moving = smoothstep(0.02,0.18,pace);
    float cycle = TIME * 6.2831853 * pace / max(stride_m,0.1) + INSTANCE_CUSTOM.x * 6.2831853;
    if (gait == 2) {
        float tail = smoothstep(0.05,0.50,-VERTEX.z/max(length_m,0.01));
        VERTEX.x += sin(cycle*1.7-VERTEX.z*14.0) * tail * length_m * 0.12 * moving;
        VERTEX.y += sin(cycle*0.45) * length_m * 0.025;
    } else if (gait == 1) {
        float hop = max(0.0,sin(cycle));
        VERTEX.y += hop * hop * height_m * 0.19 * moving;
        VERTEX.z *= 1.0 + 0.065*sin(cycle) * moving;
    } else {
        float leg = 1.0-smoothstep(height_m*0.12,height_m*0.43,VERTEX.y);
        float diagonal = VERTEX.x * VERTEX.z > 0.0 ? 0.0 : 3.14159265;
        float t = cycle+diagonal;
        VERTEX.z += cos(t)*stride_m*0.21*leg*moving;
        VERTEX.y += max(0.0,sin(t))*height_m*0.10*leg*moving;
        VERTEX.y += 0.009*sin(cycle*2.0)*height_m*moving*smoothstep(height_m*0.4,height_m,VERTEX.y);
    }
}
void fragment() {
    vec3 coat = base_color.rgb;
    if (textured) coat *= texture(coat_tex, UV).rgb;
    if (vertex_paint) coat *= COLOR.rgb;
    if (age_stage == 0) {
        coat = mix(coat, coat*vec3(1.12,1.035,0.91),0.3);
    } else if (age_stage == 2) {
        float grey = dot(coat,vec3(0.2126,0.7152,0.0722));
        float face = smoothstep(length_m*0.1,length_m*0.48,local_pos.z);
        coat = mix(coat,vec3(grey)*1.12,0.20+face*0.38);
    }
    ALBEDO=coat;
    ROUGHNESS=roughness_factor;
    if (roughness_mapped) ROUGHNESS *= texture(coat_roughness,UV).g;
    METALLIC=metallic_factor;
    if (normal_mapped) {
        NORMAL_MAP=texture(coat_normal,UV).rgb;
        NORMAL_MAP_DEPTH=normal_strength;
    }
}
