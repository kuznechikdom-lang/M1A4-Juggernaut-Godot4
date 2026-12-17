extends Node3D
## Planted targets live in world space. Only the analytical solver uses skeleton space.
@export_range(0.20, 1.5, 0.01, "suffix:m") var step_distance := 0.62
@export_range(0.08, 0.65, 0.01, "suffix:m") var step_height := 0.46
@export_range(1.6,3.2,0.01,"suffix:m") var max_leg_reach := 2.85
@export_range(0.03,0.28,0.01,"suffix:m") var step_clearance := 0.14

## Controls the speed response of the swing clock, never the planted feet.
@export_range(0.025,0.3,0.005,"suffix:s") var step_smoothness := 0.095
@export_range(0.1,0.17,0.001,"suffix:m") var leg_clearance_radius := 0.146

@export_group("Foot placement")
@export_range(0.1, 0.9, .01) var crawl_threshold := .55
@export_range(15.0, 25.0, .5, "suffix:°") var turn_trigger := 20.0
@export_range(.48, .7, .01) var min_stance_scale := .55
@export_range(.15, .35, .005, "suffix:m") var wall_margin := .245
@export_range(4, 30, .5) var tuck_rate := 13.0

const IDS := ["FL", "FR", "BL", "BR"]
const PAIRS := [[1, 2], [0, 3]]
const CRAWL := [1, 2, 0, 3]
const MIN_REACH := .35
const STEP_REACH := .90
const MAX_REACH := .92
const EMERGENCY_REACH := .88
const YAW_MIN := PI/12.0
const YAW_MAX := 5.0*PI/12.0
const PITCH_MIN := PI/12.0
const PITCH_MAX := 48.0*PI/180.0
const KNEE_MIN := PI/6.0
const KNEE_MAX := 130.0*PI/180.0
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
    var step_progress := 0.0
    var duration := .2
    var turn_error := 0.0
    var span := 0.0
    var pivot_start: Vector3
    var pivot_end: Vector3
    var platform: Node3D
    var platform_local: Transform3D
    var peak_shift := Vector3.ZERO
    var arc := 0.0
    var lift_axis := Vector3.UP
    var reachable := false
    var grounded := false
    var supported := false
    var contact: Transform3D
    var flight_local := Vector3.ZERO
    var tucked := false
    var links: Array[AnimatableBody3D] = []

@onready var landing_sweep: ShapeCast3D = $LandingSweep
@onready var body := get_parent() as CharacterBody3D
@onready var skeleton: Skeleton3D = $"../XM2/Rig_Juggernaut/Skeleton3D"
var limbs: Array[Leg] = []
var cog: int
var active_pair := -1
var next_pair := 0
var phase := 0.0
var cadence := 0.0
var up := Vector3.UP
var crawl_index := 0
var lateral_stance_scale := 1.0
var room := Vector2(5,5)
var crawl := true
var emergency_steps := 0
var commanded := Vector3.ZERO
var turning := false
var exposed := false
var footprint_count := 0
var load_center := Vector3.ZERO
var gait_moment := Vector2.ZERO
var previous_frame: Transform3D
var stride_blend := 0.0

func _ready() -> void:
    space = get_world_3d().direct_space_state
    sphere.radius = leg_clearance_radius
    up = body.global_basis.y
    landing_sweep.top_level = true
    landing_sweep.add_exception(body)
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
        l.ray.add_exception(body)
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
        var fore := l.d.z < 0
        l.span = l.b.distance_to(l.c)+l.c.distance_to(l.d)
        # Park with a folded knee and enough lateral separation to support
        # the pod. Open the longitudinal stance as the first step begins.
        l.home = Vector3(signf(l.a.x)*(1.96 if fore else 1.83),0,l.a.z+signf(l.d.z)*.62)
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

# Probe ahead of both rows of feet so the incoming pair can tuck before
# reaching a doorway. Only steep faces above step height compress the stance.
func measure_width(dt: float, intent: Vector3) -> void:
    up = body.global_basis.y
    space = get_world_3d().direct_space_state
    var ahead := intent.slide(up).limit_length(7.5)*.48
    var next := Vector2(5,5)
    for z: float in [-2.4,-1.25,0.0,1.25,2.4]:
        var station := body.global_position+body.global_basis.z*z
        for lead: Vector3 in [Vector3.ZERO,ahead]:
            var origin := station+lead+up*(float(body.max_step_up)+.09)
            for i in 2:
                var side := body.global_basis.x*(2.0*i-1.0)
                var hit := line_hit(origin,origin+side*2.6)
                if hit.is_empty() or hit.normal.dot(side)>-.48 or absf(hit.normal.dot(up))>.55:
                    continue
                var gap := (Vector3(hit.position)-station).dot(side)
                next[i] = minf(next[i],maxf(.65,gap))
            if ahead.is_zero_approx():
                break
    for i in 2:
        room[i] = move_toward(minf(room[i],2.42),minf(next[i],2.42),dt*(6.4 if next[i]<room[i] else 3.0))
    var scale_goal := clampf((minf(room.x,room.y)-wall_margin)/1.96,min_stance_scale,1.0)
    lateral_stance_scale = lerpf(lateral_stance_scale,scale_goal,1.0-exp(-dt*(15.0 if scale_goal<lateral_stance_scale else 5.0)))

func _side_limit(l: Leg) -> float:
    var gap := room.x if l.a.x<0 else room.y
    return 4.0 if gap>=2.41 else maxf(.77,gap-wall_margin)

