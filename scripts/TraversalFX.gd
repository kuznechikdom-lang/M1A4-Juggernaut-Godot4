extends Node3D
## World-space effects. Short-lived emitters are recycled by type.
const HEAT = preload("res://shaders/energy_trail_glow.gdshader")
@export_range(.12,2.0,.02) var trail_lifetime := .68
@export_range(.015,.22,.005) var trail_width := .092
@export_range(.02,.18,.005) var spark_interval := .065
@onready var walker := get_parent() as CharacterBody3D
var heat := ShaderMaterial.new()
var pool := {}
var active_treads := {}
var strips: Array[Dictionary] = []
var ribbon := ImmediateMesh.new()
var ticks := 0.0
var boost_left := 0.0
var emissions := {"sand":0,"pavement":0,"drift":0,"anchor":0,"boost":0,"flash":0,"impact":0}

func _ready() -> void:
    heat.shader = HEAT
    # Draw after translucent floor lettering, still depth-tested against geometry.
    heat.render_priority = 2
    heat.set_shader_parameter("ribbon",true)
    var trail := MeshInstance3D.new()
    trail.name = "CoolingTracks"
    trail.mesh = ribbon
    trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(trail)
    trail.top_level = true
    trail.global_transform = Transform3D.IDENTITY
    for jet: GPUParticles3D in [$Thruster_L,$Thruster_R]:
        _setup(jet,"plume")
        jet.one_shot = false
        jet.emitting = false

func _fade(smoke: bool) -> GradientTexture1D:
    var gradient := Gradient.new()
    gradient.offsets = PackedFloat32Array([0.0,.22,1.0])
    gradient.colors = PackedColorArray([Color(1,1,1,.1 if smoke else 1.0),Color.WHITE,Color(1,1,1,0)])
    var tex := GradientTexture1D.new()
    tex.gradient = gradient
    return tex

func _setup(p: GPUParticles3D,kind: String) -> void:
    var powder := kind in ["dust","smoke"]
    var hot := kind in ["plume","flash"]
    p.emitting = false
    p.one_shot = true
    p.explosiveness = .91 if kind!="plume" else .18
    p.amount = 32 if hot else (10 if powder else 16)
    p.lifetime = .65 if powder else (.16 if hot else .31)
    if kind=="wire":
        p.amount = 5
        p.lifetime = .115
    p.visibility_aabb = AABB(Vector3(-7,-7,-7),Vector3.ONE*14)
    p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var m := ParticleProcessMaterial.new()
    m.direction = Vector3.UP
    m.spread = 14.0 if hot else (48.0 if powder else 72.0)
    m.initial_velocity_min = 3.8 if hot else (.35 if powder else 1.1)
    m.initial_velocity_max = 11.0 if hot else (1.5 if powder else 5.2)
    m.scale_min = .32
    m.scale_max = 1.22
    m.color_ramp = _fade(powder)
    p.process_material = m
    if powder:
        var quad := QuadMesh.new()
        quad.size = Vector2.ONE*(1.15 if kind=="smoke" else .72)
        var mat := StandardMaterial3D.new()
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
        mat.billboard_keep_scale = true
        mat.vertex_color_use_as_albedo = true
        mat.albedo_color = Color(.13,.16,.18,.36) if kind=="smoke" else Color(.87,.68,.44,.28)
        var fade := GradientTexture2D.new()
        fade.gradient = Gradient.new()
        fade.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
        fade.fill = GradientTexture2D.FILL_RADIAL
        fade.fill_from = Vector2(.5,.5)
        fade.fill_to = Vector2(1,.5)
        mat.albedo_texture = fade
        quad.material = mat
        p.draw_pass_1 = quad
    else:
        var beam: PrimitiveMesh
        if hot:
            var puff := QuadMesh.new()
            puff.size = Vector2(.42,.42)
            beam = puff
        else:
            var spark := BoxMesh.new()
            spark.size = Vector3(.009,.058,.009) if kind=="wire" else Vector3(.018,.155,.018)
            beam = spark
        var fire := ShaderMaterial.new()
        fire.shader = HEAT
        if hot:
            fire.set_shader_parameter("soft",true)
            fire.set_shader_parameter("energy",1.3)
        if kind=="plume":
            p.local_coords = true
            fire.set_shader_parameter("hot",Color("#58edff"))
            fire.set_shader_parameter("ember",Color("#ff6207"))
        beam.material = fire
        p.draw_pass_1 = beam
        m.particle_flag_align_y = true
    m.gravity = Vector3.ZERO if hot else Vector3.UP*(.85 if powder else -10.0)

