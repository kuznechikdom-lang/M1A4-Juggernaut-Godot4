extends CharacterBody3D
## The root is a virtual support plane. Only the raised pod has body
## collision. Ground following and landing require independent foot probes.
@export_group("Drive")
@export_range(1, 16, .05, "suffix:m/s") var walk_speed := 11.0
@export_range(3, 24, .01, "suffix:m/s") var sprint_speed := 16.67
@export_range(4, 18, .1, "suffix:m/s") var jump_force := 12.6
@export_range(5, 50, .5) var acceleration := 24.0
@export_range(6, 60, .5) var braking := 32.0
@export_range(1, 15, .1, "suffix:m/s") var min_drift_entry_speed := 7.0
@export_range(.1, 7, .1, "suffix:m/s") var min_drift_exit_speed := 3.5
@export_range(.1, 2, .05, "suffix:rad/s") var max_drift_steer_rate := .92
@export_range(.05, .6, .01) var drift_friction := .265
@export_range(1,1.15,.01) var drift_entry_gain := 1.07
@export_range(.4,2,.05,"suffix:s") var drift_glide_time := 1.25
@export_range(18,34,.5,"suffix:m/s") var downhill_cap := 26.0
@export_range(1,20,.5,"suffix:s") var drift_dash_cooldown := 10.0
@export_range(5,16,.5,"suffix:m/s") var drift_dash_speed := 12.0
@export_range(24,36,.5,"suffix:m/s") var dash_cap := 29.0
@export_range(.5, 6, .1) var wall_slide_drag := 2.8
@export_range(0, 18, .5, "suffix:°") var drift_bank := 10.0
@export_range(8, 90, 1, "suffix:m/s²") var adhesion_force := 36.0
@export_range(0.15, 0.7, 0.01, "suffix:m") var cling_range := 0.45
@export_range(0.1,0.65,0.01,"suffix:m") var max_step_up := .56
@export_range(0.0,42.0,.5,"suffix:°") var max_transition_angle := 42.0
@export_group("Jump and catch")
@export_range(.001,.02,.0001) var air_sensitivity := .008
@export_range(0,.5,.01) var air_yaw_mix := .12
@export_range(0,6,.1) var launch_push := 2.4
@export_range(2,16,.1,"suffix:m/s") var wall_jump_push := 9.6
@export_range(2,28,.25,"suffix:m/s") var max_grab_fall_speed := 12.0
@export_range(.4,2,.05,"suffix:m") var grab_range := 1.15
@export_range(5,45,.5,"suffix:m/s²") var air_control := 24.0
@export_group("Stance")
@export_range(0.48, 0.9, 0.01, "suffix:m") var min_ride_height := 0.65
@export_range(1, 1.5, 0.01, "suffix:m") var max_ride_height := 1.23
@export_range(1, 1.6, 0.01) var low_stance_speed := 1.22
@export_range(0.35, 1, 0.01) var high_stance_speed := 0.72
@export_range(0, 1, 0.01) var stance_height_ratio := 0.5
@export_range(0.0, .12, .005, "suffix:m") var crouch_collider_lift := .075
@export_group("Suspension")
@export_range(.01, .14, .005, "suffix:m") var load_shift := .065
@export_range(.25, 2.0, .05) var edge_torque := 1.0
@export_range(60, 420, 1) var spring_stiffness := 196.0
## 1.0 selects critical damping (c = 2 sqrt(k), for unit mass).
@export_range(0.5, 2, 0.01) var spring_damping := 1.0

const GRAVITY := 22.0
const CLIMB_SPEED := 4.35
@onready var hull: CollisionShape3D = $ChassisCollider
const WINDUP := 0.12
@onready var legs := $Legs
@onready var grapple := $GrappleSystem
@onready var skeleton: Skeleton3D = $XM2/Rig_Juggernaut/Skeleton3D
@onready var belly: RayCast3D = $BellyFeeler
@onready var collapse := $Collapse
@onready var chase := get_node_or_null("../Chase")
var gravity_up: Vector3 = -Vector3(ProjectSettings.get_setting("physics/3d/default_gravity_vector")).normalized()
var footprint_count := 0
var last_surface_normal := Vector3.UP
var roll_start := Basis.IDENTITY
var roll_progress := 1.0
var roll_duration := 0.0
var imbalance := 0.0
var tip_accel := Vector2.ZERO
var tip_rate := Vector2.ZERO
var tip_angle := Vector2.ZERO
var weight_offset := Vector3.ZERO
var edge_slide := Vector3.ZERO
var slip_level := 0.0
var landing_reach := 0.0
var touchdown := 0.0
var surface_normal := Vector3.UP
const HULL_SHARE := .32
@onready var optics: Camera3D = $OpticalSensor
var exterior: Array[MeshInstance3D] = []
var sensor_index: int
var elevation_index: int
var sensor_pose := Transform3D.IDENTITY
var first_person := false
var view_blend := 0.0
var free_look := false
var orbit_yaw := 0.0
var orbit_pitch := 0.0
var yaw_pending := 0.0
var aim_pitch := 0.0
var pitch_goal := 0.0
var measured_speed := 0.0
var planar := Vector3.ZERO
var spring := Vector3.ZERO
var spring_rate := Vector3.ZERO
var speed_blend := 0.0
var windup_left := 0.0
var blade_angle := 0.0
var blade_velocity := 0.0
var blade_index: int
var turn_input := 0.0
var jump_queued := false
var clock := 0.0
var stance_goal := 0.5
var adhesion_active := true
var grounded_legs := 0
var detach_time := 0.0
var flight_time := 0.0
var boosted_flight := false
var air_speed := 0.0
var air_frame := Basis.IDENTITY
var floor_query := PhysicsRayQueryParameters3D.new()
var hydro_dip := 0.0
var is_drifting := false
var drift_load := 0.0
var drift_spent := false
var slide_elapsed := 0.0
var slip_rearm := 0.0
var dash_left := 0.0
var dash_pulse := 0.0
var dash_queued := false
var wall_sliding := false
var optical_speed := 0.0
var optical_slip := 0.0
var air_motion := Vector2.ZERO
var air_manual := 0.0
var anchor_locked := false
var lock_requested := false
var shake := 0.0
var current_zoom := 1.0
var target_zoom := 1.0
var saved_zoom := 6.0
const MAGNIFICATIONS := [1.0,2.0,4.0,8.0,15.0,30.0]
@export_group("Recoil")
@export_range(0,12,.1,"suffix:m/s") var recoil_kick := 7.5
@export_range(0,10,.1,"suffix:°") var recoil_pitch := 4.8
@export_range(0,1,.01) var anchor_absorption := .83
@export_group("Optics")
@export_range(45,95,1,"suffix:°") var base_fov := 75.0
@export_range(3,30,.5) var zoom_response := 14.0