func _home(l: Leg,extension: float = stride_blend) -> Vector3:
    var neutral := l.home
    var outer := maxf(0.0,signf(l.a.x)*float(body.drift_load))
    var brace := (.14+outer*.16) if body.is_drifting else 0.0
    neutral.x = signf(l.a.x)*minf(_side_limit(l),absf(l.home.x)*lateral_stance_scale+brace)
    var fore := l.d.z<0.0
    var tuck := 1.0-smoothstep(.55,1.0,lateral_stance_scale)
    var deep := 1.0-smoothstep(1.23,1.52,minf(room.x,room.y))
    neutral.z += signf(l.d.z)*(lerpf(extension*(.60 if fore else .41),.92,tuck)+deep*.18)
    return neutral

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
        var radial := body.global_basis*_home(l)
        var twist := turn*radial-radial
        var outer := body.global_position + radial + twist + speed*dt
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

func _radial(l: Leg,degrees: float,radius: float) -> Vector3:
    var angle := deg_to_rad(degrees)
    return Vector3(l.a.x+signf(l.a.x)*radius*cos(angle),0,l.a.z+signf(l.d.z)*radius*sin(angle))

func rest(i: int) -> Vector3:
    return skeleton.get_bone_global_rest(i).origin

# Transport the controller by the displacement of its loaded contacts.
# Static arena geometry contributes zero and a teleported prop is ignored.
func support_motion() -> Vector3:
    var motion := Vector3.ZERO
    var count := 0
    for l in limbs:
        if not l.grounded or not is_instance_valid(l.platform):
            continue
        var shift := l.platform.to_global(l.platform_local.origin)-l.ground.origin
        if shift.length_squared()<.16:
            motion += shift
            count += 1
    return motion/maxi(count,1)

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
    return minf(max_leg_reach,l.span*MAX_REACH)

func survey(frame: Transform3D, commit: bool = true) -> int:
    var normal := frame.basis.y
    var count := 0
    var total := 0.0
    var normals := Vector3.ZERO
    for l in limbs:
        if commit:
            l.supported = false
        var hip := frame*(l.a+Vector3.UP*float(body.spring.y))
        var neutral := frame*_home(l)
        var probe_height := (hip-frame.origin).dot(normal)+float(body.max_step_up)
        var n := Vector3.ZERO
        var p := Vector3.ZERO
        var h := 0.0
        var ankle := Vector3.ZERO
        l.ray.global_basis = frame.basis
        # A reachable ramp can pass below the outside edge of the survey.
        # Shorten along the hip ray only for an existing tread, never a void.
        for f: float in [1.0,.91,.76,.62]:
            var anchor := neutral.lerp(hip,1.0-f)
            l.ray.global_position = anchor+normal*(probe_height-(anchor-frame.origin).dot(normal))
            for dz: float in [0.0,-.12,.12]:
                l.ray.target_position = Vector3(0,-probe_height-1.37,dz)
                l.ray.force_raycast_update()
                if l.ray.is_colliding() and l.ray.get_collision_normal().dot(normal)>=MIN_DOT:
                    break
            if not l.ray.is_colliding():
                break
            var candidate := l.ray.get_collision_normal().normalized()
            p = l.ray.get_collision_point()
            h = (p-frame.origin).dot(normal)
            if h < -1.35:
                break
            if candidate.dot(normal)<MIN_DOT or h>float(body.max_step_up)+.001:
                continue
            ankle = p+candidate*PAD
            if ankle.distance_to(hip)<=_reach(l):
                n = candidate
                break
        if n.is_zero_approx():
            continue
        count += 1
        total += h
        normals += n
        if commit:
            l.supported = true
            l.contact = Transform3D((Basis(Quaternion(normal,n))*frame.basis).orthonormalized(),ankle)
    if commit:
        footprint_count = count
        support_height = total/maxi(1,count)
        support_axis = normals.normalized() if count else normal
    return count

# A shape cast checks the whole pad. The centre ray rejects glancing
# touches on the side of a ledge and locates the actual contact plane.
func _pad_hit(l: Leg,point: Vector3) -> Dictionary:
    var height := (hip_world(l)-body.global_position).dot(up)+float(body.max_step_up)
    var start := point+up*(height-(point-body.global_position).dot(up))
    landing_sweep.global_transform = Transform3D(body.global_basis,start)
    landing_sweep.target_position = Vector3(0,-height-1.50,0)
    landing_sweep.force_shapecast_update()
    if not landing_sweep.is_colliding():
        return {}
    l.ray.global_transform = Transform3D(body.global_basis,start)
    l.ray.target_position = Vector3(0,-height-1.37,0)
    l.ray.force_raycast_update()
    if not l.ray.is_colliding():
        return {}
    var p := l.ray.get_collision_point()
    var n := l.ray.get_collision_normal().normalized()
    for i in landing_sweep.get_collision_count():
        var q := landing_sweep.get_collision_point(i)
        if absf((q-p).dot(n))<.055 and landing_sweep.get_collision_normal(i).dot(n)>.65:
            return {"position":p,"normal":n}
    return {}

func _at_rim() -> bool:
    if footprint_count<4:
        return true
    # Look beyond the current contacts before lifting a pair. An angled
    # ray can also find a sloped landing beyond a tread.
    for l in limbs:
        var p := l.contact.origin
        var outward := (p-body.global_position).slide(up).normalized()
        var lead: Vector3 = body.planar*.23
        var hit := line_hit(p+up*.62,p+outward*.34+lead-up*1.26)
        if hit.is_empty() or hit.normal.dot(up)<MIN_DOT:
            var beyond := p+outward*.34+lead
            var tread := line_hit(beyond+up*.86,beyond-up*1.14)
            if tread.is_empty() or tread.normal.dot(up)<MIN_DOT:
                return true
    return false

