extends CharacterBody3D
## The root is a virtual support plane. Only the raised pod has body
## collision. Ground following and landing require independent foot probes.
@export_group("Drive")
@export_range(1, 16, .05, "suffix:m/s") var walk_speed := 11.0
@export_range(3, 24, .01, "suffix:m/s") var sprint_speed := 16.67
@export_range(4, 18, .1, "suffix:m/s") var jump_force := 12.6
@export_range(5, 50, .5) var acceleration := 24.0
@export_range(6, 60, .5) var braking := 32.0
@export_range(.1, .9, .01) var drift_grip := .40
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
var air_speed := 0.0
var air_frame := Basis.IDENTITY
var floor_query := PhysicsRayQueryParameters3D.new()
var hydro_dip := 0.0
var is_drifting := false
var drift_load := 0.0
var air_motion := Vector2.ZERO
var air_manual := 0.0
var anchor_locked := false
var lock_requested := false
var shake := 0.0
var current_zoom := 1.0
var target_zoom := 1.0
var saved_zoom := 6.0
const MAGNIFICATIONS := [1.0,2.0,4.0,8.0,15.0,30.0]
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
        if collapse.down:
            _recover()
        elif not collapse.busy():
            first_person = false
            _unlock()
            yaw_pending = 0.0
            grapple.reset()
            legs.set_powered(false)
            collapse.cut_power(velocity)
            windup_left = 0.0
            jump_queued = false
            velocity = Vector3.ZERO
            planar = Vector3.ZERO
    elif not collapse.busy():
        if event.is_action_pressed(&"toggle_view") and chase:
            first_person = not first_person
            free_look = false
        elif event.is_action_pressed(&"grapple_fire"):
            grapple.toggle()
        elif event.is_action_pressed(&"jump"):
            _unlock()
            var boost_out: bool = grapple.pulling()
            grapple.release()
            if boost_out:
                # Carry the current tangent into a single boost off the line.
                velocity = velocity.slide(gravity_up)+gravity_up*maxf(jump_force,velocity.dot(gravity_up))
                $TraversalFX.boost()
                spring_rate.y = 1.6
                detach_time = .19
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

func _recover() -> void:
    # The unpowered physical bones fall under world gravity.
    var front := (-global_basis.z).slide(Vector3.UP)
    if front.length_squared() < 0.001:
        front = Vector3.FORWARD
    global_basis = Basis.looking_at(front.normalized(),Vector3.UP)
    roll_progress = 1.0
    edge_slide = Vector3.ZERO
    imbalance = 0.0
    tip_angle = Vector2.ZERO
    landing_reach = 0.0
    surface_normal = global_basis.y
    up_direction = surface_normal
    collapse.restart()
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
    if view_blend<=0.0 and chase:
        if optics.current:
            chase.camera.make_current()
        return
    var t := smoothstep(0.0,1.0,view_blend)
    var lens := sensor_pose
    if chase:
        var outside: Camera3D = chase.camera
        lens = outside.global_transform.interpolate_with(sensor_pose,t)
    var magnified := rad_to_deg(2.0*atan(tan(deg_to_rad(base_fov)*.5)/current_zoom))
    optics.fov = lerpf(chase.camera.fov,magnified,t) if chase else magnified
    optics.global_transform = lens.orthonormalized().translated_local(vibration/current_zoom)
    if not optics.current:
        optics.make_current()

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
    var speed := (4.1 if is_drifting else 2.8)*float(legs.lateral_stance_scale)
    step = clampf(step,-speed*dt,speed*dt)
    yaw_pending -= step
    return step/dt + turn_input*1.72*float(legs.lateral_stance_scale)

func _physics_process(dt: float) -> void:
    if collapse.down:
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
    if last_surface_normal.dot(gravity_up)<-.5:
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
        if velocity.dot(n)>.25 and start.distance_to(hit.position)>hull.position.y+.16:
            continue
        center += Vector3(hit.position)
        sum += n
        hits += 1
    if hits<3:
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
    if not rolling and not steering and impact>=0.0 and (near_floor or flight_time>.36):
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

func drive(dt: float, direction: Vector3, fast: bool) -> void:
    clock += dt
    grapple.begin_tick(dt)
    aim_pitch = lerpf(aim_pitch,pitch_goal,1.0-exp(-_response()*dt))
    stance_height_ratio = lerpf(stance_height_ratio,stance_goal,1.0-exp(-8.0*dt))
    var ratio := stance_height_ratio
    var factor := stance_speed()
    if anchor_locked or lock_requested:
        direction = Vector3.ZERO
        planar = Vector3.ZERO
        velocity = Vector3.ZERO
    is_drifting = adhesion_active and not (anchor_locked or lock_requested) and Input.is_action_pressed(&"drift") and (planar.length()>.65 or not direction.is_zero_approx())
    var fast_goal := 1.0 if fast and direction.length_squared()>.05 else 0.0
    speed_blend = move_toward(speed_blend,fast_goal,dt*3.4)
    var top_speed := minf(sprint_speed,lerpf(walk_speed,sprint_speed,speed_blend)*factor)
    legs.commanded = Vector3.ZERO
    if adhesion_active:
        _slide(legs.support_motion())
        legs.measure_width(dt,direction*top_speed)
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
        _lose_support()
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
            var lateral := global_basis.x
            var side_speed := move_toward(planar.dot(lateral),desired.dot(lateral),accel*drift_grip*dt)
            var drive_speed := planar.slide(lateral).move_toward(desired.slide(lateral),accel*dt)
            planar = (drive_speed+lateral*side_speed).limit_length(sprint_speed)
        elif windup_left<=0.0 or desired.length_squared()>planar.length_squared():
            planar = planar.move_toward(desired,accel*dt)
        local_accel = global_basis.inverse()*((planar-old_planar)/dt)
        yaw_rate = _yaw_step(dt)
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
    if not adhesion_active:
        grounded_legs = 0
    var rise := (global_position-prev).dot(surface_normal)
    if was_attached and adhesion_active and absf(rise)>.035:
        spring.y -= clampf(rise,-.15,.15)
    var travel := (global_position-prev).slide(surface_normal)/dt
    var side := planar.dot(global_basis.x)
    var slide_goal := clampf(side/6.0+yaw_rate*.18,-1.0,1.0) if is_drifting else 0.0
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