func _register_controls() -> void:
    var keys := {&"grapple_fire":KEY_T,&"drift":KEY_CTRL,&"anchor_lock":KEY_X,&"jump":KEY_SPACE,
        &"sprint":KEY_SHIFT,&"toggle_view":KEY_B,&"free_look":KEY_C,
        &"stance_up":KEY_R,&"stance_down":KEY_F,&"ragdoll_toggle":KEY_K}
    var buttons := {&"fire_cannon":MOUSE_BUTTON_LEFT,&"zoom_toggle":MOUSE_BUTTON_RIGHT,
        &"zoom_in":MOUSE_BUTTON_WHEEL_UP,&"zoom_out":MOUSE_BUTTON_WHEEL_DOWN}
    for action: StringName in keys.keys()+buttons.keys():
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        if not InputMap.action_get_events(action).is_empty():
            continue
        if keys.has(action):
            var key := InputEventKey.new()
            key.physical_keycode = keys[action]
            if action==&"drift":
                key.location = KEY_LOCATION_LEFT
            InputMap.action_add_event(action,key)
        else:
            var button := InputEventMouseButton.new()
            button.button_index = buttons[action]
            InputMap.action_add_event(action,button)

func _ready() -> void:
    _register_controls()
    surface_normal = global_basis.y.normalized()
    up_direction = surface_normal
    stance_goal = stance_height_ratio
    blade_index = skeleton.find_bone("Rear_Stabilizers")
    floor_query.collision_mask = 1
    collapse.build(self, skeleton, legs)
    skeleton.skeleton_updated.connect(_sensor_after_modifiers)
    sensor_index = skeleton.find_bone("Part_Hull_Front_Sensor_Eye")
    elevation_index = skeleton.find_bone("Cannon_Pitch")
    # Render layer 2 is private to the exterior view. The camera may
    # interpolate through the model without revealing interior faces.
    for mesh: MeshInstance3D in $XM2.find_children("*","MeshInstance3D",true,false):
        mesh.layers = 2
        exterior.append(mesh)
    if chase:
        chase.set_process.call_deferred(false)
    else:
        first_person = true
        view_blend = 1.0
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    _update_sensor()

func _set_zoom(zoom: float) -> void:
    target_zoom = clampf(zoom,1.0,30.0)
    if target_zoom>1.0:
        saved_zoom = target_zoom

func _zoom_step(increase: bool) -> void:
    for i in MAGNIFICATIONS.size():
        var zoom: float = MAGNIFICATIONS[i if increase else -1-i]
        if (increase and zoom>target_zoom) or (not increase and zoom<target_zoom):
            _set_zoom(zoom)
            return

func _input(event: InputEvent) -> void:
    if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
        return
    if event is InputEventMouseMotion:
        _look(event.screen_relative)
    elif event.is_action_pressed(&"fire_cannon"):
        if not free_look and not collapse.busy():
            $RangeEffects.queue_shot()
    elif first_person and event.is_action_pressed(&"zoom_toggle"):
        _set_zoom(saved_zoom if target_zoom==1.0 else 1.0)
    elif first_person and (event.is_action_pressed(&"zoom_in") or event.is_action_pressed(&"zoom_out")):
        _zoom_step(event.is_action_pressed(&"zoom_in"))
    else:
        return
    get_viewport().set_input_as_handled()

func _look(motion: Vector2) -> void:
    if free_look and not first_person:
        orbit_yaw = wrapf(orbit_yaw-motion.x*.0031,-PI,PI)
        orbit_pitch = clampf(orbit_pitch-motion.y*.0026,-1.45,1.42)
    # The winch aligns the hull to the landing normal. Never buffer
    # pitch or roll for a sudden turn on release.
    elif not collapse.busy() and not grapple.pulling():
        motion /= current_zoom
        if not adhesion_active:
            air_motion += motion*air_sensitivity
            air_manual = .24
            roll_progress = 1.0
        else:
            if not anchor_locked and not lock_requested:
                yaw_pending = clampf(yaw_pending-motion.x*.0031,-TAU,TAU)
            pitch_goal = clampf(pitch_goal-motion.y*.0026,deg_to_rad(-18),deg_to_rad(28))

func _notification(what: int) -> void:
    if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        free_look = false

func _unhandled_key_input(event: InputEvent) -> void:
    if event.is_action(&"free_look"):
        free_look = event.pressed and not first_person
        if free_look:
            yaw_pending = 0.0
            pitch_goal = aim_pitch
    elif event.is_action_pressed(&"ragdoll_toggle"):
        if not collapse.busy():
            _collapse()
    elif not collapse.busy():
        if event.is_action_pressed(&"toggle_view") and chase:
            first_person = not first_person
            if first_person:
                $MechanicalAudio.strike("optics",hull.global_position,-17)
            free_look = false
        elif event.is_action_pressed(&"grapple_fire"):
            grapple.toggle()
        elif event.is_action_pressed(&"jump"):
            if is_drifting and Input.is_action_pressed(&"drift") and not grapple.pulling():
                dash_queued = dash_left<=0.0 and not wall_sliding
                return
            _unlock()
            var boost_out: bool = grapple.pulling()
            grapple.release()
            if boost_out:
                # Carry the current tangent into a single boost off the line.
                velocity = velocity.slide(gravity_up)+gravity_up*maxf(jump_force,velocity.dot(gravity_up))
                $TraversalFX.boost()
                spring_rate.y = 1.6
                detach_time = .19
                boosted_flight = true
            jump_queued = adhesion_active and windup_left<=0.0
        elif event.is_action_pressed(&"anchor_lock"):
            if anchor_locked or lock_requested:
                _unlock()
            elif adhesion_active and windup_left<=0.0:
                lock_requested = true
                yaw_pending = 0.0
        elif event.is_action_pressed(&"stance_up") or event.is_action_pressed(&"stance_down"):
            var sign_key := 1.0 if event.is_action_pressed(&"stance_up") else -1.0
            stance_goal = clampf(stance_goal+sign_key*.07,0.0,1.0)
    if not first_person:
        current_zoom = 1.0
        target_zoom = 1.0

func _unlock() -> void:
    anchor_locked = false
    lock_requested = false

func _anchor() -> void:
    if not lock_requested or not adhesion_active or legs.grounded_legs!=4:
        return
    for l in legs.limbs:
        if not l.grounded or l.swinging or not l.supported:
            return
    lock_requested = false
    anchor_locked = true
    $MechanicalAudio.strike("lock",hull.global_position,-7.0)
    planar = Vector3.ZERO
    velocity = Vector3.ZERO
    shake = .085
    spring_rate.y = -2.35
    for l in legs.limbs:
        l.ground = l.foot.global_transform
        l.request = l.ground
        if is_instance_valid(l.platform):
            l.platform_local = l.platform.global_transform.affine_inverse()*l.ground
        $TraversalFX.clamp_burst(l.ground.origin-l.ground.basis.y*legs.PAD,l.ground.basis.y)

func _collapse() -> void:
    pair_catch.clear()
    dash_queued = false
    dash_pulse = 0.0
    $RangeEffects.queued = false
    _unlock()
    yaw_pending = 0.0
    grapple.reset()
    is_drifting = false
    wall_sliding = false
    adhesion_active = false
    legs.set_powered(false)
    collapse.cut_power(velocity,body_spin)
    windup_left = 0.0
    jump_queued = false
    measured_speed = 0.0
    grounded_legs = 0
    velocity = Vector3.ZERO
    planar = Vector3.ZERO