func _sole_clear(p: Vector3,n: Vector3) -> bool:
    for side: Vector3 in [body.global_basis.z,body.global_basis.x]:
        for sign_dir: float in [-1.0,1.0]:
            var rim := p+side.slide(n).normalized()*sign_dir*.21
            var hit := line_hit(rim+n*.42,rim-n*.03)
            if not hit.is_empty() and (Vector3(hit.position)-p).dot(n)>.033:
                return false
    return true

# Shorten a planned stride at the rim, but never invent a ground position.
func sample_ground(l: Leg, point: Vector3, frame: Transform3D) -> Transform3D:
    var a := frame*(l.a+Vector3.UP*float(body.spring.y))
    var base := body.global_position
    var start := a - up*(a-base).dot(up)
    var span := (point-start).slide(up)
    var inward := -span.normalized()
    var reach := _reach(l)
    l.reachable = false
    var side := body.global_basis.x*signf(l.a.x)
    # Forecast from the neutral hip. Current suspension roll belongs to the
    # outgoing support pair and would bias the opposite pair's landing.
    var pivot := frame*l.a
    var forward := -body.global_basis.z
    # Prefer preserving the fore/aft lead over shortening a step toward
    # a strip. A rear landing behind the predicted hip runs out of reach.
    for offset: Vector3 in [Vector3.ZERO,side*.23,-side*.22,forward*.24,-forward*.23,
            side*.42,forward*.42,-forward*.41,-span*.15,-span*.32,-span*.52,-span*.68]:
        var probe := start+span+offset
        var x := (probe-frame.origin).dot(frame.basis.x)*signf(l.a.x)
        if x>_side_limit(l)+.002 or x<.66 or (probe-pivot).dot(frame.basis.z)*signf(l.d.z)<.12:
            continue
        var floor_hit := _pad_hit(l,probe)
        if floor_hit.is_empty() or floor_hit.normal.dot(up)<MIN_DOT:
            continue
        var n: Vector3 = floor_hit.normal
        var p: Vector3 = floor_hit.position
        var elevation := (p-base).dot(up)
        if elevation < -1.35 or elevation>float(body.max_step_up)+.001:
            continue
        var ankle := p+n*PAD
        if ankle.distance_to(a)>reach or ankle.distance_to(a)<.99:
            continue
        if not _sole_clear(p,n):
            continue
        var inner := probe+inward*.25
        var rim := line_hit(inner+up*((a-base).dot(up)+float(body.max_step_up)),inner-up*1.0)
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

# Aim a running landing half a support phase ahead of the hips. Reach for
# the same stance on descent, then validate each pad on the actual tread.
func _landing_home(l: Leg,speed: Vector3) -> Vector3:
    var blend := smoothstep(1.0,5.0,speed.length())
    var goal := _home(l,blend)
    var width := smoothstep(.55,1.0,lateral_stance_scale)
    goal.x *= 1.0-.12*blend*width
    goal += (body.global_basis.transposed()*speed*.034).limit_length(lerpf(.23,.58,width))
    goal.y = PAD
    return goal

func _hanging(l: Leg) -> Transform3D:
    # Even during a 180 degree flip, each foot stays in its own quadrant.
    var anchor := l.a + Vector3(1.19*signf(l.a.x),float(body.spring.y)-.23,.83*signf(l.d.z))
    return Transform3D(body.global_basis,body.to_global(anchor))

func _unload(l: Leg,dt: float) -> void:
    if not l.tucked:
        l.flight_local = previous_frame.affine_inverse()*l.foot.global_position
    l.grounded = false
    l.swinging = false
    l.tucked = true
    l.reachable = false
    l.lift = 0.0
    var goal := _hanging(l)
    var reach: float = body.landing_reach
    var home := _landing_home(l,body.velocity.slide(up))
    var flight_goal := body.to_local(goal.origin).lerp(home,reach)
    l.flight_local = l.flight_local.lerp(flight_goal,1.0-exp(-tuck_rate*(1.0+reach)*dt))
    l.request = Transform3D(goal.basis,body.to_global(l.flight_local))
    l.ground = l.request

# A catch needs two neighbouring pads on the same local plane. Do not
# grant adhesion from the centre ray or from a diagonal pair.
func landing_pair(down_speed: float,dt: float) -> Dictionary:
    var vertical: Vector3 = body.gravity_up
    var candidates := {}
    for i in limbs.size():
        var l := limbs[i]
        var toe := l.foot.global_position
        var hit := line_hit(toe+vertical*.25,toe-vertical*(PAD+.075+down_speed*dt))
        if hit.is_empty() or hit.normal.dot(vertical)<MIN_DOT:
            continue
        if hip_world(l).distance_to(hit.position)>l.span+.32:
            continue
        candidates[i] = hit
    for pair in [[0,1],[2,3],[0,2],[1,3]]:
        if not candidates.has(pair[0]) or not candidates.has(pair[1]):
            continue
        var a: Dictionary = candidates[pair[0]]
        var b: Dictionary = candidates[pair[1]]
        if a.normal.dot(b.normal)<.94 or absf((a.position-b.position).dot(a.normal))>.24:
            continue
        return {"pair":pair,"normal":(a.normal+b.normal).normalized(),"point":(a.position+b.position)*.5,
            "points":{pair[0]:a.position,pair[1]:b.position}}
    return {}

func brace_landing(catch_data: Dictionary,frame: Transform3D,progress: float) -> void:
    up = frame.basis.y
    survey(frame)
    active_pair = -1
    for i in limbs.size():
        var l := limbs[i]
        l.tucked = false
        l.swinging = false
        if i in catch_data.pair:
            var pad: Vector3 = catch_data.points[i]+up*PAD
            l.supported = true
            l.ground = Transform3D(frame.basis,pad)
            l.request = l.ground
        elif l.supported:
            l.ground = l.contact
            l.request = catch_data.starts[i].interpolate_with(l.ground,smoothstep(.04,.93,progress))
        else:
            l.request = _hanging(l)

