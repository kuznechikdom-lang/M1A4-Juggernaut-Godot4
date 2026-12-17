extends Node3D
## Two rigid, animated wire anchors. All coordinates in the simulation are
## world-space. The skeleton only receives the final local transforms.
@export_range(5.0,150.0,.5,"suffix:m") var max_grapple_range := 75.0
@export_range(5.0,55.0,.5,"suffix:m/s") var grapple_pull_speed := 32.0
@export_range(10,240,1,"suffix:m/s²") var grapple_pull_force := 92.0
@export_range(18,24,1) var rope_segments := 22
@export_range(0,40,.1,"suffix:m/s²") var rope_slack_gravity := 13.5

enum Phase { STOWED, FLYING, PULLING, RETURNING }
const HEAD_SPEED := 95.0
const SPIN := TAU*5.0
const TIP := .27
const SIDES := 6
const WIRE_RADIUS := .019

class Wire:
    var housing: int
    var spool: int
    var head: int
    var dock: Transform3D
    var visual: MeshInstance3D
    var point := Vector3.ZERO
    var frame := Basis.IDENTITY
    var target: Node3D
    var contact := Vector3.ZERO
    var normal := Vector3.ZERO
    var planted := false
    var local_frame := Basis.IDENTITY
    var turn := 0.0
    var tension := 0.0
    var spark_delay := 0.0
    var nodes := PackedVector3Array()
    var previous := PackedVector3Array()
    var length := 0.0

    func plant() -> Vector3:
        return target.to_global(contact)

    func outward() -> Vector3:
        return (target.global_basis.inverse().transposed()*normal).normalized()

@onready var walker := get_parent() as CharacterBody3D
@onready var rig: Skeleton3D = $"../XM2/Rig_Juggernaut/Skeleton3D"
@onready var fx := $"../TraversalFX"
var wires: Array[Wire] = []
var phase := Phase.STOWED
var elapsed := 0.0
var requested := false
var stalled := 0.0
var cable := ImmediateMesh.new()
var steel := StandardMaterial3D.new()

func _ready() -> void:
    for side in ["L","R"]:
        var w := Wire.new()
        w.housing = rig.find_bone("Grapple_Housing_"+side)
        w.spool = rig.find_bone("Grapple_Spool_"+side)
        w.head = rig.find_bone("Grapple_HookHead_"+side)
        w.visual = $"../XM2".find_child("Grapple_HookHead_"+side+"_Mesh",true,false) as MeshInstance3D
        w.dock = rig.get_bone_global_rest(w.housing).affine_inverse()*rig.get_bone_global_rest(w.head)
        wires.append(w)
    var lines := MeshInstance3D.new()
    lines.name = "WireCables"
    lines.mesh = cable
    add_child(lines)
    lines.top_level = true
    lines.global_transform = Transform3D.IDENTITY
    steel.albedo_color = Color("#99a6ae")
    steel.vertex_color_use_as_albedo = true
    steel.cull_mode = BaseMaterial3D.CULL_DISABLED
    steel.metallic = .72
    steel.roughness = .33
    steel.emission_enabled = true
    steel.emission = Color("#ff6c29")
    steel.emission_energy_multiplier = 0.0

func pulling() -> bool:
    return phase==Phase.PULLING

func label(index: int) -> String:
    if phase==Phase.STOWED:
        return "READY"
    if phase==Phase.RETURNING:
        return "REELING IN"
    if not wires[index].planted:
        return "IN FLIGHT"
    return "DEPLOYED (TENSION %d%%)"%roundi(wires[index].tension*100)

func _socket(w: Wire) -> Transform3D:
    return rig.global_transform*rig.get_bone_global_pose(w.housing)*w.dock

func toggle() -> void:
    if phase==Phase.STOWED:
        requested = not requested
    elif phase!=Phase.RETURNING:
        release()

func release() -> void:
    requested = false
    if phase==Phase.STOWED or phase==Phase.RETURNING:
        return
    if pulling():
        walker.detach_time = .09
    phase = Phase.RETURNING
    elapsed = 0.0
    for w in wires:
        w.planted = false
        w.target = null