func _recover(frame: Transform3D) -> void:
    boosted_flight = false
    collapse.restart(frame)
    body_spin = Vector3.ZERO
    roll_progress = 1.0
    edge_slide = Vector3.ZERO
    imbalance = 0.0
    tip_angle = Vector2.ZERO
    landing_reach = 0.0
    surface_normal = global_basis.y
    up_direction = surface_normal
    spring = Vector3.ZERO
    spring_rate = Vector3.ZERO
    air_speed = 0.0
    detach_time = 0.0
    adhesion_active = true
    legs.reset_contacts()

func camera_target() -> Vector3:
    if collapse.down:
        return collapse.center_of_mass() + Vector3.UP * 0.32
    return global_position + surface_normal * (1.16 + spring.y * 0.58)

func apply_recoil(direction: Vector3) -> float:
    var gain := 1.0-anchor_absorption if anchor_locked else 1.0
    var impulse := -direction*recoil_kick*gain
    if not anchor_locked:
        if adhesion_active:
            planar += impulse.slide(surface_normal)
            velocity = planar
        else:
            velocity += impulse
        yaw_pending += randf_range(-.032,.032)
    # The locked pads stay fixed. Only the sprung hull recoils against them.
    var rise := deg_to_rad(recoil_pitch)*gain
    aim_pitch = minf(deg_to_rad(28),aim_pitch+rise)
    pitch_goal = minf(deg_to_rad(28),pitch_goal+rise*.64)
    spring_rate += Vector3(3.75,-1.25,randf_range(-.58,.58))*gain
    weight_offset.z += .112*gain
    shake = .18*gain
    return gain

func _response() -> float:
    return lerpf(16.0,8.5,smoothstep(6.0,30.0,current_zoom))

func _process(dt: float) -> void:
    current_zoom = lerpf(current_zoom,target_zoom,1.0-exp(-zoom_response*dt))
    if absf(current_zoom-target_zoom)<.002:
        current_zoom = target_zoom
    var w := 1.0-exp(-16.0*dt)
    var vibration := Vector3(sin(clock*135),cos(clock*156),0)*shake*.34
    shake *= exp(-dt*20.0)
    if not free_look:
        orbit_yaw = lerp_angle(orbit_yaw,0.0,1.0-exp(-9.0*dt))
        orbit_pitch = lerpf(orbit_pitch,0.0,1.0-exp(-9.0*dt))
    if chase:
        var orbit := global_basis*Basis(Vector3.UP,orbit_yaw)
        chase.global_basis = chase.global_basis.orthonormalized().slerp(orbit,w).orthonormalized()
        chase.center = chase.center.lerp(camera_target(),1.0-exp(-11.0*dt))
        chase.global_position = chase.center+vibration
        var elevation := clampf(-.37+aim_pitch+orbit_pitch,-1.42,.84)
        chase.arm.rotation.x = lerpf(chase.arm.rotation.x,elevation,w)
        chase.arm.spring_length = lerpf(chase.arm.spring_length,chase.distance,w)
    var before := view_blend
    view_blend = move_toward(view_blend,1.0 if first_person else 0.0,dt/.32)
    if view_blend!=before:
        # Dissolve the exterior before the transition crosses the armor.
        var fade := smoothstep(.02,.63,view_blend)
        optics.set_cull_mask_value(2,fade<1.0)
        for mesh in exterior:
            mesh.transparency = fade if fade<1.0 else 0.0
    $HUD.visible = first_person and view_blend>=.92
    var in_visor := first_person and view_blend>=.92
    optical_slip = clampf(planar.length()/12.0,.38,1.0) if in_visor and is_drifting else 0.0
    optical_speed = smoothstep(12.5,sprint_speed,measured_speed) if in_visor and speed_blend>.5 and adhesion_active else 0.0
    if view_blend<=0.0 and chase:
        if optics.current:
            chase.camera.make_current()
        return
    var t := smoothstep(0.0,1.0,view_blend)
    var lens := sensor_pose
    if collapse.busy() and in_visor and optics.current:
        lens.basis = optics.global_basis.orthonormalized().slerp(lens.basis.orthonormalized(),1.0-exp(-26.0*dt))
    if chase:
        var outside: Camera3D = chase.camera
        lens = outside.global_transform.interpolate_with(lens,t)
    var kick := maxf(optical_slip,optical_speed)
    if kick>0.0:
        var jitter := Vector3(sin(clock*107.0)+.35*sin(clock*48.1),cos(clock*131.5),0.0)
        lens.basis *= Basis.from_euler(jitter*(.00085*kick/current_zoom))
    var surge := dash_pulse if in_visor else 0.0
    var magnified := rad_to_deg(2.0*atan(tan(deg_to_rad(base_fov+(5.0*kick+6.0*surge)/current_zoom)*.5)/current_zoom))
    optics.fov = lerpf(chase.camera.fov,magnified,t) if chase else magnified
    optics.global_transform = lens.orthonormalized().translated_local(vibration/current_zoom)
    if not optics.current:
        optics.make_current()

# PhysicalBoneSimulator restores the pre-modifier pose after this signal.
# Read the actual eye before that happens, including during the IK blend.
func _sensor_after_modifiers() -> void:
    if collapse.busy() and sensor_index>=0:
        var eye := skeleton.global_transform*skeleton.get_bone_global_pose(sensor_index)
        sensor_pose = eye.translated_local(Vector3.FORWARD*.34)

func _update_sensor() -> void:
    # Front eye pivot in the imported skeleton. Its glass extends 0.281 m
    # forward of the pivot. Respect a wall between the pod and the lens.
    var eye := skeleton.global_transform*skeleton.get_bone_global_pose(sensor_index)
    sensor_pose = eye.translated_local(Vector3.FORWARD*.34)
    var wall := probe(hull.global_position,sensor_pose.origin)
    if not wall.is_empty():
        sensor_pose.origin = wall.position+wall.normal*.08
    sensor_pose.basis = (eye.basis*Basis(Vector3.RIGHT,aim_pitch*(1.0-HULL_SHARE))).orthonormalized()

func _move_vector(stick: Vector3) -> Vector3:
    var facing := global_basis if adhesion_active else air_frame
    return facing*stick.limit_length()

func _yaw_step(dt: float) -> float:
    if anchor_locked or lock_requested:
        return 0.0
    var step := yaw_pending*(1.0-exp(-_response()*dt))
    if absf(yaw_pending)<.0001:
        step = yaw_pending
    var speed := (max_drift_steer_rate if is_drifting else 2.8)*float(legs.lateral_stance_scale)
    step = clampf(step,-speed*dt,speed*dt)
    yaw_pending = clampf(yaw_pending-step,-.14,.14) if is_drifting else yaw_pending-step
    return step/dt + turn_input*1.72*float(legs.lateral_stance_scale)

func _physics_process(dt: float) -> void:
    if collapse.down:
        _tick_dash(dt)
        collapse.advance(dt)
        return
    var move := Vector3.ZERO
    turn_input = 0.0
    if not collapse.busy():
        turn_input = float(Input.is_physical_key_pressed(KEY_Q))-float(Input.is_physical_key_pressed(KEY_E))
        move.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
        move.z = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
        var raise_axis := Input.get_axis(&"stance_down",&"stance_up")
        stance_goal = clampf(stance_goal + raise_axis*dt*0.68,0.0,1.0)
    drive(dt,_move_vector(move),Input.is_action_pressed(&"sprint"))