func reset_contacts(landing: bool = false) -> void:
    space = get_world_3d().direct_space_state
    up = body.global_basis.y.normalized()
    active_pair = -1
    next_pair = 0
    crawl_index = 0
    phase = 0.0
    if not landing:
        lateral_stance_scale = 1.0
        room = Vector2(5,5)
        measure_width(1.0,Vector3.ZERO)
    emergency_steps = 0
    crawl = true
    gait_moment = Vector2.ZERO
    cadence = 0.0
    stride_blend = smoothstep(1.0,5.0,body.planar.length()) if landing else 0.0
    if not landing:
        previous_frame = body.global_transform
    var candidates := survey(body.global_transform)
    # A probe is only a possible landing. Wait for solve() to confirm the
    # actual load-bearing pads before lifting either diagonal pair.
    grounded_legs = 0 if landing else candidates
    for l in limbs:
        l.platform = null
        l.step_progress = 0.0
        l.turn_error = 0.0
        l.flight_local = body.to_local(_hanging(l).origin)
        l.landing = l.contact if l.supported else _hanging(l)
        l.reachable = l.supported
        l.grounded = l.supported and not landing
        l.ground = l.landing
        l.destination = l.ground
        l.source = l.ground
        l.request = l.ground
        l.tucked = not l.reachable
        if not landing:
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

# Interpolate azimuth about the moving coxa. Interpolating two world
# positions alone cuts through the inside of the arc, especially at sprint.
func _swing_point(l: Leg,t: float,travel_phase: float = -1.0) -> Vector3:
    var pivot := l.pivot_start.lerp(l.pivot_end,t if travel_phase<0.0 else travel_phase)
    var a := l.source.origin-l.pivot_start
    var b := l.destination.origin-l.pivot_end
    var axis := l.lift_axis
    var start := a.slide(axis)
    var finish := b.slide(axis)
    var turn := start.signed_angle_to(finish,axis)
    var radius := lerpf(start.length(),finish.length(),t)
    return pivot + start.normalized().rotated(axis,turn*t)*radius + axis*lerpf(a.dot(axis),b.dot(axis),t)

func _arc_clearance(l: Leg,height: float) -> float:
    var samples := clampi(ceili(l.source.origin.distance_to(l.destination.origin)/.12),5,24)
    var result := height
    for i in range(1,samples):
        var f := float(i)/samples
        var mid := _swing_point(l,f)
        var hit := line_hit(mid+up*1.04,mid-up*.32)
        if hit.is_empty() or hit.normal.dot(up)<MIN_DOT:
            continue
        var rise := (Vector3(hit.position)-mid).dot(up)+PAD
        if rise>.012:
            result = maxf(result,(rise+step_clearance)/maxf(.42,4.0*f*(1.0-f)))
    return minf(.88,result)

func _start_step(l: Leg,height: float,travel: Vector3,dt: float) -> void:
    l.source = l.foot.global_transform.orthonormalized()
    l.destination = l.landing
    l.platform = null
    l.tucked = false
    l.grounded = false
    l.lift_axis = up
    l.pivot_start = hip_world(l)-travel*(dt/l.duration)
    l.pivot_end = l.pivot_start+travel
    l.arc = height + minf(.32,absf((l.destination.origin-l.source.origin).dot(up))*.42)
    l.arc = _arc_clearance(l,l.arc)
    var peak := _swing_point(l,.5)+up*l.arc
    l.peak_shift = _guard(l.pivot_start,peak)-peak
    l.swinging = true

func _plant_target(l: Leg,velocity: Vector3,yaw_rate: float,duration: float,dt: float) -> void:
    var support_time := duration*(3.0 if crawl else 1.0)
    var horizon := duration-dt
    var coasting := velocity.length()>.08
    var resting := _home(l)
    var plant := resting
    var compressed := 1.0-smoothstep(.55,1.0,lateral_stance_scale)
    var future := Basis(up,yaw_rate*horizon)*body.global_basis
    var pivot := body.global_position+velocity*horizon
    if coasting:
        var lead := (body.global_basis.transposed()*velocity*support_time*.5).limit_length(lerpf(.58,.23,compressed))
        plant.x *= 1.0-.12*stride_blend*(1.0-compressed)
        plant += lead
    if absf(yaw_rate)>.05 and not turning:
        # Predict the landing frame plus half a stance, capped so each
        # complete turn step transfers between the two angular extremes.
        var anticipation := clampf(yaw_rate*support_time*.5,-.34,.34)
        plant = Basis(Vector3.UP,anticipation)*plant
    var side := signf(l.a.x)
    if turning:
        var sign_turn := signf(yaw_rate)*side*signf(l.d.z)
        plant = _radial(l,45.0-14.0*sign_turn,1.82)
    plant.x = side*clampf(plant.x*side,.72,_side_limit(l))
    var signs := Vector3(side,1,signf(l.d.z))
    var rest_hip := l.a+Vector3.UP*float(body.spring.y)
    plant.y = PAD
    plant = rest_hip+_workspace(l,(plant-rest_hip)*signs,STEP_REACH)*signs
    plant.y = 0.0
    var hip := pivot+future*rest_hip
    l.landing = sample_ground(l,pivot+future*plant,Transform3D(future,pivot))
    if not l.reachable:
        return
    # Landing probes may have selected an alternate tread. Bound it again
    # in the predicted hip frame before handing the step to the swing state.
    var raw := future.transposed()*(l.landing.origin-hip)
    var bounded := _workspace(l,raw*signs,STEP_REACH)*signs
    l.landing.origin = hip+future*bounded

