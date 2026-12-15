shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 hot : source_color = vec4(1.0,0.86,0.32,1.0);
uniform vec4 ember : source_color = vec4(1.0,0.18,0.015,1.0);
uniform float energy : hint_range(0.0,12.0) = 4.5;
uniform bool ribbon = false;
uniform bool soft = false;
void vertex() {
    if (soft) {
        float s = length(MODEL_MATRIX[0].xyz);
        MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0]*s,INV_VIEW_MATRIX[1]*s,INV_VIEW_MATRIX[2]*s,MODEL_MATRIX[3]);
    }
}
void fragment() {
    float heat = clamp(COLOR.a,0.0,1.0);
    float falloff = 1.0;
    if (ribbon) {
        falloff = pow(max(0.0,1.0-abs(UV.x*2.0-1.0)),1.6);
        heat *= 0.53+0.47*falloff;
    } else if (soft) {
        falloff = 1.0-smoothstep(0.08,0.50,length(UV-0.5));
    }
    vec3 tint = mix(ember.rgb,hot.rgb,heat*heat);
    ALBEDO = tint*energy;
    ALPHA = falloff*COLOR.a;
}
