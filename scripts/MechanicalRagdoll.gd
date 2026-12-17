extends Node
## One owner for each joint. The powered contacts and the Jolt links are mutually exclusive.
@export_range(.1,1.0,.01) var settle_speed := .35
@export_range(.1,2.0,.05) var settle_time := .30
@export_range(.15,1.2,.05) var blend_time := .25
@export_range(4,20,.5) var crash_speed := 8.0
const WORLD := 1 | 8
const FALLEN := 16
enum Stage { POWERED, TUMBLE, BRACE, PUSH, BLEND }
var stage := Stage.POWERED
var actor: CharacterBody3D
var skeleton: Skeleton3D
var sim: PhysicalBoneSimulator3D
var links: Dictionary = {}
var cached_pose: Dictionary = {}
var pad_start := {}
var down := false
var recovery_left := 0.0
var core: int
var keel: int
var magazine_shape: CollisionShape3D
var total_mass := 0.0
var kick_count := 0
var quiet := 0.0
var elapsed := 0.0
var avg_bone_speed := 0.0
var foot_contacts := 0
var lift_side := 1.0
var heading := Basis.IDENTITY
var plants := {}
var last_speed := {}
var impact_delay := 0.0
var up: Vector3
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var sweep := PhysicsShapeQueryParameters3D.new()

# Runs after the simulator so the hydraulic sleeves follow the actual ragdoll anchors.
class HydraulicFollower extends SkeletonModifier3D:
    var legs
    func _process_modification_with_delta(_dt: float) -> void:
        for leg in legs.limbs:
            legs.align_piston(leg)
var follower: HydraulicFollower

func build(owner_body: CharacterBody3D, rig: Skeleton3D, legs: Node) -> void:
    actor = owner_body
    skeleton = rig
    core = skeleton.find_bone("COG_Chassis")
    sim = PhysicalBoneSimulator3D.new()
    sim.name = "MechanicalSimulator"
    skeleton.add_child(sim)
    sim.active = false
    up = actor.gravity_up
    sweep.collision_mask = WORLD
    sweep.margin = .055
    # Offsets are measured in the imported bind pose, in metres. Split the
    # long dorsal assembly so neither the nose gap nor the underside is solid.
    var hull := link(core,Vector3.ZERO,2250,0)
    box(hull,Vector3(1.38,1.18,1.88),Vector3(0,-.013,.018))
    box(hull,Vector3(1.38,.67,.66),Vector3(0,-.055,-1.172))
    box(hull,Vector3(1.1,.94,.33),Vector3(0,-.04,1.114))
    box(hull,Vector3(.83,.23,1.1),Vector3(0,.61,.12))
    var top := link(skeleton.find_bone("Cannon_Pitch"),Vector3(0,.01,.46),880,2)
    box(top,Vector3(.74,1.16,2.22),Vector3(0,-.024,-.032))
    magazine_shape = box(top,Vector3(.56,.68,.66),Vector3(0,-.8,.58))
    var rail := link(skeleton.find_bone("Barrel_Recoil"),Vector3(0,0,-1.67),425,1)
    box(rail,Vector3(.49,.70,1.54),Vector3(0,.059,.60))
    box(rail,Vector3(.3,.34,1.40),Vector3(0,0,-.87))
    box(rail,Vector3(.31,.5,.5),Vector3(0,-.07,-1.8))
    for l in legs.limbs:
        segment(l.hip,l.b-l.a,.182,290,56)
        segment(l.upper,l.c-l.b,.204,620,80)
        segment(l.lower,l.d-l.c,.223,650,96)
        var pad := link(l.toe,Vector3.DOWN*.047,180,60)
        box(pad,Vector3(.46,.33,.46),Vector3.ZERO)
    keel = skeleton.find_bone("Rear_Stabilizers")
    var skid := link(keel,Vector3(0,-.02,-.64),220,26)
    for side in [-.408,.408]:
        box(skid,Vector3(.29,.49,2.05),Vector3(side,.02,.04))
    for i in links:
        var pb: PhysicalBone3D = links[i]
        # Joint sockets share a pin. Only exclude direct neighbours, plus
        # the rigid mount around the root of the dorsal rail.
        var parent := skeleton.get_bone_parent(i)
        while parent>=0 and not links.has(parent):
            parent = skeleton.get_bone_parent(parent)
        if links.has(parent):
            pb.add_collision_exception_with(links[parent])
        if pb==rail:
            pb.add_collision_exception_with(hull)
    follower = HydraulicFollower.new()
    follower.name = "HydraulicFollower"
    follower.legs = legs
    follower.active = false
    skeleton.add_child(follower)