func _begin(l: Leg,velocity: Vector3,yaw_rate: float,duration: float,dt: float) -> void:
    var future := Basis(up,yaw_rate*(duration-dt))
    var radius := hip_world(l)-body.global_position
    var travel := velocity*duration+future*radius-radius
    var height := step_height*lerpf(.78,1.08,stance)
    if crawl:
        height *= .60
    elif l.d.z>0.0:
        height *= 1.12
    height *= lerpf(.45,1.0,smoothstep(.55,.95,lateral_stance_scale))
    l.duration = duration
    l.step_progress = 0.0
    l.turn_error = 0.0
    _start_step(l,height,travel,dt)

func _schedule(velocity: Vector3,yaw_rate: float,dt: float,effort: float,blocked: bool) -> void:
    var walk_limit: float = body.sprint_speed*body.stance_speed()*crawl_threshold
    crawl = exposed or (not turning and cadence<crawl_threshold and effort<walk_limit)
    var duration := clampf(1.05/maxf(1.0,effort),.064,.265)
    if crawl:
        duration = clampf(.32/maxf(1.0,effort),.065,.205)
    if blocked:
        duration = .19
    if turning:
        duration = clampf(deg_to_rad(30.0)/absf(yaw_rate),.15,.34)
    elif absf(yaw_rate)>.65:
        duration = minf(duration,.135)
    duration = maxf(dt,roundf(duration/dt)*dt)
    var scores := PackedFloat32Array()
    for l in limbs:
        scores.append(0.0)
        if not l.supported or l.tucked or l.swinging:
            continue
        _plant_target(l,velocity,yaw_rate,duration,dt)
        if not l.reachable:
            continue
        var distance := l.landing.origin.distance_to(l.ground.origin)
        if blocked:
            # At a blocking lip keep transferring weight instead of waiting
            # for translation that cannot happen until a foot is raised.
            distance = maxf(distance,step_distance)
        if turning:
            # The first pivot starts in a wide stance. Transfer the pair
            # approaching its socket limit before the usual turn threshold.
            var next := Basis(Vector3.UP,-yaw_rate*dt*2.0)*body.to_local(l.ground.origin)-l.a
            var az := atan2(next.x*signf(l.a.x),next.z*signf(l.d.z))
            var due := absf(l.turn_error)>=deg_to_rad(turn_trigger)
            distance = step_distance if due or az<YAW_MIN+.02 or az>YAW_MAX-.02 else 0.0
        scores[scores.size()-1] = distance
    var threshold := lerpf(.095,.54*step_distance,stride_blend)
    var picks: Array = []
    if crawl:
        for i in 4:
            var id: int = CRAWL[(crawl_index+i)%4]
            if scores[id]>threshold:
                picks.append(id)
                crawl_index = (crawl_index+i+1)%4
                break
    else:
        for group in [next_pair,1-next_pair]:
            var pair: Array = PAIRS[group]
            if maxf(scores[pair[0]],scores[pair[1]])>threshold:
                picks = pair
                next_pair = group
                break
    # Only a loaded pad costs support. Count actual liftoffs so an
    # unloaded pad can join a transfer without deadlocking its partner.
    var reserve := grounded_legs
    for i in picks:
        if limbs[i].grounded:
            reserve -= 1
    if picks.is_empty() or reserve<(3 if exposed else 2):
        return
    active_pair = next_pair
    for i in picks:
        var l := limbs[i]
        if l.reachable and l.supported:
            _begin(l,velocity,yaw_rate,duration,dt)

func _swing(l: Leg,dt: float) -> void:
    # A door may be detected mid-swing. Redirect the destination as well
    # as the moving pad, so touchdown never restores the old wide target.
    var side := body.global_basis.x*signf(l.a.x)
    var excess := (l.destination.origin-body.global_position).dot(side)-_side_limit(l)
    if excess>.001 and not turning:
        var new_point := l.destination.origin-side*minf(excess,dt*6.4)
        var hit := _pad_hit(l,new_point)
        if not hit.is_empty() and hit.normal.dot(up)>=MIN_DOT and (Vector3(hit.position)-body.global_position).dot(up)<=float(body.max_step_up):
            l.destination = Transform3D(_pad_basis(hit.normal),hit.position+hit.normal*PAD)
    l.step_progress = minf(1.0,l.step_progress+dt/l.duration)
    if l.step_progress>.99999:
        l.step_progress = 1.0
    var t := smoothstep(0.0,1.0,l.step_progress)
    var arc := sin(PI*l.step_progress)
    l.ground = l.source.interpolate_with(l.destination,t).orthonormalized()
    l.ground.origin = _swing_point(l,t,l.step_progress)
    l.lift = l.arc*arc
    l.request = l.ground
    l.request.origin += l.lift_axis*l.lift+l.peak_shift*arc
    if l.step_progress>=1.0:
        l.swinging = false