func probe(a: Vector3,b: Vector3) -> Dictionary:
    floor_query.from = a
    floor_query.to = b
    return get_world_3d().direct_space_state.intersect_ray(floor_query)

func _belly() -> Dictionary:
    belly.force_raycast_update()
    if not belly.is_colliding():
        return {}
    return {"position":belly.get_collision_point(),"normal":belly.get_collision_normal().normalized()}

func _within_limit(n: Vector3,ref: Vector3) -> bool:
    return n.dot(ref)>=cos(deg_to_rad(minf(42.0,max_transition_angle)))

func _orient(next_up: Vector3, around_pod: bool = false) -> void:
    var change := Basis(Quaternion(surface_normal,next_up.normalized()))
    var previous := hull.global_position
    global_basis = (change*global_basis).orthonormalized()
    if around_pod:
        global_position += previous-hull.global_position
    surface_normal = global_basis.y
    up_direction = surface_normal
    planar = (change*planar).slide(surface_normal)

func _follow_ground(center: Dictionary,travel: Vector3,dt: float) -> void:
    var up := surface_normal
    var support: Vector3 = legs.support_axis
    if not center.is_empty() and _within_limit(center.normal,up):
        support = center.normal
    if not _within_limit(support,up):
        support = up
    var planted: Vector3 = legs.contact_normals(support)
    var total: Vector3 = support*2.0+planted
    if not travel.is_zero_approx():
        for span: float in [.8,1.9]:
            var ahead := global_position+travel.normalized()*span
            var hit := probe(global_position+up*.9,ahead-up*.64)
            if not hit.is_empty() and _within_limit(hit.normal,up) and _within_limit(hit.normal,support):
                total += hit.normal
    if total.is_zero_approx():
        return
    var goal := total.normalized()
    if _within_limit(goal,up):
        var tilt := Quaternion.IDENTITY.slerp(Quaternion(up,goal),1.0-exp(-12.0*dt))
        _orient((tilt*up).normalized())

func _survey() -> void:
    footprint_count = legs.survey(global_transform)

func _support_arm() -> Vector3:
    var com := skeleton.to_global(skeleton.get_bone_global_pose(legs.cog).origin)
    return legs.overhang(com,gravity_up)

func _edge_balance(dt: float) -> void:
    if surface_normal.dot(gravity_up)<.74 or windup_left>0.0:
        imbalance = 0.0
        return
    # A deliberate swing temporarily narrows the polygon. Only persistent
    # unsupported weight should pull the walker off its current foothold.
    var arm := _support_arm()
    var transferring := false
    for l in legs.limbs:
        transferring = transferring or l.swinging
    if transferring or arm.length_squared()<.0025:
        imbalance = 0.0
        return
    imbalance += dt
    if imbalance>.24:
        _lose_support(arm)

func _lose_support(arm: Vector3 = Vector3.ZERO) -> void:
    if not adhesion_active:
        return
    if arm.is_zero_approx():
        arm = _support_arm()
    _take_off(false)
    if last_surface_normal.dot(gravity_up)<.74 or arm.is_zero_approx():
        return
    # Unit-mass moment about the closest edge, with the parallel-axis term.
    var torque := global_basis.transposed()*arm.cross(-gravity_up*GRAVITY)
    tip_accel = Vector2(torque.x,torque.z)*edge_torque/(.72+arm.length_squared())
    edge_slide = arm.normalized()
    slip_level = global_position.dot(gravity_up)
    detach_time = .24

func _start_roll() -> void:
    roll_start = global_basis.orthonormalized()
    roll_progress = 0.0
    var pod := hull.global_position
    var below := probe(pod,pod-gravity_up*90.0)
    var drop := 20.0 if below.is_empty() else maxf(0.0,(pod-Vector3(below.position)).dot(gravity_up)-hull.position.y)
    var falling := -velocity.dot(gravity_up)
    var until_floor := (sqrt(falling*falling+2.0*GRAVITY*drop)-falling)/GRAVITY
    roll_duration = clampf(until_floor*.82,.16,.78)

func _roll_in_flight(dt: float) -> void:
    roll_progress = minf(1.0,roll_progress+dt/roll_duration)
    var t := smoothstep(0.0,1.0,roll_progress)
    # A signed half-turn about local forward avoids the ambiguous shortest
    # arc between antiparallel ups. Level a sloped ceiling simultaneously.
    var level := Quaternion(-roll_start.y,gravity_up)
    var pose := Basis(Quaternion.IDENTITY.slerp(level,t))*roll_start*Basis(Vector3.FORWARD,t*PI)
    var pod := hull.global_position
    global_basis = pose.orthonormalized()
    surface_normal = global_basis.y
    up_direction = surface_normal
    global_position += pod-hull.global_position

func _take_off(launch: bool) -> void:
    _unlock()
    is_drifting = false
    wall_sliding = false
    air_motion = Vector2.ZERO
    air_manual = 0.0
    yaw_pending = 0.0
    landing_reach = 0.0
    touchdown = 0.0
    last_surface_normal = surface_normal
    roll_progress = 1.0
    imbalance = 0.0
    adhesion_active = false
    edge_slide = Vector3.ZERO
    tip_angle = Vector2.ZERO
    tip_rate = Vector2.ZERO
    windup_left = 0.0
    flight_time = 0.0
    boosted_flight = launch
    detach_time = .19 if launch else .06
    var front := (-global_basis.z).slide(gravity_up)
    if absf(last_surface_normal.dot(gravity_up))<=.5:
        front = -surface_normal.slide(Vector3.UP)
    if front.length_squared()<.001:
        front = Vector3.FORWARD
    air_frame = Basis.looking_at(front.normalized(),Vector3.UP)
    velocity = planar
    if launch:
        if surface_normal.y<.6:
            velocity = surface_normal*wall_jump_push+Vector3.UP*jump_force
            if velocity.dot(surface_normal)<1.25:
                velocity += surface_normal*(1.25-velocity.dot(surface_normal))
        else:
            var boost := maxf(0.0,launch_push-planar.length())
            velocity += gravity_up*jump_force+front.normalized()*boost
        $TraversalFX.boost()
        spring_rate.y = 1.6
    if last_surface_normal.dot(gravity_up)<-.5 and launch:
        _start_roll()
    planar = Vector3.ZERO

func _slide(motion: Vector3) -> void:
    if motion.length_squared()<.000000001:
        return
    var hit := move_and_collide(motion)
    if hit:
        move_and_collide(hit.get_remainder().slide(hit.get_normal()))

