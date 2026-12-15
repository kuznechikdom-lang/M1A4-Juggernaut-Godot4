extends Node3D
## Planted targets live in world space. Only the analytical solver uses skeleton space.
@export_range(0.20, 1.5, 0.01, "suffix:m") var step_distance := 0.62
@export_range(0.08, 0.65, 0.01, "suffix:m") var step_height := 0.46
@export_range(1.6,3.2,0.01,"suffix:m") var max_leg_reach := 2.85
@export_range(0.03,0.28,0.01,"suffix:m") var step_clearance := 0.14

## Controls the speed response of the swing clock, never the planted feet.
@export_range(0.025,0.3,0.005,"suffix:s") var step_smoothness := 0.095
@export_range(0.1,0.17,0.001,"suffix:m") var leg_clearance_radius := 0.146

const IDS := ["FL", "FR", "BL", "BR"]
const PAIRS := [[0, 3], [1, 2]]
const PAD := 0.17
const MIN_DOT := 0.7431448 # cos(42 degrees)

class Leg:
    var foot: Marker3D
    var pole: Marker3D
    var ray: RayCast3D
    var hip: int
    var upper: int
    var lower: int
    var toe: int
    var barrel: int
    var rod: int
    var top_pin: int
    var end_pin: int
    var a: Vector3
    var b: Vector3
    var c: Vector3
    var d: Vector3
    var axis: Vector3
    var ground: Transform3D
    var source: Transform3D
    var destination: Transform3D
    var landing: Transform3D
    var home: Vector3
    var lift := 0.0
    var request: Transform3D
    var swinging := false
    var peak_shift := Vector3.ZERO
    var arc := 0.0
    var lift_axis := Vector3.UP
    var reachable := false
    var grounded := false
    var supported := false
    var contact: Transform3D
    var droop := 0.0
    var tucked := false
    var links: Array[AnimatableBody3D] = []

@onready var body := get_parent() as CharacterBody3D
@onready var skeleton: Skeleton3D = $"../XM2/Rig_Juggernaut/Skeleton3D"
var limbs: Array[Leg] = []
var cog: int
var active_pair := -1
var next_pair := 0
var phase := 0.0
var step_duration := 0.22
var cadence := 0.0
var up := Vector3.UP
var was_airborne := false
var stride_blend := 0.0

func _ready() -> void:
    space = get_world_3d().direct_space_state
    sphere.radius = leg_clearance_radius
    up = body.global_basis.y
    ray.collision_mask = OBSTACLES
    ray.hit_from_inside = true
    query.collision_mask = OBSTACLES
    skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
    cog = skeleton.find_bone("COG_Chassis")
    skeleton.reset_bone_poses()
    for id in IDS:
        var l := Leg.new()
        l.foot = get_node("FootTarget_" + id)
        l.pole = get_node("Pole_" + id)
        l.ray = get_node("Probe_" + id)
        l.foot.top_level = true
        l.pole.top_level = true
        l.ray.top_level = true
        for segment in ["Femur_", "Tibia_", "Foot_"]:
            var link := get_node("../LimbCollision/"+segment+id+"/Body") as AnimatableBody3D
            # A physics-synced body restores its previous world pose until the
            # next tick. Inheriting the moving attachment would compound offsets.
            link.top_level = true
            l.links.append(link)
        l.hip = skeleton.find_bone("Coxa_" + id)
        l.upper = skeleton.find_bone("Femur_" + id)
        l.lower = skeleton.find_bone("Tibia_" + id)
        l.toe = skeleton.find_bone("Foot_" + id)
        l.barrel = skeleton.find_bone("Piston_Upper_" + id)
        l.rod = skeleton.find_bone("Piston_Lower_" + id)
        l.top_pin = skeleton.find_bone("Anchor_Upper_" + id)
        l.end_pin = skeleton.find_bone("Anchor_Lower_" + id)
        l.a = rest(l.hip)
        l.b = rest(l.upper)
        l.c = rest(l.lower)
        l.d = rest(l.toe)
        l.axis = (rest(l.end_pin) - rest(l.top_pin)).normalized()
        l.home = Vector3(l.d.x, 0.0, l.d.z)
        limbs.append(l)
    reset_contacts()