func update_contacts(dt: float,planar: Vector3,yaw_rate: float,ratio: float,airborne: bool) -> void:
    space = get_world_3d().direct_space_state
    up = body.global_basis.y.normalized()
    stance = ratio
    # A released stick can leave a full stride of momentum to dissipate.
    var effort := maxf(maxf(commanded.length(),planar.length()),absf(yaw_rate)*2.1)
    var response := 1.0-exp(-dt/maxf(.025,step_smoothness))
    var speed_scale: float = float(body.sprint_speed)*body.stance_speed()
    cadence = lerpf(cadence,clampf(effort/speed_scale,0.0,1.0),response)
    stride_blend = lerpf(stride_blend,clampf(effort/2.5,0.0,1.0),response)
    exposed = not airborne and (up.dot(body.gravity_up)<.94 or _at_rim())
    turning = commanded.length()<.1 and planar.length()<.5 and absf(yaw_rate)>.06
    var moving := false
    if body.anchor_locked:
        for l in limbs:
            if is_instance_valid(l.platform):
                l.ground = l.platform.global_transform*l.platform_local
            l.request = l.ground
        return
    if body.is_drifting and not airborne:
        # Skating contacts track the surveyed tread. No swing phase is
        # accumulated while sliding, so a normal gait resumes on release.
        active_pair = -1
        gait_moment = Vector2.ZERO
        for l in limbs:
            if not l.supported:
                _unload(l,dt)
                continue
            l.swinging = false
            l.tucked = false
            l.turn_error = 0.0
            l.lift = 0.0
            l.ground = l.contact
            l.request = l.contact
            # Carry the previous skid point through this tick's rigid turn.
            # The outside feet travel farther than the center of the pod.
            var carried := body.global_transform*previous_frame.affine_inverse()*l.foot.global_position
            l.request.origin = carried.move_toward(l.contact.origin,dt*9.5)
            l.platform = null
        return
    for l in limbs:
        if airborne or not l.supported:
            _unload(l,dt)
        elif l.swinging:
            moving = true
        elif l.tucked or not l.grounded:
            l.platform = null
            l.tucked = false
            l.ground = l.contact
            if body.planar.length_squared()>1.0 and (body.touchdown>0.0 or not exposed):
                var spot := body.to_global(_landing_home(l,body.planar))
                l.ground = sample_ground(l,spot,body.global_transform)
            l.request = l.ground
            # Recover relative to the moving hip. A world-space chase would
            # never reach a touchdown point moving at sprint speed.
            var carried := body.global_transform*previous_frame.affine_inverse()*l.foot.global_position
            var recovery := carried.move_toward(l.ground.origin,dt*11.0)
            # The knee can clear a lip that cuts the straight hip-to-toe
            # chord. Sweep the pad's motion and let solve() check each link.
            l.request.origin = _guard(l.foot.global_position,recovery)
        elif is_instance_valid(l.platform):
            l.ground = l.platform.global_transform*l.platform_local
            l.request = l.ground
        if not l.swinging:
            l.turn_error = wrapf(l.turn_error+yaw_rate*dt,-PI,PI)
    gait_moment = Vector2.ZERO
    if airborne:
        active_pair = -1
        return
    # Lead the measured motion a little when starting or changing direction.
    # Bound the predicted change by the available acceleration. A reversal
    # cannot instantly reverse the velocity of the hips above a planted pair.
    var response_limit: float = float(body.acceleration)*.065
    var prediction := planar.move_toward(commanded,response_limit)
    # Let the planted suspension settle. Re-planning an idle stride on a
    # split level can alternate between two equally reachable treads.
    var idle := effort<.001 and planar.length_squared()<.001 and stride_blend<.01
    if not moving and not idle:
        var blocked := commanded.length()>.45 and planar.length()<.22
        _schedule(prediction,yaw_rate,dt,effort,blocked)
    if absf(yaw_rate)>.16 and commanded.length()>.1:
        var reserve := 0
        for other in limbs:
            if other.grounded:
                reserve += 1
        for l in limbs:
            if not l.grounded or not l.supported or l.tucked:
                continue
            if l.foot.global_position.distance_to(hip_world(l))<=EMERGENCY_REACH*l.span:
                continue
            if exposed and reserve<=3:
                continue
            var rescue := .135
            _plant_target(l,prediction,yaw_rate,rescue,dt)
            if l.reachable:
                _begin(l,prediction,yaw_rate,rescue,dt)
                emergency_steps += 1
                reserve -= 1
    moving = false
    for l in limbs:
        if l.swinging:
            _swing(l,dt)
            phase = l.step_progress
            moving = moving or l.swinging
    if active_pair>=0:
        if not crawl:
            gait_moment = cadence*Vector2(sin(TAU*phase),sin(PI*phase)*(1.0 if active_pair==0 else -1.0))
        if not moving:
            next_pair = 1-active_pair
            active_pair = -1

# Reflect each quadrant into +X (outward) and +Z (fore/aft). In this
# frame both sectors are 15..75 degrees. The rear sector in the original
# frame is 105..165 degrees. All limits are applied before writing bones.
func _workspace(l: Leg,vector: Vector3,limit: float) -> Vector3:
    var r := l.span
    var yaw := clampf(atan2(vector.x,vector.z),YAW_MIN,YAW_MAX)
    var y := clampf(vector.y,-r*.68,r*.42)
    var planar := Vector2(vector.x,vector.z).length()
    var lower := sqrt(maxf(.04,pow(MIN_REACH*r,2)-y*y))
    var upper := sqrt(maxf(.04,pow(limit*r,2)-y*y))
    planar = clampf(planar,lower,upper)
    return Vector3(sin(yaw)*planar,y,cos(yaw)*planar)

