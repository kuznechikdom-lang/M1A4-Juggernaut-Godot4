shader_type spatial;

uniform vec4 paint : source_color = vec4(0.23,0.28,0.32,1.0);
uniform vec4 grid_color : source_color = vec4(0.7,0.84,0.86,1.0);
uniform float spacing : hint_range(0.25,8.0) = 2.0;
uniform float grid_weight : hint_range(0.0,1.0) = 0.18;
uniform float grain : hint_range(0.0,0.25) = 0.07;
varying vec3 world_p;
varying vec3 world_n;

void vertex() {
    world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    world_n = MODEL_NORMAL_MATRIX * NORMAL;
}

float noise_at(vec2 p) {
    vec3 a = fract(vec3(p.xyx)*vec3(0.1031,0.1030,0.0973));
    a += dot(a,a.yzx+33.33);
    return fract((a.x+a.y)*a.z);
}

void fragment() {
    vec3 n = abs(world_n);
    vec2 p = n.y >= max(n.x,n.z) ? world_p.xz : (n.z > n.x ? world_p.xy : world_p.zy);
    vec2 cell = p/spacing;
    vec2 fw = max(fwidth(cell),vec2(0.0001));
    vec2 d = abs(fract(cell-0.5)-0.5);
    vec2 ink = 1.0-smoothstep(vec2(0.0),fw*1.15+0.002,d);
    float line = max(ink.x,ink.y)*(1.0-smoothstep(0.04,0.25,max(fw.x,fw.y)));
    float fleck = (noise_at(floor(p*90.0))-0.5)*(1.0-smoothstep(0.01,0.07,length(fwidth(p))));
    ALBEDO = mix(paint.rgb,grid_color.rgb,grid_weight*line)*(1.0+2.0*grain*fleck);
    ROUGHNESS = clamp(0.78+fleck*0.19-line*0.12,0.25,1.0);
}