# Layer 1 is the arena (including default rigid bodies), 4 is for separate
# dynamic props. Neither queries nor the powered colliders see layers 2/3.
const OBSTACLES := 1 | (1 << 3)
const WALL_PAD := 0.229
const SKIN := 0.006
var wall_blocked := false
var wall_normals: Array[Vector3] = []
var powered := true
var sphere := SphereShape3D.new()
var query := PhysicsShapeQueryParameters3D.new()
var ray := PhysicsRayQueryParameters3D.new()
var space: PhysicsDirectSpaceState3D

func set_powered(enabled: bool) -> void:
    if powered == enabled:
        return
    powered = enabled
    wall_normals.clear()
    wall_blocked = false
    for l in limbs:
        for link in l.links:
            link.collision_layer = 4 if enabled else 0
            link.collision_mask = OBSTACLES if enabled else 0

func remember_wall(normal: Vector3) -> void:
    var n := normal.slide(up).normalized()
    if n.is_zero_approx():
        return
    for other in wall_normals:
        if other.dot(n) > 0.995:
            return
    wall_blocked = true
    wall_normals.append(n)

func project_velocity(speed: Vector3) -> Vector3:
    for n in wall_normals:
        if speed.dot(n) < 0.0:
            speed = speed.slide(n)
    # Acute corners may reintroduce a component into the first wall.
    for n in wall_normals:
        if speed.dot(n) < -0.001:
            return up*speed.dot(up)
    return speed

func hip_world(l: Leg) -> Vector3:
    return skeleton.to_global(skeleton.get_bone_global_pose(l.hip).origin)

func line_hit(a: Vector3, b: Vector3) -> Dictionary:
    ray.from = a
    ray.to = b
    return space.intersect_ray(ray)

# intersect_shape only tests one pose. Cast the full volume between samples,
# recovering a surface normal at the first unsafe fraction, even on thin walls.
func sweep(a: Vector3, b: Vector3) -> Dictionary:
    var travel := b-a
    if travel.length_squared() < 0.000001:
        return {}
    var center := line_hit(a,b)
    query.shape = sphere
    query.transform = Transform3D(Basis.IDENTITY,a)
    query.motion = travel
    var fractions := space.cast_motion(query)
    query.motion = Vector3.ZERO
    var probe := b
    if fractions[0] < 1.0:
        probe = a + travel*fractions[1] + travel.normalized()*SKIN
    query.transform.origin = probe
    if not space.intersect_shape(query,1).is_empty():
        var info := space.get_rest_info(query)
        if not info.is_empty() and travel.dot(info.normal)<0.0:
            return info
    if not center.is_empty():
        center["point"] = center.position
        return center
    if fractions[0] < 1.0:
        var n := -travel.normalized()
        return {"point":a+travel*fractions[0]-n*sphere.radius,"normal":n}
    return {}

# Only a tread within step height may bypass lateral blocking.
func _passable(p: Vector3,n: Vector3) -> bool:
    var height := (p-body.global_position).dot(up)
    var limit := float(body.max_step_up)
    if height > limit:
        return false
    var inside := p - n.slide(up).normalized()*.085
    var top := line_hit(inside + up*(limit+.015-height),inside-up*.06)
    return not top.is_empty() and top.normal.dot(up)>=MIN_DOT