func _pose(l: Leg,torso: Transform3D,target: Transform3D,bias: float) -> Array[Transform3D]:
    var root := torso*(l.a-rest(cog))
    var signs := Vector3(signf(l.a.x),1,signf(l.d.z))
    var desired := (torso.basis.transposed()*(target.origin-root))*signs
    # Reserve room for the knee capsule as well as the pad. When a deep
    # lateral fold would push the knee outside, fold along the lane instead.
    var clearance := room.x if l.a.x<0 else room.y
    var tuck := 1.0-smoothstep(1.26,1.52,clearance)
    desired.z = maxf(desired.z,tuck*lerpf(1.24,1.48,smoothstep(-.73,-.48,desired.y)))
    var local := _workspace(l,desired,MAX_REACH)
    var az := atan2(local.x,local.z)
    var horizontal := Vector3(sin(az),0,cos(az))
    var u := l.b.distance_to(l.c)
    var v := l.c.distance_to(l.d)
    var narrow := 1.0-smoothstep(.55,.95,lateral_stance_scale)
    var pitch := lerpf(PITCH_MIN,PITCH_MAX,maxf(narrow,smoothstep(1.6,1.05,local.length())))
    var socket := (horizontal*cos(pitch)+Vector3.UP*sin(pitch))*l.a.distance_to(l.b)
    var delta := local-socket
    var d_min := maxf(l.span*MIN_REACH,sqrt(u*u+v*v-2*u*v*cos(KNEE_MIN)))
    var d_max := minf(l.span*MAX_REACH,sqrt(u*u+v*v-2*u*v*cos(KNEE_MAX)))
    # Bound horizontal reach while keeping an attainable sole on its plane.
    var y := clampf(delta.y,-v+u*sin(PITCH_MIN)+.003,u*sin(PITCH_MAX)-.015)
    var planar_min := sqrt(maxf(.04,d_min*d_min-y*y))
    var planar_max := sqrt(maxf(.04,d_max*d_max-y*y))
    planar_max = minf(planar_max,u*cos(PITCH_MIN)+sqrt(maxf(0.0,v*v-pow(y-u*sin(PITCH_MIN),2))))
    var radial := clampf(delta.dot(horizontal),planar_min,planar_max)
    var distance := sqrt(radial*radial+y*y)
    var along := (distance*distance+u*u-v*v)/(2.0*distance)
    var bend := sqrt(maxf(0.0,u*u-along*along))
    # Pick the elevated solution on the circle of possible knees. Rotating
    # around this circle preserves both link lengths and keeps the toe fixed.
    var ceiling := (along*y+bend*radial)/distance
    var elbow_y := clampf(ceiling-u*absf(bias)*.22,u*sin(PITCH_MIN),u*sin(PITCH_MAX))
    var elbow_r := sqrt(maxf(.0001,u*u-elbow_y*elbow_y))
    var projection := (along*distance-y*elbow_y)/radial
    var offset := acos(clampf(projection/elbow_r,-1.0,1.0))
    # The alternate bend plane is only valid on the outside of the socket.
    var bearing := az-offset if bias<0.0 and az>offset+.04 else az+offset
    var upper := Vector3(elbow_r*sin(bearing),elbow_y,elbow_r*cos(bearing))
    var hip := root+torso.basis*(socket*signs)
    var joint := hip+torso.basis*(upper*signs)
    var toe := hip+torso.basis*((horizontal*radial+Vector3.UP*y)*signs)
    return [aligned(l.c-l.b,joint-hip,hip),aligned(l.d-l.c,toe-joint,joint),
            Transform3D(target.basis.orthonormalized(),toe),aligned(l.b-l.a,hip-root,root)]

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

# A forecast can guide a landing but never contributes weight. Check the
# solved pad against the current physics surface, including moving platforms.
func _loaded(l: Leg) -> bool:
    if l.swinging or l.tucked or not l.supported:
        return false
    if not body.is_drifting and l.request.origin.distance_to(l.ground.origin)>.025:
        return false
    var toe := l.foot.global_position
    var n := l.ground.basis.y
    var sole := toe-n*PAD
    var hit := line_hit(sole+n*.055,sole-n*.055)
    if hit.is_empty() or hit.normal.dot(up)<MIN_DOT or sole.distance_to(hit.position)>.028:
        return false
    if not body.anchor_locked and toe.distance_to(l.ground.origin)>.04:
        l.ground.origin = hit.position+n*PAD
        l.request = l.ground
        l.platform = null
    if not is_instance_valid(l.platform) or l.platform!=hit.collider:
        l.platform = hit.collider as Node3D
        if l.platform:
            l.platform_local = l.platform.global_transform.affine_inverse()*l.ground
    return true

# Keep a loaded pad on its tread if the shin meets a riser. Try another
# bend plane first, then a short, verified contact on the same surface.
func _recover_pad(l: Leg,torso: Transform3D,inv: Transform3D,poses: Array[Transform3D]) -> Array[Transform3D]:
    var n := l.ground.basis.y
    var toe := skeleton.to_global(poses[2].origin)
    var displacement := toe-l.ground.origin
    if absf(displacement.dot(n))<.018 and displacement.length()<.05:
        return poses
    var wanted := inv*l.ground
    for angle: float in [.22,-.22,.42,-.42]:
        var alternative := _pose(l,torso,wanted,angle)
        if alternative[2].origin.distance_to(wanted.origin)<.008 and _correction(l,alternative).length_squared()<.000001:
            return alternative
    var inward := (hip_world(l)-toe).slide(n).normalized()
    var away := displacement.slide(n).normalized()
    var along := body.global_basis.z*signf(l.d.z)
    for shift: Vector3 in [away*.09,inward*.11,along*.14,away*.18,inward*.19,along*.23]:
        var candidate := l.ground.origin+shift
        var hit := line_hit(candidate,candidate-n*(PAD+.045))
        if hit.is_empty() or hit.normal.dot(n)<.98:
            continue
        var ankle: Vector3 = hit.position+n*PAD
        if absf((ankle-candidate).dot(n))>.02 or not sweep(l.ground.origin,ankle).is_empty():
            continue
        wanted.origin = inv*ankle
        var alternative := _pose(l,torso,wanted,0.0)
        if alternative[2].origin.distance_to(wanted.origin)<.012 and _correction(l,alternative).length_squared()<.000001:
            return alternative
    return poses