func box(pb: PhysicalBone3D,size: Vector3,offset: Vector3) -> CollisionShape3D:
    var shape := BoxShape3D.new()
    shape.size = size
    shape.margin = .005
    var shell := CollisionShape3D.new()
    shell.shape = shape
    shell.position = offset
    pb.add_child(shell)
    return shell

func segment(i: int,axis: Vector3,radius: float,kg: float,cone: float) -> void:
    var pb := link(i,axis*.5,kg,cone)
    var capsule := CapsuleShape3D.new()
    capsule.radius = radius
    capsule.height = axis.length()+radius*2.15
    var shell := CollisionShape3D.new()
    shell.shape = capsule
    # Account for the bowed shin armour above the straight hinge line.
    if skeleton.get_bone_name(i).begins_with("Tibia"):
        shell.position = Vector3.UP.slide(axis.normalized()).normalized()*.062
    shell.basis = Basis(Quaternion(Vector3.UP,axis.normalized()))
    pb.add_child(shell)

func link(i: int,offset: Vector3,kg: float,cone: float) -> PhysicalBone3D:
    var pb := PhysicalBone3D.new()
    pb.name = "Body_"+skeleton.get_bone_name(i)
    pb.bone_name = skeleton.get_bone_name(i)
    pb.mass = kg
    total_mass += kg
    pb.collision_layer = FALLEN
    pb.collision_mask = WORLD | FALLEN
    pb.linear_damp = .82
    pb.angular_damp = 3.2
    pb.friction = .94
    pb.bounce = .015
    pb.body_offset = Transform3D(Basis.IDENTITY,offset)
    if cone>0.0:
        pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
        pb.set("joint_constraints/swing_span",cone)
        pb.set("joint_constraints/twist_span",cone*.53)
    sim.add_child(pb)
    links[i] = pb
    return pb

func busy() -> bool:
    return down or recovery_left>0.0

func center_of_mass() -> Vector3:
    return links[core].global_position

# Query the actual fall shells before the kinematic pod would cross a
# surface. An already overlapping shape is omitted by cast_motion.
func will_hit(motion: Vector3) -> bool:
    var space := actor.get_world_3d().direct_space_state
    for i in links:
        var pb: PhysicalBone3D = links[i]
        var frame := skeleton.global_transform*skeleton.get_bone_global_pose(i)*pb.body_offset
        for shell: CollisionShape3D in pb.get_children():
            if shell.disabled:
                continue
            sweep.shape = shell.shape
            sweep.transform = frame*shell.transform
            sweep.motion = Vector3.ZERO
            if not space.intersect_shape(sweep,1).is_empty():
                return true
            # The long recoil assembly needs an extra tick of lead for
            # rotation at the far end of the magazine.
            sweep.motion = motion*(2.5 if i==actor.elevation_index else 1.9)
            if not motion.is_zero_approx() and space.cast_motion(sweep)[0]<1.0:
                return true
    return false

func cut_power(momentum: Vector3,spin: Vector3) -> void:
    if busy():
        return
    down = true
    stage = Stage.TUMBLE
    quiet = 0.0
    elapsed = 0.0
    foot_contacts = 0
    kick_count = 0
    plants.clear()
    last_speed.clear()
    actor.hull.disabled = true
    sim.active = true
    follower.active = true
    sim.physical_bones_start_simulation()
    for i in links:
        var pb: PhysicalBone3D = links[i]
        PhysicsServer3D.body_set_enable_continuous_collision_detection(pb.get_rid(),true)
        PhysicsServer3D.body_set_max_contacts_reported(pb.get_rid(),6)
        pb.linear_velocity = momentum+spin.cross(pb.global_position-center_of_mass())
        pb.angular_velocity = spin
        last_speed[i] = pb.linear_velocity