func check_clearance(speed: Vector3,yaw_rate: float,dt: float) -> float:
    space = get_world_3d().direct_space_state
    up = body.global_basis.y
    wall_normals.clear()
    wall_blocked = false
    if not powered or (speed.is_zero_approx() and is_zero_approx(yaw_rate)):
        return yaw_rate
    var turn := Basis(up,yaw_rate*dt)
    var allow_turn := true
    for l in limbs:
        var a := hip_world(l)
        var radial := body.global_basis*l.home
        var twist := turn*radial-radial
        var outer := body.global_position + radial + twist + speed*dt + radial.normalized()*.08
        for height: float in [.51,l.c.y,1.94]:
            var result := sweep(a,outer + up*height)
            if result.is_empty() or absf(result.normal.dot(up))>=MIN_DOT:
                continue
            var n: Vector3 = result.normal
            if n.dot(outer-a)>=0.0 or _passable(result.point,n):
                continue
            remember_wall(n)
            if twist.dot(n)<-.0001:
                allow_turn = false
        # Test the actual compound shapes before translating the chassis.
        for link in l.links:
            var bone := (link.get_parent() as BoneAttachment3D).get_bone_idx()
            var xf := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
            for cap: CollisionShape3D in link.get_children():
                query.shape = cap.shape
                query.transform = xf*cap.transform
                var offset := query.transform.origin - body.global_position
                var spin := turn*offset-offset
                var motion := speed*dt + spin
                if motion.length_squared()<.0000001:
                    continue
                query.motion = motion+motion.normalized()*SKIN
                var cast := space.cast_motion(query)
                query.transform.origin += query.motion*cast[1]
                query.motion = Vector3.ZERO
                if cast[0]>=1.0:
                    continue
                query.transform.origin += motion.normalized()*SKIN
                var hit := space.get_rest_info(query)
                if hit.is_empty() or absf(hit.normal.dot(up))>=MIN_DOT or motion.dot(hit.normal)>=0.0:
                    continue
                if _passable(hit.point,hit.normal):
                    continue
                remember_wall(hit.normal)
                if spin.dot(hit.normal)<-.0001:
                    allow_turn = false
    return yaw_rate if allow_turn else 0.0

func rest(i: int) -> Vector3:
    return skeleton.get_bone_global_rest(i).origin

func contact_normals(reference: Vector3) -> Vector3:
    var sum := Vector3.ZERO
    for l in limbs:
        if l.grounded and l.ground.basis.y.dot(reference)>=MIN_DOT and l.ground.basis.y.dot(body.global_basis.y)>=MIN_DOT:
            sum += l.ground.basis.y
    return sum

func _pad_basis(n: Vector3) -> Basis:
    var align := Basis(Quaternion(up,n.normalized()))
    return (align*body.global_basis).orthonormalized()

# Test the four footprints independently of a predicted stride. Only feet
# with a physical hit in reach can carry load. Also used for candidate grabs.
var grounded_legs := 0
var support_height := 0.0
var support_axis := Vector3.UP
var stance := 0.5

func _reach(l: Leg) -> float:
    return minf(max_leg_reach,(l.b-l.a).length()+(l.c-l.b).length()+(l.d-l.c).length()-.024)

func survey(frame: Transform3D, commit: bool = true) -> int:
    var normal := frame.basis.y
    var count := 0
    var total := 0.0
    var normals := Vector3.ZERO
    for l in limbs:
        if commit:
            l.supported = false
        var hip := frame*(l.a+Vector3.UP*float(body.spring.y))
        var anchor := frame*(l.home*(1.0-.12*stride_blend))
        l.ray.global_basis = frame.basis
        l.ray.global_position = anchor + normal*1.48
        l.ray.target_position = Vector3(0,-3.35,0)
        l.ray.force_raycast_update()
        if not l.ray.is_colliding():
            continue
        var n := l.ray.get_collision_normal().normalized()
        var p := l.ray.get_collision_point()
        var h := (p-frame.origin).dot(normal)
        if n.dot(normal)<MIN_DOT or h>1.18 or h < -1.35:
            continue
        var ankle := p+n*PAD
        if ankle.distance_to(hip)>_reach(l):
            continue
        count += 1
        total += h
        normals += n
        if commit:
            l.supported = true
            l.contact = Transform3D((Basis(Quaternion(normal,n))*frame.basis).orthonormalized(),ankle)
    if commit:
        grounded_legs = count
        support_height = total/maxi(1,count)
        support_axis = normals.normalized() if count else normal
    return count