func reset() -> void:
    requested = false
    phase = Phase.STOWED
    cable.clear_surfaces()
    for w in wires:
        w.turn = 0.0
        w.tension = 0.0
        w.planted = false
        w.target = null
        w.visual.layers = 2
        w.nodes.clear()
        w.previous.clear()
        rig.reset_bone_pose(w.head)
        rig.reset_bone_pose(w.spool)

func _ray(a: Vector3,b: Vector3) -> Dictionary:
    var query := PhysicsRayQueryParameters3D.create(a,b,1|8)
    return get_world_3d().direct_space_state.intersect_ray(query)

func _face(forward: Vector3,up: Vector3) -> Basis:
    var y := up.slide(forward)
    if y.length_squared()<.001:
        y = walker.global_basis.x.slide(forward)
    return Basis.looking_at(forward,y.normalized())

func _aim() -> void:
    var cam := get_viewport().get_camera_3d()
    if not cam:
        return
    var center := get_viewport().get_visible_rect().get_center()
    var eye := cam.project_ray_origin(center)
    var hit := _ray(eye,eye+cam.project_ray_normal(center)*max_grapple_range)
    if hit.is_empty():
        return
    var n: Vector3 = hit.normal
    var right := cam.global_basis.x.slide(n).normalized()
    if right.is_zero_approx():
        right = cam.global_basis.y.slide(n).normalized()
    # Find two unobstructed paths on the same visible surface. Narrow
    # targets use a smaller separation. A miss never starts a one-sided pull.
    for spread: float in [.32,.16,.055]:
        var pair: Array[Dictionary] = []
        for i in 2:
            var origin := _socket(wires[i]).origin
            var point: Vector3 = hit.position+right*spread*(2*i-1)
            var distance := origin.distance_to(point)
            if distance>max_grapple_range or distance<.65:
                break
            # Extend along the ray so grazing hits stay on the crosshair.
            var test := _ray(origin,point+origin.direction_to(point)*.1)
            if test.is_empty() or test.collider!=hit.collider or test.position.distance_to(point)>.16 or test.normal.dot(n)<.85:
                break
            pair.append(test)
        if pair.size()!=2:
            continue
        for i in 2:
            var w := wires[i]
            var socket := _socket(w)
            w.target = pair[i].collider as Node3D
            w.contact = w.target.to_local(pair[i].position)
            w.normal = (w.target.global_basis.transposed()*Vector3(pair[i].normal)).normalized()
            w.point = socket.origin
            w.frame = socket.basis
            w.length = 0.0
            w.spark_delay = 0.0
            w.nodes.resize(rope_segments)
            w.nodes.fill(w.point)
            w.previous = w.nodes.duplicate()
        elapsed = 0.0
        phase = Phase.FLYING
        $"../MechanicalAudio".strike("launch",walker.hull.global_position,-6.0)
        return

func _fly(w: Wire,dt: float) -> void:
    var n := w.outward()
    var end := w.plant()+n*TIP
    if not w.planted:
        var next := w.point.move_toward(end,HEAD_SPEED*dt)
        var block := _ray(w.point,next)
        if not block.is_empty() and block.collider!=w.target:
            release()
            return
        if w.point.distance_squared_to(end)>.00001:
            w.frame = _face(w.point.direction_to(end),walker.global_basis.y)
        w.point = next
        if not w.point.is_equal_approx(end):
            return
        w.planted = true
        w.local_frame = w.target.global_basis.inverse()*_face(-n,walker.global_basis.y)
        fx.wire_contact(w.plant(),n)
    w.frame = (w.target.global_basis*w.local_frame).orthonormalized()
    w.point = end