func solve(dt: float) -> void:
    var inv := skeleton.global_transform.affine_inverse()
    var torso := skeleton.get_bone_global_pose(cog)
    grounded_legs = 0
    var center := Vector3.ZERO
    var points: Array[Vector3] = []
    for l in limbs:
        var old := l.foot.global_transform.orthonormalized()
        if l.tucked:
            old = body.global_transform*previous_frame.affine_inverse()*old
        var goal := l.request.orthonormalized()
        var hip := hip_world(l)
        # Ease an in-flight width correction. Grounded feet stay anchored
        # while the next planned landing receives the narrower footprint.
        var side := body.global_basis.x*signf(l.a.x)
        var lateral := (goal.origin-body.global_position).dot(side)
        if l.swinging:
            var last_width := (old.origin-body.global_position).dot(side)
            goal.origin -= side*maxf(0.0,lateral-maxf(last_width-dt*6.4,_side_limit(l)))
        var guarded := goal.origin if l.supported and not l.swinging and not l.tucked else _guard(hip,goal.origin)
        guarded = _guard(old.origin,guarded)
        var target := guarded
        if l.tucked:
            target = old.origin.move_toward(guarded,dt*14.0)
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
            if l.supported and not l.tucked and not l.swinging and l.request.origin.distance_to(l.ground.origin)<.025:
                poses = _recover_pad(l,torso,inv,poses)
        l.foot.global_transform = (skeleton.global_transform*poses[2]).orthonormalized()
        var planted := l.grounded
        l.grounded = _loaded(l)
        if l.grounded:
            var sole := l.foot.global_position-l.ground.basis.y*PAD
            if body.is_drifting and body.planar.length()>.55:
                body.get_node("TraversalFX").skid(l.hip,sole,l.ground.basis.y,body.planar,l.platform,signf(l.a.x))
            elif not planted and not body.anchor_locked:
                body.get_node("TraversalFX").footfall(sole,l.ground.basis.y,l.platform)
            grounded_legs += 1
            var point := body.to_local(l.foot.global_position)
            points.append(point)
            center += point
        var flare := deg_to_rad(lerpf(35.0,45.0,(1.0-stance)*lateral_stance_scale))
        var pole := Vector3(signf(l.a.x)*sin(flare),cos(flare),0)
        l.pole.global_position = skeleton.to_global(poses[3].origin+torso.basis*pole*1.65)
        skeleton.set_bone_global_pose(l.hip,poses[3])
        skeleton.set_bone_global_pose(l.upper,poses[0])
        skeleton.set_bone_global_pose(l.lower,poses[1])
        skeleton.set_bone_global_pose(l.toe,poses[2])
        align_piston(l)
        for link in l.links:
            var bone := (link.get_parent() as BoneAttachment3D).get_bone_idx()
            link.global_transform = skeleton.global_transform*skeleton.get_bone_global_pose(bone)

    load_center = center/maxi(grounded_legs,1)
    if grounded_legs==3:
        var area := (points[1]-points[0]).cross(points[2]-points[0])
        if absf(area.y)<.04:
            grounded_legs = 2
    previous_frame = body.global_transform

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

# A confirmed sole is the primary sample. A ray under an unloaded pad
# may guide the suspension down to a lower tread, but never carries weight.
func support() -> Vector3:
    var contacts: Array[Vector3] = []
    var center := Vector3.ZERO
    for l in limbs:
        if l.swinging or not l.supported:
            continue
        var sole := l.foot.global_position-l.ground.basis.y*PAD
        if not l.grounded:
            if l.tucked:
                continue
            sole = l.contact.origin-l.contact.basis.y*PAD
        var point: Vector3 = body.to_local(sole)
        contacts.append(point)
        center += point
    if contacts.is_empty():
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
    # Regularized least squares also gives the measured component of
    # slope along a two-foot support line during a diagonal transfer.
    xx += .012
    zz += .012
    var denom := xx*zz-xz*xz
    var sx := (xy*zz-zy*xz)/denom
    var sz := (zy*xx-xy*xz)/denom
    return Vector3(-atan(sz),center.y-center.x*sx-center.z*sz,atan(sx))

# Shortest horizontal arm from the actual support perimeter to the COG.
# A pair is a segment and a single loaded pad is a point.
func overhang(com: Vector3,gravity_up: Vector3) -> Vector3:
    var x := body.global_basis.x.slide(gravity_up).normalized()
    if x.is_zero_approx():
        x = body.global_basis.z.slide(gravity_up).normalized()
    var z := x.cross(gravity_up)
    var points := PackedVector2Array()
    for l in limbs:
        if l.grounded and l.supported and not l.swinging and not l.tucked:
            var delta := l.foot.global_position-l.ground.basis.y*PAD-com
            points.append(Vector2(delta.dot(x),delta.dot(z)))
    if points.is_empty():
        return Vector3.ZERO
    if points.size()>=3:
        points = Geometry2D.convex_hull(points)
        if Geometry2D.is_point_in_polygon(Vector2.ZERO,points):
            return Vector3.ZERO
    var closest := points[0]
    for i in range(1,points.size()):
        var q := Geometry2D.get_closest_point_to_segment(Vector2.ZERO,points[i-1],points[i])
        if q.length_squared()<closest.length_squared():
            closest = q
    # Account for the finite contact patch, including on a two-pad edge.
    var arm := -x*closest.x-z*closest.y
    return arm.move_toward(Vector3.ZERO,.135)