func _floor(point: Vector3,above: float,below: float) -> Dictionary:
    var ray := PhysicsRayQueryParameters3D.create(point+up*above,point-up*below,WORLD)
    var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
    return hit if not hit.is_empty() and hit.normal.dot(up)>.64 else {}

func _heading() -> Basis:
    var front: Vector3 = -links[core].global_basis.z.slide(up)
    if front.length_squared()<.001:
        front = -actor.global_basis.z.slide(up)
    if front.length_squared()<.001:
        front = Vector3.FORWARD
    return Basis.looking_at(front.normalized(),up)

func advance(dt: float) -> void:
    elapsed += dt
    impact_delay -= dt
    avg_bone_speed = 0.0
    var supported := false
    var support_normal := Vector3.ZERO
    for i in links:
        var pb: PhysicalBone3D = links[i]
        avg_bone_speed += pb.linear_velocity.length()
        var state := PhysicsServer3D.body_get_direct_state(pb.get_rid())
        if state and state.get_contact_count()>0:
            var delta_v := pb.linear_velocity.distance_to(last_speed[i])
            if impact_delay<=0.0 and delta_v>1.8:
                impact_delay = .14
                actor.get_node("MechanicalAudio").strike("armor",pb.global_position,
                    lerpf(-17.0,-5.0,smoothstep(1.8,12.0,delta_v)),.83+minf(delta_v*.02,.28))
            for j in state.get_contact_count():
                var other := state.get_contact_collider_object(j)
                if other is PhysicalBone3D:
                    continue
                if state.get_contact_local_normal(j).dot(up)>.45:
                    supported = true
                    support_normal += state.get_contact_local_normal(j)
        last_speed[i] = pb.linear_velocity
    avg_bone_speed /= links.size()
    var hull: PhysicalBone3D = links[core]
    if stage==Stage.TUMBLE:
        # The impact dampers unload a trapped knee once the first contact
        # closes. Only oppose velocity into a measured ground normal.
        if supported:
            var n := support_normal.normalized()
            var compression := -hull.linear_velocity.dot(n)-3.5
            if compression>0.0:
                for link_body: PhysicalBone3D in links.values():
                    var inward := -link_body.linear_velocity.dot(n)
                    if inward>0.0:
                        var absorbed := minf(inward,compression)*minf(1.0,dt*48.0)
                        link_body.apply_central_impulse(n*absorbed*link_body.mass)
        quiet = quiet+dt if supported and avg_bone_speed<settle_speed else 0.0
        if quiet<settle_time:
            return
        heading = _heading()
        lift_side = 1.0 if hull.global_basis.x.dot(up)>=0.0 else -1.0
        stage = Stage.BRACE
        elapsed = 0.0
    if not supported:
        if avg_bone_speed>2.0:
            stage = Stage.TUMBLE
            quiet = 0.0
        return
    _stand(dt,hull)