func begin_tick(dt: float) -> void:
    if requested:
        requested = false
        _aim()
    if phase==Phase.STOWED:
        return
    elapsed += dt
    if phase==Phase.RETURNING:
        return
    for w in wires:
        if not is_instance_valid(w.target) or not w.target.is_inside_tree() or w.target.is_queued_for_deletion():
            release()
            return
        if _socket(w).origin.distance_to(w.plant())>max_grapple_range+1.5:
            release()
            return
        _fly(w,dt)
        if phase==Phase.RETURNING:
            return
    if phase==Phase.FLYING and wires[0].planted and wires[1].planted:
        if walker.adhesion_active:
            walker._take_off(false)
        walker.roll_progress = 1.0
        walker.air_motion = Vector2.ZERO
        walker.air_manual = 0.0
        walker.edge_slide = Vector3.ZERO
        walker.landing_reach = 0.0
        walker.yaw_pending = 0.0
        phase = Phase.PULLING
        elapsed = 0.0
        stalled = 0.0
    if elapsed>max_grapple_range/grapple_pull_speed+2.0:
        release()

# Keep normal CharacterBody sweeps during the pull. The support solver
# alone decides whether the surface can bear the walker at the end.
func move_body(dt: float) -> void:
    var goal := (wires[0].plant()+wires[1].plant())*.5
    var normal := (wires[0].outward()+wires[1].outward()).normalized()
    var center: Vector3 = walker.hull.global_position
    var destination: Vector3 = goal+normal*(walker.hull.position.y+.09)
    var dist := center.distance_to(destination)
    if dist<10.0:
        walker._align_flight(normal,dt*1.65)
    var speed := minf(grapple_pull_speed,sqrt(2.0*grapple_pull_force*dist))
    var desired := center.direction_to(destination)*speed
    walker.velocity = walker.velocity.move_toward(desired,grapple_pull_force*dt)
    walker.air_speed = walker.velocity.dot(walker.gravity_up)
    walker.flight_time += dt
    var hit := walker.move_and_collide(walker.velocity*dt)
    if hit:
        walker.velocity = walker.velocity.slide(hit.get_normal())
        walker._slide(hit.get_remainder().slide(hit.get_normal()))
    var remaining := destination.distance_to(walker.hull.global_position)
    stalled = stalled+dt if remaining>=dist-.002 else 0.0
    if remaining<.85 and walker.global_basis.y.dot(normal)>.84 and walker._catch_surface(normal):
        release()
    elif remaining<.2 or stalled>.35:
        release()

# Preserve the transverse velocity of the interior points while the drum
# pays out or retrieves line. Keep the two end particles pinned every pass.
func _simulate(w: Wire,start: Vector3,dt: float) -> void:
    var last := w.nodes.size()-1
    var a := start-w.nodes[0]
    var b := w.point-w.nodes[last]
    var span := start.distance_to(w.point)
    var axis := start.direction_to(w.point)
    var lateral := axis.cross(walker.gravity_up).normalized()
    if lateral.is_zero_approx():
        lateral = walker.global_basis.x
    var tension_goal := 0.0
    if pulling():
        var approach := walker.velocity.dot(axis)/grapple_pull_speed
        tension_goal = clampf(.93-.21*approach+(span-w.length)*.12,.42,1.0)
    w.tension = lerpf(w.tension,tension_goal,1.0-exp(-dt*17.0))
    var sag := lerpf(.018,.0002,w.tension)
    if phase==Phase.RETURNING:
        sag = .045
    w.length = span+minf(span*sag,.5)
    var link := w.length/last
    var time: float = walker.clock
    var wave := .004 if pulling() else .061
    # Transverse restoring force increases as the reel takes up the slack.
    # Ease gravity into the two fixed endpoints to avoid kinks on long lines.
    var stiffness := lerpf(30.0,395.0,w.tension*w.tension)
    var gravity: Vector3 = -walker.gravity_up*rope_slack_gravity
    w.nodes[0] = start
    w.nodes[last] = w.point
    for i in range(1,last):
        var t := float(i)/last
        var velocity := (w.nodes[i]-w.previous[i])*exp(-dt*(6.0+15.0*w.tension))
        var carried := w.nodes[i]+a.lerp(b,t)
        w.previous[i] = carried
        var envelope := sin(PI*t)
        var pulse := sin(3.0*TAU*t-time*38.0)*wave
        var baseline := start.lerp(w.point,t)
        var accel := (gravity+lateral*pulse*740.0)*envelope+(baseline-carried)*stiffness
        var p := carried+velocity+accel*dt*dt
        w.nodes[i] = baseline+(p-baseline).limit_length(minf(span*.14,.65)*envelope)
    for iteration in 8:
        for index in last:
            var i := index if iteration%2==0 else last-1-index
            var delta := w.nodes[i+1]-w.nodes[i]
            # A slack link bends freely and only resists extension.
            if delta.length_squared()<=link*link:
                continue
            var fix := delta-delta.normalized()*link
            if i>0:
                w.nodes[i] += fix*(1.0 if i+1==last else .5)
            if i+1<last:
                w.nodes[i+1] -= fix*(1.0 if i==0 else .5)

    # Keep slack particles above nearby surfaces, even on grazing shots.
    for i in range(1,last):
        var chord := start.lerp(w.point,float(i)/last)
        var deviation := chord.direction_to(w.nodes[i])
        if deviation.is_zero_approx():
            continue
        var ground := _ray(chord,w.nodes[i]+deviation*WIRE_RADIUS)
        if not ground.is_empty():
            w.nodes[i] = ground.position+ground.normal*WIRE_RADIUS
            w.previous[i] = w.nodes[i]

