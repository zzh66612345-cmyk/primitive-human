shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D leaf_surface : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 season_tint : source_color = vec4(1.0);
uniform float retention = 1.0;
uniform float cutoff = 0.37;
uniform float snow_amount = 0.0;
varying vec3 branch_pos;
varying float upward;
void vertex(){
    branch_pos=VERTEX;
    upward=clamp(NORMAL.y,0.0,1.0);
}
void fragment(){
    vec4 leaf=texture(leaf_surface,UV)*COLOR;
    ALPHA=leaf.a*retention;
    ALPHA_SCISSOR_THRESHOLD=cutoff;
    vec3 base=leaf.rgb*season_tint.rgb;
    // Accumulation on the upper surfaces of evergreen sprays, with stable
    // patching tied to the branch rather than the camera or frame time.
    float patches=0.5+0.25*sin(branch_pos.x*3.7+branch_pos.z*4.2)+0.25*sin(branch_pos.y*4.3-branch_pos.z*6.1);
    float settled=smoothstep(0.35,0.79,snow_amount*(0.58+0.53*patches+0.28*upward));
    settled*=smoothstep(0.15,0.78,upward)*0.86;
    ALBEDO=mix(base,mix(vec3(0.57,0.65,0.70),vec3(0.88,0.90,0.91),patches),settled);
    ROUGHNESS=mix(0.87,0.95,settled);
    SPECULAR=0.18;
}
