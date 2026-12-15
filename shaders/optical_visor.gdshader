shader_type canvas_item;
render_mode unshaded;
uniform float vignette : hint_range(0.0,0.5) = 0.21;
uniform float scan_strength : hint_range(0.0,0.1) = 0.019;
void fragment() {
    vec2 p = abs(UV*2.0-1.0);
    float rim = smoothstep(0.20,1.40,dot(p,p));
    float scan = 0.5+0.5*sin(FRAGCOORD.y*2.0943951);
    COLOR = vec4(0.008,0.066,0.095,vignette*rim+scan_strength*scan);
}
