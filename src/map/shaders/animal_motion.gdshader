shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
uniform int gait = 0; // quadruped, rabbit, fish
uniform float leg_height = 0.65;
uniform float stride = 0.75;
uniform float coat = 1.0;
uniform float preview_clock = -1.0;
varying vec3 local_surface;
varying vec3 coat_colour;
void vertex(){
    local_surface=VERTEX;
    coat_colour=vec3(UV.x,UV.y,UV2.x);
    float gait_group=UV2.y;
    float speed=max(0.0,INSTANCE_CUSTOM.y);
    float moving=smoothstep(0.015,0.16,speed);
    float clock=preview_clock<0.0?TIME:preview_clock;
    float cycle=clock*6.2831853*speed/max(stride,0.08)+INSTANCE_CUSTOM.x*6.2831853;
    if(gait==0 && gait_group<0.7){
        float weight=1.0-smoothstep(0.0,leg_height,VERTEX.y);
        float p=cycle+(gait_group<0.3?0.0:3.14159265);
        VERTEX.z+=cos(p)*stride*0.23*weight*moving;
        VERTEX.y+=max(0.0,sin(p))*leg_height*0.16*weight*moving;
    }else if(gait==1){
        float hop=max(0.0,sin(cycle));
        VERTEX.y+=hop*hop*0.13*moving;
        VERTEX.z*=1.0+0.10*sin(cycle)*moving;
    }else if(gait==2){
        float tail=smoothstep(0.03,0.48,-VERTEX.z);
        VERTEX.x+=sin(cycle- VERTEX.z*8.0)*tail*0.075*moving;
    }
}
void fragment(){
    // Modest coat grain and dorsal shading; no new texture or draw batch.
    float grain=sin(local_surface.x*197.0+sin(local_surface.z*161.0)*2.0)*sin(local_surface.y*113.0+local_surface.z*89.0);
    ALBEDO=coat_colour*(1.0+grain*0.055*coat);
    ROUGHNESS=gait==2?0.48:0.91;
    SPECULAR=gait==2?0.28:0.15;
}