# Shorten a planned stride at the rim, but never invent a ground position.
func sample_ground(l: Leg, point: Vector3) -> Transform3D:
    var a := hip_world(l)
    var base := body.global_position
    var start := a - up*(a-base).dot(up)
    var span := (point-start).slide(up)
    var inward := -span.normalized()
    var reach := _reach(l)
    l.reachable = false
    for f: float in [1.0,.91,.8,.69,.58,.47,.36,.25]:
        var probe := start + span*f
        # Leave the live contact ray on the current footprint.
        var floor_hit := line_hit(probe+up*1.72,probe-up*1.73)
        if floor_hit.is_empty() or floor_hit.normal.dot(up)<MIN_DOT:
            continue
        var n: Vector3 = floor_hit.normal
        var p: Vector3 = floor_hit.position
        var elevation := (p-base).dot(up)
        if elevation < -1.35 or elevation>1.16:
            continue
        var ankle := p+n*PAD
        if ankle.distance_to(a)>reach or ankle.distance_to(a)<.99:
            continue
        var inner := probe+inward*.25
        var rim := line_hit(inner+up*1.66,inner-up*1.0)
        if not rim.is_empty() and (Vector3(rim.position)-p).dot(n)>.16:
            continue
        var block := sweep(a,ankle)
        if not block.is_empty():
            var bn: Vector3 = block.normal
            if bn.dot(up)<.48 and (ankle-Vector3(block.point)).dot(bn)<WALL_PAD:
                continue
            if bn.dot(up)>.48 and (Vector3(block.point)-ankle).dot(up)>.05:
                continue
        l.reachable = true
        return Transform3D(_pad_basis(n),ankle)
    if l.supported:
        l.reachable = true
        return l.contact
    return _hanging(l)

func _hanging(l: Leg) -> Transform3D:
    # Let an unloaded ankle settle below the tread and swing toward world
    # gravity, even when the mech is sideways. The link solver limits reach.
    var curl := body.to_global(l.home*.78+Vector3.UP*.29)
    var down := Vector3.DOWN * .83 - up*.28
    var ankle := curl + down*l.droop
    var hip := hip_world(l)
    ankle = hip + (ankle-hip).limit_length(_reach(l)-.06)
    return Transform3D(body.global_basis,ankle)

func reset_contacts() -> void:
    space = get_world_3d().direct_space_state
    up = body.global_basis.y.normalized()
    active_pair = -1
    was_airborne = false
    cadence = 0.0
    stride_blend = 0.0
    survey(body.global_transform)
    for l in limbs:
        l.droop = 0.0
        l.landing = l.contact if l.supported else _hanging(l)
        l.reachable = l.supported
        l.grounded = l.supported
        l.ground = l.landing
        l.destination = l.ground
        l.source = l.ground
        l.request = l.ground
        l.tucked = not l.reachable
        l.foot.global_transform = l.ground
        l.swinging = false
        l.lift = 0.0

func _guard(a: Vector3,b: Vector3) -> Vector3:
    var hit := sweep(a,b)
    if hit.is_empty():
        return b
    var n: Vector3 = hit.normal
    if n.is_zero_approx():
        return a
    var point: Vector3 = hit.point
    var face := n.dot(up)
    var gap := (b-point).dot(n)
    if face>.55:
        if gap<leg_clearance_radius:
            return b+n*(leg_clearance_radius+SKIN-gap)
        return b
    var safe := point+n*WALL_PAD
    if face<-.55:
        return safe
    return safe + up*(b-safe).dot(up)

func _arc_clearance(a: Vector3,b: Vector3,height: float) -> float:
    # Sample the swept pad ahead of the lift. The required height is
    # divided by the arc weight at the strip, not just measured at centre.
    var distance := a.distance_to(b)
    var samples := clampi(ceili(distance/.12),5,24)
    var result := height
    for i in range(1,samples):
        var f := float(i)/samples
        var mid := a.lerp(b,f)
        var hit := line_hit(mid+up*1.04,mid-up*.32)
        if hit.is_empty() or hit.normal.dot(up)<MIN_DOT:
            continue
        var rise := (Vector3(hit.position)-mid).dot(up)+PAD
        if rise>.012:
            result = maxf(result,(rise+step_clearance)/maxf(.42,4.0*f*(1.0-f)))
    return minf(.88,result)