func _tube(w: Wire) -> void:
    var tint := Color("#65747e").lerp(Color("#e79b54"),w.tension*.7)
    var previous_ring := PackedVector3Array()
    var right: Vector3 = walker.global_basis.x
    for i in w.nodes.size():
        var axis := w.nodes[maxi(0,i-1)].direction_to(w.nodes[mini(w.nodes.size()-1,i+1)])
        if axis.is_zero_approx():
            continue
        right = right.slide(axis).normalized()
        if right.is_zero_approx():
            right = axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
        var ring := PackedVector3Array()
        for j in SIDES:
            ring.append(right.rotated(axis,TAU*j/SIDES))
        if not previous_ring.is_empty():
            for j in SIDES:
                var next := (j+1)%SIDES
                for index in [j,j+SIDES,next,next,j+SIDES,next+SIDES]:
                    var past: bool = index<SIDES
                    var n: Vector3 = previous_ring[index] if past else ring[index-SIDES]
                    cable.surface_set_normal(n)
                    cable.surface_set_color(tint)
                    cable.surface_add_vertex(w.nodes[i-1 if past else i]+n*WIRE_RADIUS)
        previous_ring = ring

func pose(dt: float) -> void:
    if phase==Phase.STOWED:
        return
    var drawing := false
    cable.clear_surfaces()
    steel.emission_energy_multiplier = .38*(wires[0].tension+wires[1].tension)
    for w in wires:
        var dock := _socket(w)
        if phase==Phase.RETURNING:
            var dist := w.point.distance_to(dock.origin)
            w.point = w.point.move_toward(dock.origin,HEAD_SPEED*dt)
            w.frame = w.frame.slerp(dock.basis.orthonormalized(),clampf(HEAD_SPEED*dt/maxf(dist,.01),0.0,1.0))
        var deployed := w.point.distance_to(dock.origin)>.001
        w.visual.layers = 1 if deployed else 2
        var head := Transform3D(w.frame,w.point)
        rig.set_bone_global_pose(w.head,rig.global_transform.affine_inverse()*head)
        w.turn = wrapf(w.turn+dt*SPIN*(1.0 if phase==Phase.FLYING else -1.0),-PI,PI)
        rig.set_bone_pose_rotation(w.spool,Quaternion(Vector3.RIGHT,w.turn))
        w.spark_delay -= dt
        if deployed and w.spark_delay<=0.0:
            var drum := rig.global_transform*rig.get_bone_global_pose(w.spool)
            fx.wire_spark(drum.origin+dock.basis.y*.097,dock.basis.y)
            w.spark_delay = .145
        _simulate(w,dock.origin,dt)
        if deployed:
            if not drawing:
                cable.surface_begin(Mesh.PRIMITIVE_TRIANGLES,steel)
                drawing = true
            _tube(w)
    if drawing:
        cable.surface_end()
    elif phase==Phase.RETURNING:
        $"../MechanicalAudio".strike("dock",walker.hull.global_position,-9.0)
        reset()