# The centre feeler only refines ride height. It cannot grant support.
func _surface_move(dt: float) -> void:
    var up := surface_normal
    var motion := planar*dt
    var anticipation := 0.0
    if not planar.is_zero_approx():
        var ahead := planar.normalized()
        for span: float in [.42,.86,1.25]:
            var spot := global_position+ahead*span
            var hit := probe(spot+up*(max_step_up+.1),spot-up*.12)
            if hit.is_empty() or not _within_limit(hit.normal,up):
                continue
            var rise := (Vector3(hit.position)-global_position).dot(up)
            if rise>0.0 and rise<=max_step_up and hit.normal.dot(up)>.99:
                anticipation = maxf(anticipation,rise*smoothstep(1.35,.2,span))
    if anticipation>0.0:
        _slide(up*minf(anticipation,dt*3.2))
    _slide(motion)
    _survey()
    if footprint_count<3:
        _lose_support()
        return
    var center := _belly()
    var height: float = legs.support_height
    var contacts := 0
    var loaded_height := 0.0
    var upper_tread := -INF
    for l in legs.limbs:
        if l.grounded and l.supported:
            var h: float = (Vector3(l.ground.origin)-l.ground.basis.y*legs.PAD-global_position).dot(up)
            loaded_height += h
            upper_tread = maxf(upper_tread,h)
            contacts += 1
    if contacts>=2:
        height = loaded_height/contacts
    if not center.is_empty() and _within_limit(center.normal,up):
        var level := (Vector3(center.position)-global_position).dot(up)
        if absf(level)<=maxf(cling_range,max_step_up):
            height = lerpf(height,level,.55) if contacts>=2 else level
            height = maxf(height,level-floor_snap_length)
    # Straddle the split bridge: a ray through its centre gap can see
    # the ground far below the two actual load-bearing lanes.
    for side: float in [-.5,.5]:
        var at := global_position + global_basis.x*side
        var lane := probe(at+up*(max_step_up+.05),at-up*.59)
        if not lane.is_empty() and _within_limit(lane.normal,up):
            var delta := (Vector3(lane.position)-at).dot(up)
            if delta<=max_step_up:
                height = maxf(height,delta)
    if anticipation>0.0:
        height = maxf(height,0.0)
    # While straddling a drop, keep the high tread in the probe window.
    # Otherwise the belly ray reclassifies the loaded rear feet as walls
    # and reverses the gravity moment about the edge.
    if contacts>=2:
        height = maxf(height,upper_tread-max_step_up+.025)
    var sink := minf(adhesion_force*.12*dt,maxf(0.0,-height))
    velocity = planar - up*adhesion_force*dt
    _slide(up*(minf(maxf(0.0,height),dt*4.2)-sink))
    _survey()
    if footprint_count<3:
        _lose_support()

func _align_flight(up: Vector3,dt: float) -> void:
    var angle := surface_normal.angle_to(up)
    if angle<.0001:
        return
    var axis := surface_normal.cross(up)
    if axis.length_squared()<.00001:
        axis = global_basis.x
    _orient(surface_normal.rotated(axis.normalized(),minf(angle,dt*5.6)),true)

func _land(normal: Vector3,impact: float,grab: bool) -> void:
    adhesion_active = true
    boosted_flight = false
    roll_progress = 1.0
    imbalance = 0.0
    tip_angle = Vector2.ZERO
    tip_rate = Vector2.ZERO
    edge_slide = Vector3.ZERO
    landing_reach = 0.0
    touchdown = .14
    air_motion = Vector2.ZERO
    air_manual = 0.0
    air_speed = 0.0
    var tangent := velocity.slide(normal)
    planar = Vector3.ZERO if grab else tangent.slide(surface_normal).limit_length(sprint_speed)
    velocity = planar
    legs.reset_contacts(true)
    # Full catch compression at the configured impact speed, without
    # discarding a valid catch just because the approach was faster.
    var compression := clampf(impact/max_grab_fall_speed,0.0,1.0)
    hydro_dip = lerpf(.12,.27,compression) if grab else clampf(impact*.014,.03,.17)
    spring_rate.y = -minf(3.2,impact*.32)
    _survey()

func _air_turn(dt: float) -> void:
    air_manual = maxf(air_manual-dt,0.0)
    if air_motion.length_squared()<.0000001:
        return
    var delta := (air_motion*(1.0-exp(-22.0*dt))).limit_length(dt*15.0)
    air_motion -= delta
    var pod := hull.global_position
    var yaw := Basis(gravity_up,-delta.x*air_yaw_mix)
    var local := Basis(Vector3.RIGHT,-delta.y)*Basis(Vector3.FORWARD,delta.x)
    global_basis = (yaw*global_basis*local).orthonormalized()
    air_frame = (yaw*air_frame).orthonormalized()
    surface_normal = global_basis.y
    up_direction = surface_normal
    global_position += pod-hull.global_position

@export_group("Pair landing")
@export_range(.6,.9,.01) var pair_min_alignment := .62
@export_range(.18,.30,.01,"suffix:s") var pair_settle_time := .24
var pair_catch := {}
var last_pair: Array = []
var catch_lip := false

func _begin_pair(contact: Dictionary,impact: float) -> void:
    last_pair = contact.pair
    var n: Vector3 = contact.normal
    var facing := (Basis(Quaternion(global_basis.y,n))*global_basis).orthonormalized()
    var base := hull.global_position-facing*hull.position
    base += n*(contact.point-base).dot(n)
    contact.target = Transform3D(facing,base)
    contact.from = global_transform
    contact.time = 0.0
    contact.starts = []
    for leg in legs.limbs:
        contact.starts.append(leg.foot.global_transform)
    pair_catch = contact
    velocity = velocity.slide(n)
    air_motion = Vector2.ZERO
    air_manual = 0.0
    air_speed = 0.0
    hydro_dip = clampf(impact*.024,.13,.27)
    spring_rate.y = -minf(4.0,impact*.39)
    for p in contact.points.values():
        $MechanicalAudio.strike("step_steel",p,-13.0,.86)

func _settle_pair(dt: float) -> void:
    pair_catch.time += dt
    var t := minf(1.0,pair_catch.time/pair_settle_time)
    var target: Transform3D = pair_catch.target
    target.origin += velocity*dt
    pair_catch.target = target
    var frame: Transform3D = pair_catch.from.interpolate_with(target,1.0-pow(1.0-t,2.4))
    global_basis = frame.basis.orthonormalized()
    surface_normal = global_basis.y
    up_direction = surface_normal
    _slide(frame.origin-global_position)
    legs.brace_landing(pair_catch,target,t)
    suspension(dt,Vector3.ZERO,0.0)
    legs.solve(dt)
    grounded_legs = legs.grounded_legs
    if t>=1.0:
        pair_catch.clear()
        _survey()
        if footprint_count>=3:
            _land(target.basis.y,0.0,false)
            legs.solve(dt)
            grounded_legs = legs.grounded_legs
        else:
            detach_time = .18
            velocity -= gravity_up*.8
    $RangeEffects.advance(dt)
    grapple.pose(dt)
    _update_sensor()