func _start_step(l: Leg, height: float) -> void:
    l.source = l.foot.global_transform.orthonormalized()
    l.destination = l.landing
    l.tucked = not l.reachable
    var hip := hip_world(l)
    l.grounded = false
    l.lift_axis = up
    l.arc = height + minf(.32,absf((l.destination.origin-l.source.origin).dot(up))*.42)
    l.arc = _arc_clearance(l.source.origin,l.destination.origin,l.arc)
    var peak := (l.source.origin+l.destination.origin)*.5 + up*l.arc
    l.peak_shift = _guard(hip,peak)-peak
    l.swinging = true

func update_contacts(dt: float,planar: Vector3,yaw_rate: float,ratio: float,airborne: bool) -> void:
    space = get_world_3d().direct_space_state
    up = body.global_basis.y.normalized()
    stance = ratio
    var effort := maxf(planar.length(),absf(yaw_rate)*2.3)
    var response := 1.0-exp(-dt/maxf(.025,step_smoothness))
    cadence = lerpf(cadence,clampf(effort/6.25,0.0,1.0),response)
    stride_blend = lerpf(stride_blend,clampf(effort/2.5,0.0,1.0),response)
    var duration := lerpf(.24,.16,smoothstep(0.0,1.0,cadence))
    var lead := duration * 1.26
    var anticipation := Basis(up,yaw_rate*lead)
    var scores := [0.0,0.0]
    var scale_home := 1.0-stride_blend*lerpf(.08,.14,cadence)
    # Once on the ground the footprint is independent of ride height.
    # A stance adjustment changes the joint angles, never the pad position.
    for i in limbs.size():
        var l := limbs[i]
        var offset := body.global_basis*(l.home*scale_home)
        var predicted := body.global_position+anticipation*offset+planar*lead
        if airborne or not l.supported:
            l.grounded = false
            l.swinging = false
            l.tucked = true
            l.reachable = false
            l.lift = 0.0
            l.droop = lerpf(l.droop, .48 if airborne else 1.0,1.0-exp(-dt*6.5))
            l.request = l.request.interpolate_with(_hanging(l),1.0-exp(-dt*12.0)).orthonormalized()
            l.ground = l.request
            continue
        l.droop = 0.0
        if effort<.04:
            l.landing = l.contact
            l.reachable = true
        else:
            l.landing = sample_ground(l,predicted)
        if l.tucked and not was_airborne:
            # Lost support is regained through a short damped approach,
            # without restarting the other diagonal pair's swing.
            l.ground = l.contact
            l.request = l.request.interpolate_with(l.contact,1.0-exp(-dt*21.0)).orthonormalized()
            if l.request.origin.distance_to(l.contact.origin)>.009:
                continue
            l.tucked = false
            l.request = l.contact
        var group := 0 if i==0 or i==3 else 1
        scores[group] = maxf(scores[group],l.landing.origin.distance_to(l.ground.origin))
    if airborne:
        was_airborne = true
        active_pair = -1
        return
    if was_airborne:
        active_pair = 2
        was_airborne = false
        phase = 0.0
        step_duration = .16
        for l in limbs:
            if l.supported:
                _start_step(l,.025)
    # Reserve two contacts at a rim. A third leg can still step alone.
    if grounded_legs==2 and active_pair!=2:
        active_pair = -1
        for l in limbs:
            if l.supported:
                l.swinging = false
                l.tucked = false
                l.lift = 0.0
                l.ground = l.contact
                l.request = l.contact
        return
    if active_pair == -1:
        var threshold := lerpf(.026,step_distance,stride_blend)
        if scores[next_pair]<=threshold:
            next_pair = 1-next_pair
        if scores[next_pair]>threshold:
            active_pair = next_pair
            phase = 0.0
            step_duration = duration
            var available := grounded_legs-2
            var picks: Array = PAIRS[active_pair].duplicate()
            if available==1:
                var first := limbs[picks[0]]
                var second := limbs[picks[1]]
                if second.ground.origin.distance_to(second.landing.origin)>first.ground.origin.distance_to(first.landing.origin):
                    picks.reverse()
            for i in picks:
                var l := limbs[i]
                if available>0 and l.supported and not l.tucked:
                    _start_step(l,step_height*lerpf(.72,1.32,ratio)+.055*cadence)
                    available -= 1
    if active_pair<0:
        return
    phase = minf(1.0,phase+dt/step_duration)
    var t := smoothstep(0.0,1.0,phase)
    var arc := 4.0*t*(1.0-t)
    for l in limbs:
        if not l.swinging:
            continue
        l.ground = l.source.interpolate_with(l.destination,t).orthonormalized()
        l.lift = l.arc*arc
        l.request = l.ground
        l.request.origin += l.lift_axis*l.lift + l.peak_shift*arc
        if phase>=1.0:
            l.swinging = false
    if phase>=1.0:
        next_pair = 1-active_pair if active_pair!=2 else 0
        active_pair = -1

