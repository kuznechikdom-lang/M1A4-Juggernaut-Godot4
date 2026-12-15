extends Node
## Jointed rigid bodies run only during a power cut. IK owns the same rig at all other times.
const RECOVERY := 0.94
var actor: CharacterBody3D
var skeleton: Skeleton3D
var sim: PhysicalBoneSimulator3D
var links: Dictionary = {}
var cached_pose: Dictionary = {}
var down := false
var recovery_left := 0.0
var core: int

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
    var shell := BoxShape3D.new()
    shell.size = Vector3(1.13, .94, 2.17)
    link(core,shell,Vector3.ZERO,Basis.IDENTITY,6100.0,0.0)
    for l in legs.limbs:
        segment(l.hip, l.b-l.a, .106, 175.0, 29.0)
        segment(l.upper, l.c-l.b, .12, 405.0, 58.0)
        segment(l.lower, l.d-l.c, .085, 303.0, 68.0)
        var pad := BoxShape3D.new()
        pad.size = Vector3(.31,.15,.33)
        link(l.toe,pad,Vector3.DOWN*.095,Basis.IDENTITY,92.0,38.0)
    var keel := BoxShape3D.new()
    keel.size = Vector3(.83,.145,1.58)
    link(skeleton.find_bone("Rear_Stabilizers"),keel,Vector3(0,-.045,-.68),Basis.IDENTITY,180.0,15.0)
    follower = HydraulicFollower.new()
    follower.name = "HydraulicFollower"
    follower.legs = legs
    follower.active = false
    skeleton.add_child(follower)

func segment(i: int, axis: Vector3, radius: float, kg: float, cone: float) -> void:
    var shape := CapsuleShape3D.new()
    shape.radius = radius
    shape.height = maxf(radius*2.0,axis.length()*.99)
    link(i,shape,axis*.5,Basis(Quaternion(Vector3.UP,axis.normalized())),kg,cone)

func link(i: int, shape: Shape3D, offset: Vector3, orientation: Basis, kg: float, cone: float) -> void:
    var pb := PhysicalBone3D.new()
    pb.name = "Body_" + skeleton.get_bone_name(i)
    pb.bone_name = skeleton.get_bone_name(i)
    pb.mass = kg
    pb.collision_layer = 4
    pb.collision_mask = 1
    pb.linear_damp = .64
    pb.angular_damp = 2.6
    pb.friction = .91
    pb.bounce = .045
    pb.body_offset = Transform3D(Basis.IDENTITY,offset)
    if cone>0.0:
        pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
        pb.set("joint_constraints/swing_span",cone)
        pb.set("joint_constraints/twist_span",cone*.53)
    var hit := CollisionShape3D.new()
    hit.name = "Shell"
    hit.shape = shape
    hit.basis = orientation
    pb.add_child(hit)
    sim.add_child(pb)
    links[i] = pb

func busy() -> bool:
    return down or recovery_left>0.0

func center_of_mass() -> Vector3:
    return links[core].global_position

func cut_power(momentum: Vector3) -> void:
    if busy():
        return
    down = true
    actor.get_node("ChassisCollider").set_deferred("disabled",true)
    sim.active = true
    follower.active = true
    sim.physical_bones_start_simulation()
    for i in links:
        var pb: PhysicalBone3D = links[i]
        pb.linear_velocity = momentum
        pb.angular_velocity = Vector3.ZERO

func restart() -> void:
    if not down:
        return
    var world_pose := {}
    for i in links:
        var pb: PhysicalBone3D = links[i]
        world_pose[i] = pb.global_transform * pb.body_offset.affine_inverse()
    var pos := center_of_mass()
    var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*2.0,pos+Vector3.DOWN*10,1)
    var surface := actor.get_world_3d().direct_space_state.intersect_ray(ray)
    sim.physical_bones_stop_simulation()
    follower.active = false
    sim.active = false
    if not surface.is_empty():
        actor.global_position = surface.position + Vector3.UP*.004
    actor.get_node("ChassisCollider").set_deferred("disabled",false)
    cached_pose.clear()
    skeleton.reset_bone_poses()
    for i in links:
        var parent := skeleton.get_bone_parent(i)
        var source: Transform3D = world_pose.get(parent,skeleton.global_transform)
        var local: Transform3D = source.affine_inverse()*world_pose[i]
        if i!=core:
            local.origin = skeleton.get_bone_rest(i).origin
        cached_pose[i] = local.orthonormalized()
        skeleton.set_bone_pose(i,cached_pose[i])
    down = false
    recovery_left = RECOVERY

func blend_back(dt: float) -> void:
    recovery_left = maxf(recovery_left-dt,0.0)
    var t := 1.0-recovery_left/RECOVERY
    t = t*t*(3.0-2.0*t)
    for i in cached_pose:
        var start: Transform3D = cached_pose[i]
        skeleton.set_bone_pose(i,start.interpolate_with(skeleton.get_bone_pose(i),t))
    for l in follower.legs.limbs:
        follower.legs.align_piston(l)
    if recovery_left<=0.0:
        cached_pose.clear()