# Require three local-down rays on a climbable surface or the grapple plane.
func _catch_surface(grapple_normal: Vector3 = Vector3.ZERO) -> bool:
    var up := global_basis.y
    var hits := 0
    var sum := Vector3.ZERO
    var center := Vector3.ZERO
    for l in legs.limbs:
        var start: Vector3 = global_position+global_basis*Vector3(l.home.x,hull.position.y,l.home.z)
        var hit := probe(start,start-up*(hull.position.y+grab_range))
        if hit.is_empty():
            continue
        var n: Vector3 = hit.normal
        if grapple_normal.is_zero_approx():
            if not hit.collider.is_in_group("climbable"):
                continue
        elif n.dot(grapple_normal)<.9:
            continue
        if n.dot(up)<=.35 or (hits>0 and n.dot(sum.normalized())<.78):
            continue
        var skimming := boosted_flight and n.dot(up)>.85 and velocity.dot(n)<3.8
        if not skimming and velocity.dot(n)>.25 and start.distance_to(hit.position)>hull.position.y+.16:
            continue
        center += Vector3(hit.position)
        sum += n
        hits += 1
    if hits<3:
        if hits>0 and boosted_flight and grapple_normal.is_zero_approx():
            var lip := sum.normalized()
            var distance: float = (hull.global_position-center/hits).dot(lip)-hull.position.y
            if lip.dot(up)>.85 and distance>-.2 and velocity.dot(lip)<3.8:
                # The leading pads skim the platform until the other pair
                # arrives. Preserve tangential motion without granting grip.
                catch_lip = true
                if distance<.18 and velocity.dot(lip)<0.0:
                    velocity = velocity.slide(lip)
        return false
    var normal := sum.normalized()
    var gap := (hull.global_position-center/hits).dot(normal)-hull.position.y
    if absf(gap)>grab_range:
        return false
    var aligned := (Basis(Quaternion(up,normal))*global_basis).orthonormalized()
    var landing := Transform3D(aligned,hull.global_position-aligned*hull.position-normal*gap)
    if legs.survey(landing,false)<3:
        return false
    var before := global_transform
    _orient(normal,true)
    _slide(landing.origin-global_position)
    _survey()
    if footprint_count<3 or global_position.distance_to(landing.origin)>.09:
        global_transform = before
        surface_normal = up
        up_direction = up
        return false
    _land(normal,absf(velocity.dot(normal)),true)
    return true

func _air_move(dt: float,input: Vector3,speed: float) -> void:
    flight_time += dt
    detach_time = maxf(0.0,detach_time-dt)
    _air_turn(dt)
    var aim := input.slide(gravity_up).limit_length()
    if not aim.is_zero_approx():
        var lateral := velocity.slide(Vector3.UP).move_toward(aim*maxf(speed,5.25),air_control*dt)
        velocity = lateral+Vector3.UP*velocity.y
    if not edge_slide.is_zero_approx():
        tip_rate += (tip_accel-3.8*tip_rate)*dt
        tip_angle = (tip_angle+tip_rate*dt).limit_length(.56)
        # Keep sliding off the lip if the underside is still on the corner.
        velocity += edge_slide*clampf(4.0-velocity.dot(edge_slide),0.0,GRAVITY*.52*dt)
    var rolling := roll_progress<1.0
    if rolling:
        _roll_in_flight(dt)
    velocity -= gravity_up*GRAVITY*dt
    air_speed = velocity.y
    var impact := -velocity.y
    catch_lip = false
    if not rolling and detach_time<=0.0 and _catch_surface():
        return
    var down_range := hull.position.y+maxf(1.12,impact*.2)
    var floor_hit := probe(hull.global_position,hull.global_position-gravity_up*down_range)
    var gap_below := INF
    if not floor_hit.is_empty() and _within_limit(floor_hit.normal,gravity_up):
        gap_below = (hull.global_position-Vector3(floor_hit.position)).dot(gravity_up)-hull.position.y
    var near_floor := gap_below<=1.12
    landing_reach = 0.0
    if impact>0.0 and surface_normal.dot(gravity_up)>.8 and is_finite(gap_below):
        landing_reach = smoothstep(.19,.035,gap_below/maxf(impact,3.0))
    # Let the player finish an inversion before passive righting resumes.
    var steering := air_manual>0.0 or air_motion.length_squared()>.0004
    var alignment := global_basis.y.dot(gravity_up)
    if not rolling and detach_time<=0.0 and impact>0.0 and alignment>=pair_min_alignment and alignment<.94:
        var contact: Dictionary = legs.landing_pair(impact,dt)
        if not contact.is_empty():
            _begin_pair(contact,impact)
            return
    var off_axis: bool = alignment<.55 or (alignment<pair_min_alignment and impact>=collapse.crash_speed)
    # A powered foot-first approach may touch the lip before the third
    # pad reaches a climbable ceiling. Only a three-pad survey can attach.
    if not rolling and not catch_lip and off_axis and detach_time<=0.0 and collapse.will_hit(velocity*dt):
        _collapse()
        return
    var level := boosted_flight or alignment>.8 or (near_floor and not off_axis)
    if not rolling and not catch_lip and not steering and level and impact>=0.0 and (near_floor or flight_time>.36):
        _align_flight(gravity_up,dt)
    var hit := move_and_collide(velocity*dt)
    if hit:
        velocity = velocity.slide(hit.get_normal())
        _slide(hit.get_remainder().slide(hit.get_normal()))
    _survey()
    if roll_progress<1.0 or detach_time>0.0 or impact<0.0 or surface_normal.dot(gravity_up)<.94:
        return
    var ground := _belly()
    var landing: float = legs.support_height
    if not ground.is_empty() and _within_limit(ground.normal,Vector3.UP):
        landing = (Vector3(ground.position)-global_position).dot(surface_normal)
    if landing>=-.035 and landing<.85 and not ground.is_empty():
        var candidate := global_transform.translated(surface_normal*landing)
        if not edge_slide.is_zero_approx() and flight_time<.65 and candidate.origin.dot(gravity_up)>=slip_level-.08:
            return
        if legs.survey(candidate,false)<3:
            return
        _slide(surface_normal*landing)
        _survey()
        if footprint_count>=3:
            _land(legs.support_axis,impact,false)

# Brake before the leading feet enter a curved climb. At sprint speed the
# stopping distance is longer than the entire floor-to-wall transition.
func _approach_speed(speed: float,travel: Vector3) -> float:
    if speed<=CLIMB_SPEED or travel.is_zero_approx():
        return speed
    # Do not accelerate while the hull straddles the crest of a step.
    for l in legs.limbs:
        if l.grounded and l.ground.basis.y.dot(surface_normal)>.99:
            var split: float = (l.ground.origin-global_position).dot(surface_normal)-legs.PAD
            if absf(split)>.265:
                return CLIMB_SPEED
    var forward := travel.normalized()
    var start := global_position+surface_normal*.29
    var stopping := (speed*speed-CLIMB_SPEED*CLIMB_SPEED)/(2.0*acceleration)
    var ahead := probe(start,start+forward*(stopping+3.8))
    if ahead.is_empty():
        return speed
    var slope: float = ahead.normal.dot(gravity_up)
    if not ahead.collider.is_in_group("climbable") and (slope>.93 or slope<.74):
        # A tall step needs time for a three-pad transfer. Check for a top
        # face within step height so a solid wall cannot be mistaken for it.
        if absf(slope)>.2:
            return speed
        var edge: Vector3 = ahead.position+forward*.12
        var tread := probe(edge+surface_normal*max_step_up,edge-surface_normal*.02)
        if tread.is_empty() or tread.normal.dot(surface_normal)<.94 or (tread.position-global_position).dot(surface_normal)>max_step_up+.001:
            return speed
    var room := maxf(0.0,start.distance_to(ahead.position)-3.8)
    return minf(speed,sqrt(CLIMB_SPEED*CLIMB_SPEED+2.0*acceleration*room))

