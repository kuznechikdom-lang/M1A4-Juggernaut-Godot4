extends Node3D
## World-space effects. Short-lived emitters are recycled by type.
const HEAT = preload("res://shaders/energy_trail_glow.gdshader")
@export_range(.12,2.0,.02) var trail_lifetime := .68
@export_range(.015,.22,.005) var trail_width := .092
@export_range(.02,.18,.005) var spark_interval := .065
@onready var walker := get_parent() as CharacterBody3D
@onready var sound := $"../MechanicalAudio"
var heat := ShaderMaterial.new()
var arc := ShaderMaterial.new()
var sand := StandardMaterial3D.new()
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
    arc.shader = HEAT
    arc.render_priority = 2
    arc.set_shader_parameter("ribbon",true)
    arc.set_shader_parameter("hot",Color("#8ee9ff"))
    arc.set_shader_parameter("ember",Color("#ff6207"))
    sand.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    sand.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    sand.cull_mode = BaseMaterial3D.CULL_DISABLED
    sand.vertex_color_use_as_albedo = true
    sand.albedo_color = Color(.16,.073,.018,.8)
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
    var powder := kind in ["dust","smoke","wisp"]
    var hot := kind in ["plume","flash"]
    p.emitting = false
    p.one_shot = true
    p.explosiveness = .91 if kind!="plume" else .18
    p.amount = 32 if hot else (10 if powder else 16)
    p.lifetime = .65 if powder else (.16 if hot else .31)
    if kind=="dust":
        p.amount = 23
        p.lifetime = .92
    if kind=="wisp":
        p.lifetime = 1.9
        p.explosiveness = .77
        p.amount = 18
    if kind=="arc":
        p.amount = 26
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
    if kind=="dust":
        m.initial_velocity_min = 1.15
        m.initial_velocity_max = 3.8
    if kind=="wisp":
        m.spread = 28.0
        m.initial_velocity_min = .24
        m.initial_velocity_max = .98
        m.turbulence_enabled = true
        m.turbulence_noise_strength = .43
        m.turbulence_noise_scale = 1.8
    m.scale_min = .32
    m.scale_max = 1.22
    m.color_ramp = _fade(powder)
    p.process_material = m
    if powder:
        var quad := QuadMesh.new()
        quad.size = Vector2.ONE*(1.15 if kind=="smoke" else 1.16)
        var mat := StandardMaterial3D.new()
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
        mat.billboard_keep_scale = true
        mat.vertex_color_use_as_albedo = true
        mat.albedo_color = Color(.13,.16,.18,.36) if kind=="smoke" else Color(.93,.73,.49,.39)
        if kind=="wisp":
            quad.size = Vector2(.42,.64)
            mat.albedo_color = Color(.87,.89,.92,.19)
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
        if kind=="arc":
            fire.set_shader_parameter("hot",Color("#fff6ec"))
            fire.set_shader_parameter("energy",6.0)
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
    if impact:
        sound.strike("impact",point,-2.0)
    else:
        _burst("wisp",point,axis)
        sound.strike("blast",point,-2.0)
        sound.strike("recoil",walker.hull.global_position,-7.0)
    _burst("spark" if impact else "flash",point,axis)
    _burst("smoke",point,axis)
    _light(point,Color("#ff8e37"),8.0)

func wire_contact(point: Vector3,normal: Vector3) -> void:
    sound.strike("embed",point,-10.0)
    _burst("spark",point,normal)
    _burst("dust",point,normal)

func wire_spark(point: Vector3,normal: Vector3) -> void:
    _burst("wire",point,normal)

func clamp_burst(point: Vector3,normal: Vector3) -> void:
    emissions.anchor += 1
    _burst("dust",point,normal)
    _burst("spark",point,normal)

func surface_at(platform: Object) -> String:
    if is_instance_valid(platform):
        var label := String(platform.get_meta("surface_type","")).to_lower()
        for kind in ["sand","dirt","asphalt","concrete","metal"]:
            if label==kind or (platform is Node and platform.is_in_group(kind)):
                if kind in ["sand","dirt"]:
                    return "sand"
                return "metal" if kind=="metal" else "pavement"
    return "metal"