func _stand(dt: float,hull: PhysicalBone3D) -> void:
    var center := hull.global_position
    var alignment := hull.global_basis.y.dot(up)
    var ground := _floor(center,.15,3.0)
    if ground.is_empty():
        return
    var rise: float = (center-ground.position).dot(up)
    foot_contacts = 0
    var supports: Array[PhysicalBone3D] = []
    var forces := Vector3.ZERO
    for leg in follower.legs.limbs:
        var pad: PhysicalBone3D = links[leg.toe]
        var foot := pad.global_position
        if alignment>.64:
            # Lift the knees to free a folded shin before pushing the pads down.
            var shin: PhysicalBone3D = links[leg.lower]
            var knee := shin.global_transform*shin.joint_offset.origin
            var delta := (center+heading*Vector3(leg.c.x,.28,leg.c.z)-knee).limit_length(.7)
            var thrust := (delta*7.0-shin.linear_velocity)*shin.mass*dt*9.0
            shin.apply_impulse(thrust,knee-shin.global_position)
            forces -= thrust
            var thigh: PhysicalBone3D = links[leg.upper]
            var shaft := knee.direction_to(foot)
            var aim := heading*Vector3(leg.home.x-leg.c.x,-1.18,leg.home.z-leg.c.z).normalized()
            var bend := shaft.cross(aim)
            var joint := (bend*32.0-(shin.angular_velocity-thigh.angular_velocity)*3.2)*dt*110.0
            PhysicsServer3D.body_apply_torque_impulse(shin.get_rid(),joint)
            PhysicsServer3D.body_apply_torque_impulse(thigh.get_rid(),-joint)
        var reach: Vector3 = leg.home
        reach.x *= .90 if alignment>.65 else .74
        var goal := center+heading*reach
        # While inverted the body's left and right are reversed. Open the
        # low side first and let the upper pair fold over with the hull.
        if alignment<0.0:
            goal -= heading.x*reach.x*2.0
        var floor_hit := _floor(goal,.72,3.6)
        var pad_extent := (pad.global_basis.transposed()*up).abs().dot(Vector3(.23,.165,.23))
        var near := _floor(foot,.08,pad_extent+.021)
        if not near.is_empty():
            supports.append(pad)
            foot_contacts += 1
            if not plants.has(leg.toe):
                plants[leg.toe] = near.position
        else:
            plants.erase(leg.toe)
        if floor_hit.is_empty():
            continue
        var target: Vector3 = floor_hit.position+up*.115
        if plants.has(leg.toe) and foot.distance_to(plants[leg.toe])<.32:
            target = plants[leg.toe]+up*.12
        # Opposed impulses model extension against the hip. No root motion
        # is injected while the foot is looking for a place to brace.
        var speed := (target-foot).limit_length(.8)*6.0
        var impulse := (speed-pad.linear_velocity).limit_length(5.0)*pad.mass*dt*32.0
        pad.apply_central_impulse(impulse)
        forces -= impulse
    hull.apply_central_impulse(forces)
    if stage==Stage.BRACE and elapsed>=.075 and foot_contacts>=2:
        stage = Stage.PUSH
        elapsed = 0.0
        kick_count += 1
        actor.get_node("MechanicalAudio").strike("kick",center,-7.0)
        for i in 2:
            var pad := supports[i]
            var point: Vector3 = _floor(pad.global_position,.1,.48).get("position",pad.global_position)
            actor.get_node("TraversalFX").clamp_burst(point,up)
    if stage!=Stage.PUSH:
        return
    # Compress the two loaded hydraulic struts. Apply a roll couple only
    # while the stroke has a ray-confirmed foothold and actual Jolt support.
    if foot_contacts>0 and alignment<.9:
        var axis := hull.global_basis.y.cross(up)
        if alignment<-.95:
            axis = heading.z*lift_side
        axis = axis.normalized()
        var angle := acos(clampf(alignment,-1,1))
        var speed := minf(9.5,angle*11.0)
        var demand := (axis*speed-hull.angular_velocity.slide(up)).limit_length(6.0)
        var impulse := demand*dt*81000.0
        var strength := minf(1.0,elapsed/.045+.25)
        var count := mini(foot_contacts,2)
        for i in count:
            var pad := supports[i]
            pad.apply_central_impulse(-up*pad.mass*dt*55.0*strength)
        PhysicsServer3D.body_apply_torque_impulse(hull.get_rid(),impulse*strength)
    if alignment>.80 and elapsed>=.09 and rise<2.1:
        var frame := Transform3D(_heading(),ground.position)
        frame.origin -= frame.basis.z*.086
        for offset in [0.0,.13,.26]:
            var candidate := frame.translated(up*offset)
            if follower.legs.survey(candidate,false)==4:
                actor._recover(candidate)
                return