# Solve entirely in skeleton coordinates. Convert to world only at the
# physics query boundary. No segment changes length to satisfy the target.
func _pose(l: Leg,torso: Transform3D,target: Transform3D,bias: float) -> Array[Transform3D]:
    var root := torso*(l.a-rest(cog))
    var swivel := (l.b-l.a).normalized()
    var socket := (torso.basis*swivel).slerp((target.origin-root).normalized(),.54).normalized()
    var hip := root + socket*(l.b-l.a).length()
    var delta := target.origin-hip
    var axis := delta.normalized()
    var u := (l.c-l.b).length()
    var v := (l.d-l.c).length()
    var distance := clampf(delta.length(),absf(v-u)+.012,u+v-.007)
    var along := (distance*distance+u*u-v*v)/(2.0*distance)
    var bend := sqrt(maxf(0.0,u*u-along*along))
    var pole := Vector3(signf(l.a.x)*lerpf(.84,.15,stance),1.48,signf(l.d.z)*.12)
    var normal := pole.slide(axis).normalized().rotated(axis,bias)
    var knee := hip+axis*along+normal*bend
    var toe := hip+axis*distance
    return [aligned(l.c-l.b,knee-hip,hip),aligned(l.d-l.c,toe-knee,knee),
            Transform3D(target.basis.orthonormalized(),toe),aligned(l.b-l.a,socket,root)]

func _segment_push(a: Vector3,b: Vector3,toe: Vector3) -> Vector3:
    var hit := sweep(skeleton.to_global(a),skeleton.to_global(b))
    if hit.is_empty():
        return Vector3.ZERO
    var n: Vector3 = hit.normal
    if n.is_zero_approx():
        return up*.1
    var penetration := leg_clearance_radius+SKIN-(toe-Vector3(hit.point)).dot(n)
    if n.dot(up)>.55:
        return n*clampf(penetration,0.0,.22)
    return n*clampf(penetration,.025,.22)

func _correction(l: Leg,poses: Array[Transform3D]) -> Vector3:
    var toe := skeleton.to_global(poses[2].origin)
    var push := Vector3.ZERO
    # Coxa to socket, socket to knee, and knee to ankle. A straight radial
    # sweep alone does not detect a shin crossing the far side of a ramp.
    for i in [3,0,1]:
        var shift := _segment_push(poses[i].origin,poses[(i+1)%4].origin,toe)
        if shift.length_squared() > push.length_squared():
            push = shift
    for i in 3:
        var xf := skeleton.global_transform*poses[i]
        for cap: CollisionShape3D in l.links[i].get_children():
            query.shape = cap.shape
            query.transform = xf*cap.transform
            query.motion = Vector3.ZERO
            var pairs := space.collide_shape(query,4)
            for k in range(0,pairs.size(),2):
                var sep := pairs[k+1]-pairs[k]
                if sep.length_squared()<.000001:
                    continue
                var n := sep.normalized()
                if i==2 and n.dot(up)>.65 and sep.length()<.0015:
                    continue
                push += n*maxf(0.0,sep.length()+SKIN-push.dot(n))
    return push

