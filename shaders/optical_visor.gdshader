shader_type canvas_item;
render_mode unshaded;
uniform float vignette : hint_range(0.0,0.5) = 0.21;
uniform float scan_strength : hint_range(0.0,0.1) = 0.019;
uniform sampler2D frame : hint_screen_texture, filter_linear, repeat_disable;
uniform float speed_ratio : hint_range(0.0,1.0) = 0.0;
uniform float drift_intensity : hint_range(0.0,1.0) = 0.0;
uniform float dash_pulse : hint_range(0.0,1.0) = 0.0;
void fragment() {
    vec2 p = abs(UV*2.0-1.0);
    float rim = smoothstep(0.20,1.40,dot(p,p));
    float scan = 0.5+0.5*sin(FRAGCOORD.y*2.0943951);
    vec3 shade = vec3(0.008,0.066,0.095);
    float amount = vignette*rim+scan_strength*scan;
    float surge = max(speed_ratio,drift_intensity);
    vec2 ray = SCREEN_UV-0.5;
    float edge = surge*smoothstep(0.21,0.62,length(ray));
    if (edge>0.0) {
        vec2 shift = ray*edge*0.004;
        vec3 col = vec3(0.0);
        for (int i=0; i<5; i++) {
            vec2 tap = SCREEN_UV-ray*float(i)*0.0045*edge;
            col += vec3(texture(frame,tap+shift).r, texture(frame,tap).g, texture(frame,tap-shift).b);
        }
        col = (col*0.2-0.45)*(1.0+edge*0.09)+0.45;
        if (dash_pulse>0.0) {
            float angle = atan(ray.y,ray.x);
            float streak = pow(abs(sin(angle*106.0+sin(angle*33.0)*7.0)),32.0);
            float wave = 0.5+0.5*sin(length(ray)*33.0-TIME*36.0+angle*7.0);
            col += vec3(0.35,0.78,1.0)*edge*streak*wave*dash_pulse*.33;
        }
        COLOR = vec4(mix(col,shade,amount),1.0);
    } else {
        COLOR = vec4(shade,amount);
    }
}
