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
uniform float leg_top = 0.4;
uniform float leg_divider = 0.0;
varying vec3 local_pos;
// Phase is integrated from actual interpolated travel distance, not TIME
// multiplied by changing speed. Positive Z is forward on every source mesh.
vec2 foot_cycle(float phase, float stride, float lift) {
    float t = fract(phase);
    float span = stride * 0.68;
    if (t < 0.68) {
        return vec2(mix(span*0.5,-span*0.5,t/0.68),0.0);
    }
    float u = (t-0.68)/0.32;
    return vec2(mix(-span*0.5,span*0.5,smoothstep(0.0,1.0,u)),sin(3.14159265*u)*lift);
}
void vertex() {
    local_pos = VERTEX;
    float phase = INSTANCE_CUSTOM.x;
    float moving = clamp(INSTANCE_CUSTOM.y,0.0,1.0);
    if (gait == 2) {
        float tail = smoothstep(0.05,0.50,-VERTEX.z/max(length_m,0.01));
        VERTEX.x += sin(phase*6.2831853-VERTEX.z*14.0)*tail*length_m*0.10*moving;
    } else if (gait == 1) {
        float hop = max(0.0,sin(phase*6.2831853));
        float leg = 1.0-smoothstep(0.025,leg_top,VERTEX.y);
        vec2 step = foot_cycle(phase+(VERTEX.z>leg_divider?0.55:0.0),stride_m*0.75,leg_top*0.16);
        VERTEX.z += step.x*leg*moving;
        VERTEX.y += step.y*leg*moving+hop*hop*height_m*0.10*moving;
    } else {
        float leg = 1.0-smoothstep(0.02,leg_top,VERTEX.y);
        bool front = VERTEX.z > leg_divider;
        bool right = VERTEX.x > 0.0;
        // Four-beat walk. Each hoof is planted through 68% of its cycle,
        // travelling backwards relative to the ground in the stance phase.
        float offset = (front ? 0.0 : 0.75) + (right ? 0.5 : 0.0);
        vec2 step = foot_cycle(phase+offset,stride_m,leg_top*0.18);
        VERTEX.z += step.x*leg*moving;
        VERTEX.y += step.y*leg*moving;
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