func stance_speed() -> float:
    var ratio := stance_height_ratio
    return lerpf(low_stance_speed,1.0,ratio*2.0) if ratio<.5 else lerpf(1.0,high_stance_speed,ratio*2.0-1.0)

func _drift_state() -> void:
    var held := Input.is_action_pressed(&"drift")
    var was_sliding := is_drifting
    is_drifting = false
    wall_sliding = false
    if not held:
        drift_spent = false
    if not held or not adhesion_active or anchor_locked or lock_requested or collapse.busy() or grapple.pulling():
        return
    var alignment := surface_normal.dot(gravity_up)
    if alignment<-.5:
        _take_off(false)
        roll_progress = 1.0
        detach_time = .4
        return
    wall_sliding = alignment<=.5
    if was_sliding and not wall_sliding and planar.length()<min_drift_exit_speed:
        drift_spent = true
    is_drifting = wall_sliding or (not drift_spent and (was_sliding or planar.length()>min_drift_entry_speed))

    if is_drifting and not was_sliding:
        slide_elapsed = 0.0
        if not wall_sliding and slip_rearm<=0.0:
            planar *= drift_entry_gain
            slip_rearm = drift_glide_time

func _tick_dash(dt: float) -> void:
    dash_pulse = maxf(0.0,dash_pulse-dt*2.35)
    dash_left = 0.0 if dash_left<=dt+.000001 else dash_left-dt

func _dash() -> void:
    var forward := -global_basis.z.slide(surface_normal).normalized()
    var axis := planar.normalized().lerp(forward,.28).normalized()
    planar = (planar+axis*drift_dash_speed).limit_length(dash_cap)
    dash_left = drift_dash_cooldown
    dash_pulse = 1.0
    $TraversalFX.boost(true)
    spring_rate.y += .44

func _coast(dt: float, input_axis: float) -> float:
    slide_elapsed += dt
    var turn := clampf(_yaw_step(dt)-input_axis*max_drift_steer_rate,-max_drift_steer_rate,max_drift_steer_rate)
    var gravity_vec := -gravity_up*GRAVITY
    var downhill := gravity_vec.slide(surface_normal)
    if wall_sliding:
        var down := downhill.normalized()
        var across := down.cross(surface_normal)
        if across.dot(global_basis.x)<0.0:
            across = -across
        var slide := (maxf(0.0,planar.dot(down))+downhill.length()*dt)/(1.0+wall_slide_drag*dt)
        var lateral := move_toward(planar.dot(across),-turn*1.65,4.0*dt)
        planar = down*slide+across*lateral
        return 0.0
    var surface: String = $TraversalFX.surface_at($BellyFeeler.get_collider())
    var friction := drift_friction*float({"sand":1.28,"metal":.86}.get(surface,1.0))
    friction *= lerpf(.095,1.0,smoothstep(drift_glide_time,drift_glide_time+1.15,slide_elapsed))
    var cap := lerpf(downhill_cap,dash_cap,dash_pulse)
    planar = (planar.rotated(surface_normal,turn*dt)+downhill*dt).limit_length(cap)
    planar = planar.move_toward(Vector3.ZERO,dt*friction*absf(gravity_vec.dot(surface_normal)))
    return turn

var body_spin := Vector3.ZERO

func drive(dt: float, direction: Vector3, fast: bool) -> void:
    if collapse.down:
        return
    var before_turn := global_basis
    if collapse.busy():
        direction = Vector3.ZERO
        fast = false
        turn_input = 0.0
        skeleton.reset_bone_poses()
    clock += dt
    slip_rearm = maxf(0.0,slip_rearm-dt)
    _tick_dash(dt)
    if not pair_catch.is_empty():
        _settle_pair(dt)
        return
    grapple.begin_tick(dt)
    aim_pitch = lerpf(aim_pitch,pitch_goal,1.0-exp(-_response()*dt))
    stance_height_ratio = lerpf(stance_height_ratio,stance_goal,1.0-exp(-8.0*dt))
    var ratio := stance_height_ratio
    var factor := stance_speed()
    if anchor_locked or lock_requested:
        direction = Vector3.ZERO
        planar = Vector3.ZERO
        velocity = Vector3.ZERO
    _drift_state()
    var fast_goal := 1.0 if fast and not is_drifting and direction.length_squared()>.05 else 0.0
    speed_blend = move_toward(speed_blend,fast_goal,dt*3.4)
    var top_speed := minf(sprint_speed,lerpf(walk_speed,sprint_speed,speed_blend)*factor)
    legs.commanded = Vector3.ZERO
    if adhesion_active:
        _slide(legs.support_motion())
        legs.measure_width(dt,planar if is_drifting else direction*top_speed)
        top_speed *= legs.lateral_stance_scale
        # A three-contact climb has one quarter-cycle per leg to move.
        var slope := surface_normal.dot(gravity_up)
        top_speed = minf(top_speed,lerpf(CLIMB_SPEED,sprint_speed*factor,smoothstep(.94,.968,slope)))
        if slope>.94:
            top_speed = _approach_speed(top_speed,planar if planar.length_squared()>1.0 else direction)
        # Shorter strides keep the knee capsules inside narrow passages.
        if legs.lateral_stance_scale<.94:
            top_speed = minf(top_speed,lerpf(4.0,9.0,smoothstep(.55,.94,legs.lateral_stance_scale)))
    var prev := global_position
    var yaw_rate := 0.0
    var local_accel := Vector3.ZERO
    var was_attached := adhesion_active
    _survey()
    if adhesion_active and footprint_count<3:
        # Valid wall and ceiling adhesion takes precedence over world up.
        # An unsupported pod already resting on its flank cannot drive.
        if global_basis.y.dot(gravity_up)<.25 and not collapse.busy() and collapse.will_hit(Vector3.ZERO):
            _collapse()
            return
        _lose_support()
    if dash_queued and is_drifting and dash_left<=0.0 and not wall_sliding:
        _dash()
    dash_queued = false
    if jump_queued and adhesion_active:
        if surface_normal.y<.6:
            _take_off(true)
        else:
            windup_left = WINDUP
    jump_queued = false
    if windup_left>0.0:
        windup_left = maxf(0.0,windup_left-dt)
        if windup_left==0.0:
            _take_off(true)
    if anchor_locked and footprint_count<4:
        _unlock()
    if grapple.pulling():
        grapple.move_body(dt)
    elif anchor_locked:
        velocity = Vector3.ZERO
    elif adhesion_active:
        var desired := direction.slide(surface_normal).limit_length()*top_speed
        legs.commanded = desired
        var old_planar := planar
        var accel := braking if desired.is_zero_approx() else acceleration
        if is_drifting:
            yaw_rate = _coast(dt,direction.dot(global_basis.x))
            legs.commanded = planar
        else:
            if windup_left<=0.0 or desired.length_squared()>planar.length_squared():
                planar = planar.move_toward(desired,accel*dt)
            yaw_rate = _yaw_step(dt)
        local_accel = global_basis.inverse()*((planar-old_planar)/dt)
        _follow_ground(_belly(),planar,dt)
        yaw_rate = legs.check_clearance(planar,yaw_rate,dt)
        if legs.wall_blocked:
            planar = legs.project_velocity(planar)
        global_basis = (global_basis*Basis(Vector3.UP,yaw_rate*dt)).orthonormalized()
        _surface_move(dt)
        if adhesion_active:
            velocity = (global_position-prev)/dt
    elif was_attached:
        # Keep the launch impulse exact for the first physics tick.
        _slide(velocity*dt)
    else:
        if roll_progress>=1.0:
            var turn := Basis(Vector3.UP,_yaw_step(dt)*dt)
            global_basis = (global_basis*turn).orthonormalized()
            air_frame = (air_frame*turn).orthonormalized()
        _air_move(dt,direction,top_speed)
        if collapse.down:
            return
        if not pair_catch.is_empty():
            _settle_pair(dt)
            return
    var change := (global_basis*before_turn.transposed()).orthonormalized().get_rotation_quaternion()
    body_spin = (change.get_axis()*change.get_angle()/dt).limit_length(12.0) if change.get_angle()>.0001 else Vector3.ZERO
    if not adhesion_active:
        grounded_legs = 0
    var rise := (global_position-prev).dot(surface_normal)
    if was_attached and adhesion_active and absf(rise)>.035:
        spring.y -= clampf(rise,-.15,.15)
    var travel := (global_position-prev).slide(surface_normal)/dt
    var side := planar.dot(global_basis.x)
    var slide_goal := clampf(side/6.0-yaw_rate*.86,-1.0,1.0) if is_drifting else 0.0
    drift_load = lerpf(drift_load,slide_goal,1.0-exp(-dt*9.0))
    legs.update_contacts(dt,travel.limit_length(sprint_speed),yaw_rate,ratio,not adhesion_active)
    suspension(dt,local_accel,yaw_rate)
    legs.solve(dt)
    _anchor()
    $RangeEffects.advance(dt)
    grapple.pose(dt)
    _update_sensor()
    measured_speed = velocity.length()
    grounded_legs = legs.grounded_legs if adhesion_active else 0
    touchdown = maxf(0.0,touchdown-dt)
    if adhesion_active:
        _edge_balance(dt)
    if adhesion_active and touchdown<=0.0 and (footprint_count<4 or surface_normal.dot(gravity_up)<.74) and grounded_legs<3:
        _lose_support()
        grounded_legs = 0
    if collapse.busy():
        collapse.blend_back(dt)
        if not collapse.busy():
            legs.set_powered(true)

