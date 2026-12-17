extends Node3D
## Only the F6 showcase owns a floor, camera or input. Instantiated enemies
## stay independent of the host scene and use its environment and controls.
const PALE := Color("#dbe7f0")
const SIGNAL := Color("#ff504a")
var actor: Node3D
var camera := Camera3D.new()
var azimuth := -.86
var elevation := .326
var radius := 17.45
var cue: Label
var focus := Vector3.ZERO

func _ready() -> void:
    top_level = true
    actor = get_parent()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    studio()
    deck()
    overlay()
    add_child(camera)
    camera.fov = 34.0
    camera.far = 250.0
    camera.make_current()
    actor.player.animation_finished.connect(_finished)

func studio() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#202b38")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#c4d2ec")
    env.ambient_light_energy = .86
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.glow_enabled = true
    env.glow_intensity = .34
    env.tonemap_exposure = .76
    env.ssao_enabled = true
    env.ssao_radius = .38
    env.ssao_intensity = 2.0
    var world := WorldEnvironment.new()
    world.environment = env
    add_child(world)
    for spec in [[Vector3(-3, 7, -5), Color("#ffeada"), 1.45], [Vector3(2, 4, 8), Color("#bedfff"), 1.65], [Vector3(3, 2, -4), Color("#acc9f3"), .77]]:
        var key := DirectionalLight3D.new()
        add_child(key)
        key.look_at(-spec[0])
        key.light_color = spec[1]
        key.light_energy = spec[2]
        key.shadow_enabled = spec[2] == 1.45
        key.light_specular = .34
        key.light_angular_distance = 1.5

func deck() -> void:
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    shape.shape = WorldBoundaryShape3D.new()
    floor_body.add_child(shape)
    add_child(floor_body)
    var plate := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(260, 260)
    var mat := ShaderMaterial.new()
    mat.shader = Shader.new()
    mat.shader.code = """
shader_type spatial;
render_mode specular_disabled;
varying vec2 ground;
void vertex(){ ground = VERTEX.xz; }
void fragment(){
    float r = length(ground);
    vec2 grid = abs(fract(ground * .5 + .5)-.5) / max(fwidth(ground * .5), vec2(.0001));
    float line = 1.0 - clamp(min(grid.x,grid.y),0.,1.);
    float ink = (1.-smoothstep(.0,.017,abs(r-6.38))) + .35*(1.-smoothstep(.0,.013,abs(r-6.75)));
    ALBEDO = vec3(.034,.046,.069) * (1. + line*.23 + ink*.86) * (1.-smoothstep(5.,30.,r));
    EMISSION = vec3(.012,.021,.036);
    ROUGHNESS = .91;
}
"""
    plane.material = mat
    plate.mesh = plane
    add_child(plate)
    var paint := ImmediateMesh.new()
    var strokes := MeshInstance3D.new()
    strokes.mesh = paint
    strokes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(strokes)
    var ink := StandardMaterial3D.new()
    ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ink.albedo_color = Color("#8296a3")
    paint.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ink)
    for i in 360:
        var side := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(i))
        var along := side.cross(Vector3.UP)
        var inner := 6.42 if i % 10 == 0 else 6.57
        var width := .024 if i % 10 == 0 else .009
        for pt in [[inner,-1], [6.64,-1], [6.64,1], [inner,-1], [6.64,1], [inner,1]]:
            paint.surface_add_vertex(side * pt[0] + along * width * pt[1] + Vector3.UP * .005)
    paint.surface_end()

func label_at(words: String, x: int, y: int, size: int, tint: Color, canvas: CanvasLayer) -> Label:
    var label := Label.new()
    label.text = words
    label.position = Vector2(x, y)
    label.add_theme_font_size_override("font_size", size)
    label.add_theme_color_override("font_color", tint)
    label.add_theme_color_override("font_shadow_color", Color(0,0,0,.4))
    label.add_theme_constant_override("shadow_offset_y", 2)
    canvas.add_child(label)
    return label

func overlay() -> void:
    var ui := CanvasLayer.new()
    add_child(ui)
    label_at("LEGION    /    HEAVY ARMOR                                      06", 40, 30, 15, SIGNAL, ui)
    label_at("LÖWE", 38, 48, 47, PALE, ui)
    cue = label_at("", 41, 115, 16, PALE, ui)
    var rail := ColorRect.new()
    rail.color = Color(.021, .04, .062, .90)
    ui.add_child(rail)
    rail.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
    rail.offset_left = 0
    rail.offset_right = 0
    rail.offset_bottom = 0
    rail.offset_top = -66
    var controls := label_at("1   Idle      2   Tripod walk      3   Fire      4   Traverse      5   Slump      X   Explode      R   Reset          /          Drag to orbit   •   Wheel to zoom", 40, 0, 16, PALE, ui)
    controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT, true)
    controls.position.y = get_viewport().get_visible_rect().size.y - 45

func _finished(clip: StringName) -> void:
    if clip in [&"walk", &"fire_cannon"]:
        if clip == &"walk":
            actor.position -= actor.basis.z * 1.12
        actor.play_clip(&"idle")

func _process(_dt: float) -> void:
    if not actor.destroyed:
        focus = actor.global_position + actor.rig.get_bone_global_pose(0).origin + Vector3(0, 1.34, -.7)
    cue.text = "TANK TYPE     /     " + ("DISASSEMBLED" if actor.destroyed else String(actor.player.assigned_animation).replace("_", " ").to_upper())
    camera.global_position = focus + radius * Vector3(sin(azimuth)*cos(elevation), sin(elevation), -cos(azimuth)*cos(elevation))
    camera.look_at(focus)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        azimuth -= event.relative.x * .006
        elevation = clampf(elevation + event.relative.y * .006, .04, 1.53)
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP:
            radius = maxf(4.0, radius - .82)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            radius = minf(38.0, radius + .82)
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode >= KEY_1 and event.keycode <= KEY_5:
            actor.play_clip(actor.CLIPS[event.keycode - KEY_1])
        elif event.keycode == KEY_X:
            actor.explode_into_parts(focus - Vector3.UP * .65, 8.0)
        elif event.keycode == KEY_R:
            get_tree().reload_current_scene()