func _burst(kind: String,point: Vector3,direction: Vector3) -> void:
    if not pool.has(kind):
        pool[kind] = []
    var list: Array = pool[kind]
    var emitter: GPUParticles3D
    for p: GPUParticles3D in list:
        if float(p.get_meta("until"))<=ticks:
            emitter = p
            break
    if not emitter:
        if list.size()>=26:
            return
        emitter = GPUParticles3D.new()
        _setup(emitter,kind)
        add_child(emitter)
        emitter.top_level = true
        list.append(emitter)
    emitter.set_meta("until",ticks+emitter.lifetime+.05)
    emitter.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,direction.normalized())),point)
    if kind=="spark":
        emitter.process_material.gravity = -direction.normalized()*10.0
    emitter.restart()

func _light(point: Vector3,shade: Color,power: float) -> void:
    var lamp := OmniLight3D.new()
    add_child(lamp)
    lamp.top_level = true
    lamp.global_position = point
    lamp.light_color = shade
    lamp.omni_range = 4.5
    lamp.light_energy = power
    var fade := lamp.create_tween()
    fade.tween_property(lamp,"light_energy",0.0,.145)
    fade.tween_callback(lamp.queue_free)

func flash(point: Vector3,axis: Vector3,impact: bool) -> void:
    emissions["impact" if impact else "flash"] += 1
    _burst("spark" if impact else "flash",point,axis)
    _burst("smoke",point,axis)
    _light(point,Color("#ff8e37"),8.0)

func wire_contact(point: Vector3,normal: Vector3) -> void:
    _burst("spark",point,normal)
    _burst("dust",point,normal)

func wire_spark(point: Vector3,normal: Vector3) -> void:
    _burst("wire",point,normal)

func clamp_burst(point: Vector3,normal: Vector3) -> void:
    emissions.anchor += 1
    _burst("dust",point,normal)
    _burst("spark",point,normal)

func footfall(point: Vector3,normal: Vector3,platform: Node3D) -> void:
    if not is_instance_valid(platform):
        return
    var surface := String(platform.get_meta("surface_type","concrete"))
    if surface=="sand" or platform.is_in_group("sand"):
        emissions.sand += 1
        _burst("dust",point,normal)
    elif surface in ["asphalt","concrete"] or platform.is_in_group("asphalt") or platform.is_in_group("concrete"):
        emissions.pavement += 1
        _burst("spark",point,normal)

func skid(id: int,point: Vector3,normal: Vector3,motion: Vector3) -> void:
    var position_now := point+normal*.028
    var last: Dictionary = active_treads.get(id,{})
    var spark_time: float = last.get("next",0.0)
    if ticks>=spark_time:
        emissions.drift += 1
        _burst("spark",position_now,(normal-motion.normalized()*.65).normalized())
        spark_time = ticks+spark_interval
    var side := normal.cross(motion).normalized()*trail_width
    if not last.is_empty() and ticks-last.at<.055 and last.p.distance_to(position_now)<.95:
        strips.append({"a":last.p,"b":position_now,"u":last.w,"v":side,"at":ticks})
    active_treads[id] = {"p":position_now,"w":side,"at":ticks,"next":spark_time}

func _jets() -> void:
    var rig: Skeleton3D = walker.skeleton
    var hull := rig.global_transform*rig.get_bone_global_pose(walker.legs.cog)
    var nozzle := Basis(Quaternion(Vector3.UP,Vector3(0,-.52,1).normalized()))
    for jet: GPUParticles3D in [$Thruster_L,$Thruster_R]:
        var side := -1.0 if jet==$Thruster_L else 1.0
        jet.global_transform = hull*Transform3D(nozzle,Vector3(side*.345,.135,1.129))

func boost() -> void:
    emissions.boost += 1
    boost_left = .245
    _jets()
    for jet: GPUParticles3D in [$Thruster_L,$Thruster_R]:
        jet.restart()
        _burst("smoke",jet.global_position,jet.global_basis.y)
        _light(jet.global_position,Color("#7addff"),3.5)

func _physics_process(dt: float) -> void:
    ticks += dt
    if boost_left>0.0:
        _jets()
        boost_left -= dt
        if boost_left<=0.0:
            $Thruster_L.emitting = false
            $Thruster_R.emitting = false

func _process(_dt: float) -> void:
    if strips.is_empty():
        return
    ribbon.clear_surfaces()
    while not strips.is_empty() and ticks-strips[0].at>=trail_lifetime:
        strips.pop_front()
    if strips.is_empty():
        return
    ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES,heat)
    for s in strips:
        var c := Color(1,1,1,1.0-(ticks-s.at)/trail_lifetime)
        var verts := [s.a-s.u,s.a+s.u,s.b-s.v,s.b+s.v]
        for i in [0,1,2,2,1,3]:
            ribbon.surface_set_color(c)
            ribbon.surface_set_uv(Vector2(i%2,0))
            ribbon.surface_add_vertex(verts[i])
    ribbon.surface_end()