# Look ahead far enough for the critically damped suspension to lift
# the hip sockets before a crossbar reaches them at maximum sprint.
func _clearance_height() -> float:
    var clearance := -.40
    var up := surface_normal
    var ahead := planar.normalized()
    var lead := clampf(planar.length()*.28,.35,2.1)
    for side: float in [-.48,.48]:
        var start := global_position + global_basis.x*side
        for i in range(-4,9):
            var span := i*.22 if i<0 else i*lead/8.0
            var point := start+ahead*span
            var hit := probe(point+up*(max_step_up+.08),point-up*.48)
            if hit.is_empty() or hit.normal.dot(up)<.985:
                continue
            var height := (Vector3(hit.position)-global_position).dot(up)
            if height>.018 and height<=max_step_up+.015:
                clearance = maxf(clearance,height-.24)
    return clearance

func suspension(dt: float,acc: Vector3,yaw_rate: float) -> void:
    var rest := skeleton.get_bone_rest(legs.cog)
    var ride := lerpf(min_ride_height,max_ride_height,stance_height_ratio)
    var narrow := 1.0-smoothstep(.55,.93,float(legs.lateral_stance_scale))
    ride = maxf(ride,lerpf(min_ride_height,1.10,narrow))
    var goal := Vector3(0,ride-rest.origin.y,0)
    var load_target := Vector3.ZERO
    if adhesion_active:
        var terrain: Vector3 = legs.support()
        var load_center: Vector3 = legs.load_center
        load_target = load_center.slide(Vector3.UP).limit_length(1.0)*load_shift
        load_target -= acc.slide(Vector3.UP).limit_length(12.0)*.002
        goal.x += load_target.z*.62 + legs.gait_moment.x*.14
        goal.z -= load_target.x*.62 + legs.gait_moment.y*.17
        goal.z *= 1.0-.82*narrow
        goal.x += clampf(terrain.x,-.50,.50) - clampf(acc.z*.006,-.08,.08)
        goal.z += clampf(terrain.z,-.43,.43) + clampf(-acc.x*.006+yaw_rate*.028,-.13,.13)
        goal.z -= deg_to_rad(drift_bank)*drift_load
        if is_drifting:
            goal.x += clampf(planar.dot(global_basis.z)*.005,-.085,.085)
            goal.y -= .065
        goal.y += clampf(terrain.y,-.30,.26)
        if not anchor_locked:
            goal.y += sin(clock*2.35)*.008
        if windup_left>0.0:
            goal.y -= .21
        if planar.length()>.1:
            goal.y = maxf(goal.y,_clearance_height())
    else:
        goal.x += clampf(air_speed*.012,-.09,.09)+tip_angle.x
        goal.z += tip_angle.y
    weight_offset = weight_offset.lerp(load_target,1.0-exp(-10.0*dt))
    rest.origin += weight_offset
    goal.y -= hydro_dip
    hydro_dip *= exp(-dt*7.0)
    # Substep the unit-mass spring. The default damping ratio is exactly 1.
    var count := maxi(1,ceili(dt*240.0))
    var h := dt/count
    var damping := 2.0*sqrt(spring_stiffness)*spring_damping
    for i in count:
        spring_rate += ((goal-spring)*spring_stiffness-spring_rate*damping)*h
        spring += spring_rate*h
    spring.y = clampf(spring.y,-.41,.61)
    rest.origin.y += spring.y
    rest.basis = Basis.from_euler(Vector3(spring.x,0,spring.z))
    rest.basis *= Basis(Vector3.RIGHT,aim_pitch*HULL_SHARE)
    skeleton.set_bone_pose(legs.cog,rest)
    var elevation := skeleton.get_bone_rest(elevation_index)
    elevation.basis *= Basis(Vector3.RIGHT,aim_pitch*(1.0-HULL_SHARE))
    skeleton.set_bone_pose(elevation_index,elevation)
    # This convex shell is fitted in COG space, above the underside.
    var lift := .035+crouch_collider_lift*(1.0-smoothstep(0.0,.5,stance_height_ratio))
    hull.transform = rest.translated_local(Vector3.UP*lift)
    blade_velocity += (-blade_angle*338.0-blade_velocity*15.0-spring_rate.y)*dt
    blade_angle = clampf(blade_angle+blade_velocity*dt,-.14,.14)
    skeleton.set_bone_pose_rotation(blade_index,Quaternion(Vector3.RIGHT,blade_angle))