func solve(dt: float) -> void:
    var inv := skeleton.global_transform.affine_inverse()
    var torso := skeleton.get_bone_global_pose(cog)
    for l in limbs:
        var old := l.foot.global_transform.orthonormalized()
        var goal := l.request.orthonormalized()
        var hip := hip_world(l)
        # A fast swing can pass almost directly under the socket. Route
        # it around the outside of the minimum fold radius instead.
        if l.swinging and not l.tucked:
            var lateral := body.global_basis.x*signf(l.a.x)
            var relative := goal.origin-hip
            var longitudinal := relative.dot(body.global_basis.z)
            var minimum := sqrt(maxf(0.0,1.26*1.26-longitudinal*longitudinal))
            var widen := maxf(0.0,minimum-relative.dot(lateral))
            goal.origin += lateral*widen*smoothstep(0.0,.22,l.lift)
        var guarded := goal.origin if l.supported and not l.swinging and not l.tucked else _guard(hip,goal.origin)
        guarded = _guard(old.origin,guarded)
        # Corrections relax continuously, including mid-air and touchdown.
        var max_step := dt * lerpf(8.5,17.0,cadence)
        var target := old.origin.move_toward(guarded,max_step)
        var local := inv*Transform3D(goal.basis,target)
        var poses := _pose(l,torso,local,0.0)
        if powered:
            var best_error := INF
            var best := poses
            for trial in 7:
                var correction := _correction(l,poses)
                var error := correction.length_squared()
                if error<best_error:
                    best = poses
                    best_error = error
                if error<.000001:
                    break
                # Move the support along the separating normal. If an elbow
                # is trapped, try the other side of the bend plane as well.
                target += correction.limit_length(.23)
                local.origin = inv*target
                var bias := 0.0
                if trial>=3:
                    bias = (.23 if trial%2==0 else -.23)*signf(l.home.x)
                poses = _pose(l,torso,local,bias)
            poses = best
        l.foot.global_transform = (skeleton.global_transform*poses[2]).orthonormalized()
        l.grounded = l.supported and not l.swinging and not l.tucked and l.foot.global_position.distance_to(l.ground.origin)<.025
        l.pole.global_position = skeleton.to_global(poses[1].origin+Vector3.UP*.65)
        skeleton.set_bone_global_pose(l.hip,poses[3])
        skeleton.set_bone_global_pose(l.upper,poses[0])
        skeleton.set_bone_global_pose(l.lower,poses[1])
        skeleton.set_bone_global_pose(l.toe,poses[2])
        align_piston(l)
        for link in l.links:
            var bone := (link.get_parent() as BoneAttachment3D).get_bone_idx()
            link.global_transform = skeleton.global_transform*skeleton.get_bone_global_pose(bone)

func aligned(from: Vector3,to: Vector3,origin: Vector3) -> Transform3D:
    return Transform3D(Basis(Quaternion(from.normalized(),to.normalized())),origin)

func aim(i: int, from: Vector3, to: Vector3, origin: Vector3) -> void:
    var q := Quaternion(from.normalized(), to.normalized())
    skeleton.set_bone_global_pose(i, Transform3D(Basis(q), origin))

func align_piston(l: Leg) -> void:
    var start := skeleton.get_bone_global_pose(l.top_pin).origin
    var end := skeleton.get_bone_global_pose(l.end_pin).origin
    aim(l.barrel, l.axis, end-start, start)
    aim(l.rod, -l.axis, start-end, end)

# Fit a support plane to the four contacts without including swing arc height.
# x = pitch, y = support elevation, z = roll. Fit in the local support frame.
func support() -> Vector3:
    var contacts: Array[Vector3] = []
    var center := Vector3.ZERO
    for l in limbs:
        var p := body.to_local(l.ground.origin - l.ground.basis.y * PAD)
        if not l.supported or l.tucked:
            continue
        p.y = clampf(p.y,-.6,.7)
        contacts.append(p)
        center += p
    if contacts.size()<2:
        return Vector3.ZERO
    center /= contacts.size()
    var xx := 0.0
    var zz := 0.0
    var xz := 0.0
    var xy := 0.0
    var zy := 0.0
    for contact in contacts:
        var d := contact-center
        xx += d.x*d.x
        zz += d.z*d.z
        xz += d.x*d.z
        xy += d.x*d.y
        zy += d.z*d.y
    var denom := maxf(xx*zz - xz*xz,0.01)
    var sx := (xy*zz - zy*xz)/denom
    var sz := (zy*xx - xy*xz)/denom
    return Vector3(-atan(sz),clampf(center.y - center.x*sx - center.z*sz,-.32,.34),atan(sx))