func restart(frame: Transform3D) -> void:
    # Rebase the virtual support plane while preserving every link's world
    # pose. Only then transfer authority from the simulator to the IK solver.
    var world_pose := {}
    for i in links:
        var pb: PhysicalBone3D = links[i]
        world_pose[i] = pb.global_transform*pb.body_offset.affine_inverse()
    sim.physical_bones_stop_simulation()
    follower.active = false
    sim.active = false
    actor.global_transform = frame
    cached_pose.clear()
    skeleton.reset_bone_poses()
    for i in links:
        skeleton.set_bone_global_pose(i,skeleton.global_transform.affine_inverse()*world_pose[i])
        cached_pose[i] = skeleton.get_bone_pose(i).orthonormalized()
    for leg in follower.legs.limbs:
        follower.legs.align_piston(leg)
        pad_start[leg.toe] = skeleton.get_bone_global_pose(leg.toe)
    down = false
    recovery_left = blend_time
    stage = Stage.BLEND

func _pad_path(start: Transform3D,finish: Transform3D,t: float) -> Transform3D:
    # Turn the pad sole down before crossing the riser. Sample the whole
    # footprint so the leading edge clears steps before its centre does.
    var foot := start.interpolate_with(finish,t)
    var arc := sin(PI*t)
    foot.origin.y += arc*.22
    var y := -INF
    for v in [Vector3.ZERO,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
        var at: Vector3 = skeleton.to_global(foot.origin)+v*.19
        var hit := _floor(at,1.1,1.4)
        if not hit.is_empty():
            y = maxf(y,skeleton.to_local(hit.position).y)
    var normal := foot.basis.y
    var edge := sqrt(maxf(0.0,1.0-normal.y*normal.y))*.20
    var gap := edge+maxf(.17*normal.y,-.087*normal.y)
    foot.origin.y = maxf(foot.origin.y,y+gap+.022*arc)
    return foot

func _aim_segment(bone: int,axis: Vector3,start: Vector3,end: Vector3) -> void:
    var basis := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
    var turn := Quaternion(basis*axis.normalized(),start.direction_to(end))
    skeleton.set_bone_global_pose(bone,Transform3D(Basis(turn)*basis,start))

func blend_back(dt: float) -> void:
    recovery_left = maxf(recovery_left-dt,0.0)
    var t := smoothstep(0.0,1.0,1.0-recovery_left/blend_time)
    var targets := {}
    for leg in follower.legs.limbs:
        targets[leg.toe] = skeleton.get_bone_global_pose(leg.toe)
    for i in cached_pose:
        var start: Transform3D = cached_pose[i]
        skeleton.set_bone_pose(i,start.interpolate_with(skeleton.get_bone_pose(i),t))
    # Fold the skid tips clear of a ledge during the handoff.
    var skid := skeleton.get_bone_pose(keel)
    skid.basis *= Basis(Vector3.RIGHT,.065*sin(PI*t))
    skeleton.set_bone_pose(keel,skid)
    for leg in follower.legs.limbs:
        var foot := _pad_path(pad_start[leg.toe],targets[leg.toe],t)
        var a := skeleton.get_bone_global_pose(leg.upper).origin
        var b := skeleton.get_bone_global_pose(leg.lower).origin
        var axis := a.direction_to(foot.origin)
        var u: float = leg.b.distance_to(leg.c)
        var v: float = leg.c.distance_to(leg.d)
        var span := clampf(a.distance_to(foot.origin),absf(u-v)+.0001,u+v-.0001)
        var along := (span*span+u*u-v*v)/(2.0*span)
        var pole := (b-a).slide(axis).normalized()
        var bend := sqrt(maxf(0.0,u*u-along*along))
        var knee := a+axis*along+pole*bend
        if knee.y<.24:
            pole = pole.lerp(Vector3.UP.slide(axis).normalized(),smoothstep(.24,-.05,knee.y)).normalized()
            knee = a+axis*along+pole*bend
        foot.origin = a+axis*span
        _aim_segment(leg.upper,leg.c-leg.b,a,knee)
        _aim_segment(leg.lower,leg.d-leg.c,knee,foot.origin)
        skeleton.set_bone_global_pose(leg.toe,foot)
        follower.legs.align_piston(leg)
    if recovery_left<=0.0:
        cached_pose.clear()
        pad_start.clear()
        actor.hull.disabled = false
        stage = Stage.POWERED
