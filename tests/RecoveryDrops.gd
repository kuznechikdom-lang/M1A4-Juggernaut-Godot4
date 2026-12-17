extends Node3D
## Run res://tests/RecoveryDrops.tscn at 60 physics ticks/s. No input or saved
## TestArena state is required. All four drops use the production mech scene.
const MECH = preload("res://JuggernautMech.tscn")
const LABELS := ["45 pitch + roll / edge", "90 left", "180 inverted", "90 right"]
const ROLLS := [45,90,180,-90]
const TOLERANCE := .001
const EDGE := Vector3(-32,.32,-1)
const HALF := Vector3(1,.32,1.5)
var units := []
var sensors := []
var tick := 0
var failed := false

func _ready() -> void:
    var height := 7.1 if OS.get_cmdline_user_args().has("--high-drop") else 5.0
    print("Release height ",height," m")
    _slab(Vector3(0,-1,0),Vector3(150,2,90))
    _slab(EDGE,HALF*2.0)
    for i in ROLLS.size():
        var mech = MECH.instantiate()
        var rot := Basis(Vector3.BACK,deg_to_rad(ROLLS[i]))
        if i==0:
            rot *= Basis(Vector3.RIGHT,PI/4)
        mech.transform = Transform3D(rot,Vector3(i*20-30,height,0)-rot*Vector3(0,.94,0))
        add_child(mech)
        mech.first_person = i==2
        mech.view_blend = 1.0 if i==2 else 0.0
        if i!=2:
            mech.set_process(false)
        mech.set_process_input(false)
        mech.set_process_unhandled_key_input(false)
        mech.adhesion_active = false
        if i==0:
            _index_meshes(mech)
        var sample := {"mech":mech,"stages":[],"depth":0.0,"part":"","seen":0,
            "stable":0,"start":-1,"end":-1,"invalid":false,"owner_ok":true,"brace":0,"duration":0,"visor":i==2,"eye_seen":0}
        units.append(sample)
        mech.skeleton.skeleton_updated.connect(_measure.bind(sample))
        var links: Dictionary = mech.collapse.links
        if links.size()!=20:
            sample.invalid = true
        for pb: PhysicalBone3D in links.values():
            if pb.collision_layer!=16 or pb.collision_mask!=25 or pb.get_child_count()==0:
                sample.invalid = true
            for shape in pb.get_children():
                if not shape is CollisionShape3D or not (shape.shape is BoxShape3D or shape.shape is CapsuleShape3D):
                    sample.invalid = true
    units[2].mech.optics.make_current()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _slab(at: Vector3,size: Vector3) -> void:
    var obj := StaticBody3D.new()
    var c := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    c.shape = shape
    obj.add_child(c)
    var visual := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    visual.mesh = mesh
    obj.add_child(visual)
    obj.position = at
    add_child(obj)

# Each GLB object is rigid. Sample its convex support vertices after all
# skeleton modifiers, including the piston follower, have written their poses.
func _index_meshes(mech: CharacterBody3D) -> void:
    for m: MeshInstance3D in mech.exterior:
        var k: int = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES][0]
        var bone: int = mech.skeleton.find_bone(m.skin.get_bind_name(k))
        var points := m.mesh.create_convex_shape(true,false).points
        sensors.append([m.name,bone,m.skin.get_bind_pose(k)*points])

func _measure(sample: Dictionary) -> void:
    if sample.end>=0:
        return
    var rig: Skeleton3D = sample.mech.skeleton
    sample.seen += 1
    if sample.visor and sample.mech.collapse.down:
        var eye := rig.global_transform*rig.get_bone_global_pose(sample.mech.sensor_index)
        if sample.mech.sensor_pose.origin.distance_to(eye*(Vector3.FORWARD*.34))>.001:
            sample.invalid = true
        sample.eye_seen += 1
    for part in sensors:
        var xf := rig.global_transform*rig.get_bone_global_pose(part[1])
        if not xf.is_finite():
            sample.invalid = true
            continue
        var vertices: PackedVector3Array = xf*part[2]
        for p in vertices:
            var depth := -p.y
            if p.y<EDGE.y+HALF.y and p.x<EDGE.x+HALF.x:
                var d := HALF-(p-EDGE).abs()
                depth = maxf(depth,minf(d.x,minf(d.y,d.z)))
            if depth>sample.depth:
                sample.depth = depth
                sample.part = part[0]

func _physics_process(_dt: float) -> void:
    tick += 1
    var complete := true
    for sample in units:
        if sample.end>=0:
            continue
        complete = false
        var mech = sample.mech
        var fall = mech.collapse
        if sample.visor and (not mech.first_person or not mech.optics.current or mech.view_blend<.99 or not mech.sensor_pose.is_finite()):
            sample.invalid = true
        if fall.down:
            if sample.start<0:
                sample.start = tick
            if mech.legs.powered or not mech.planar.is_zero_approx() or not mech.hull.disabled:
                sample.owner_ok = false
        if sample.stages.is_empty() or sample.stages.back()!=fall.stage:
            sample.stages.append(fall.stage)
            if fall.stage==fall.Stage.BRACE:
                sample.brace = tick
                if fall.quiet<fall.settle_time:
                    sample.invalid = true
            if fall.stage==fall.Stage.PUSH and (fall.foot_contacts<2 or fall.kick_count<1):
                sample.invalid = true
            if fall.stage==fall.Stage.POWERED and sample.brace:
                sample.duration = tick-sample.brace
            if fall.stage==fall.Stage.BLEND:
                # Stopping the simulator resets the PhysicalBone nodes.
                # Inspect the actual pose passed from the solver to IK.
                var pose: Basis = mech.skeleton.global_basis*fall.cached_pose[fall.core].basis
                if pose.y.dot(mech.gravity_up)<=.78:
                    sample.invalid = true
        if sample.start<0 or fall.busy():
            continue
        if mech.legs.powered and mech.grounded_legs==4 and mech.global_basis.y.y>.94 and mech.adhesion_active:
            sample.stable += 1
            if sample.stable>=24:
                sample.end = tick
        else:
            sample.stable = 0
    if complete or tick>=900:
        _finish()

func _finish() -> void:
    set_physics_process(false)
    for i in units.size():
        var s: Dictionary = units[i]
        var ok: bool = s.start>0 and s.start<45 and s.end>0 and s.seen>60 and s.owner_ok and not s.invalid
        ok = ok and (not s.visor or s.eye_seen>24)
        ok = ok and s.stages==[0,1,2,3,4,0] and s.depth<=TOLERANCE and sensors.size()==43
        print("DROP ",LABELS[i]," ok=",ok," entry=",s.start," stable=",s.end,
            " brace_to_power_s=",snappedf(s.duration/60.0,.001)," stages=",s.stages," max_depth_mm=",snappedf(s.depth*1000,.001)," ",s.part,
            " samples=",s.seen," valid=",not s.invalid," owner=",s.owner_ok)
        failed = failed or not ok
    print("COMPLETE recovery failures=",int(failed))
    await get_tree().create_timer(.9).timeout
    get_tree().quit(int(failed))