func footfall(point: Vector3,normal: Vector3,platform: Node3D) -> void:
    if not is_instance_valid(platform):
        return
    var surface := surface_at(platform)
    var effort := clampf(walker.velocity.length()/walker.sprint_speed,0,1)
    sound.strike("step_sand" if surface=="sand" else "step_steel",point,-19.0+effort*6.0,.90+effort*.15)
    if surface=="sand":
        emissions.sand += 1
        _burst("dust",point,normal)
    else:
        emissions.pavement += 1
        _burst("spark",point,normal)

func skid(id: int,point: Vector3,normal: Vector3,motion: Vector3,platform: Node3D,outward: float) -> void:
    var surface := surface_at(platform)
    sound.last_tread = surface
    var loose := surface=="sand"
    var position_now := point+normal*(.013 if loose else .024)
    var last: Dictionary = active_treads.get(id,{})
    var side := normal.cross(motion).normalized()
    var spark_time: float = last.get("next",0.0)
    if ticks>=spark_time:
        emissions.drift += 1
        var wake := normal-motion.normalized()*.65
        if loose:
            _burst("dust",position_now,wake+walker.global_basis.x*outward*1.35)
        else:
            _burst("arc" if surface=="metal" else "spark",position_now,wake)
            if surface=="pavement" and ticks>=float(last.get("smoke",0.0)):
                _burst("smoke",position_now,normal)
                last.smoke = ticks+.21
        spark_time = ticks+spark_interval*(.65 if walker.wall_sliding else 1.0)
    side *= trail_width*(1.3 if loose else .72)
    if last.get("surface","")==surface and ticks-last.at<.055 and last.p.distance_to(position_now)<.95:
        strips.append({"a":last.p,"b":position_now,"u":last.w,"v":side,"at":ticks,"surface":surface})
    active_treads[id] = {"p":position_now,"w":side,"at":ticks,"next":spark_time,
        "surface":surface,"smoke":last.get("smoke",0.0)}

func _jets() -> void:
    var rig: Skeleton3D = walker.skeleton
    var hull := rig.global_transform*rig.get_bone_global_pose(walker.legs.cog)
    var nozzle := Basis(Quaternion(Vector3.UP,Vector3(0,-.52,1).normalized()))
    for jet: GPUParticles3D in [$Thruster_L,$Thruster_R]:
        var side := -1.0 if jet==$Thruster_L else 1.0
        jet.global_transform = hull*Transform3D(nozzle,Vector3(side*.345,.135,1.129))

func boost(dash: bool = false) -> void:
    emissions.boost += 1
    sound.strike("dash" if dash else "boost",walker.hull.global_position,-6.0)
    boost_left = .38 if dash else .245
    _jets()
    for jet: GPUParticles3D in [$Thruster_L,$Thruster_R]:
        jet.process_material.initial_velocity_max = 18.0 if dash else 11.0
        jet.draw_pass_1.material.set_shader_parameter("energy",4.2 if dash else 1.3)
        jet.restart()
        if dash:
            _light(jet.global_position,Color("#ff742c"),5.8)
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
    var batches := {}
    for i in range(strips.size()-1,-1,-1):
        var s := strips[i]
        var age: float = (ticks-s.at)/(3.6 if s.surface=="sand" else trail_lifetime)
        if age>=1.0:
            strips.remove_at(i)
            continue
        s.fade = 1.0-age
        if not batches.has(s.surface):
            batches[s.surface] = []
        batches[s.surface].append(s)
    for surface in batches:
        var material: Material = arc if surface=="metal" else heat
        if surface=="sand":
            material = sand
        ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES,material)
        for s in batches[surface]:
            var verts := [s.a-s.u,s.a+s.u,s.b-s.v,s.b+s.v]
            for i in [0,1,2,2,1,3]:
                ribbon.surface_set_color(Color(1,1,1,s.fade))
                ribbon.surface_set_uv(Vector2(i%2,0))
                ribbon.surface_add_vertex(verts[i])
        ribbon.surface_end()
