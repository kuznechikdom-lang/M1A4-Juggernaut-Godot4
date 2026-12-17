extends Node3D
## F6 in LoweChecks.tscn. Exercise the imported asset and real Jolt bodies.
const MECH = preload("res://scenes/enemies/LoweTank.tscn")
const IDS := ["FL", "MR", "RL", "FR", "ML", "RR"]
var failures := 0

func check(label: String, result: bool, value: Variant) -> void:
    if not result:
        failures += 1
    print(label, " ok=", result, " ", value)

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var tank = MECH.instantiate()
    add_child(tank)
    var rig: Skeleton3D = tank.rig
    var player: AnimationPlayer = tank.player
    check("skeleton", rig.get_bone_count() == 29 and rig.name == &"Rig_Lowe", rig.get_bone_count())
    check("standalone isolation", tank.get_child_count() == 1, tank.get_child_count())
    check("optics", tank.find_children("*", "OmniLight3D", true, false).size() == 2, "visor and lens")
    var modules := {}
    var rigid := true
    var triangles := 0
    var tip_ids := []
    var claws := []
    for id in IDS:
        tip_ids.append(rig.find_bone("Leg_" + id + "_Foot_Tip"))
        var shin := rig.find_bone("Leg_" + id + "_Tibia")
        var blade := rig.get_node("Leg_" + id + "_Tibia") as MeshInstance3D
        var points := blade.mesh.create_convex_shape(true, false).points
        claws.append([shin, rig.get_bone_global_rest(shin).affine_inverse() * points])
    for entry in tank.parts:
        var part := rig.get_node(NodePath(entry.name)) as MeshInstance3D
        var bind := rig.find_bone(entry.bone)
        modules[entry.name] = part
        for s in part.mesh.get_surface_count():
            var data := part.mesh.surface_get_arrays(s)
            triangles += int(data[Mesh.ARRAY_INDEX].size() / 3.0)
            for i in data[Mesh.ARRAY_VERTEX].size():
                if part.skin.get_bind_name(data[Mesh.ARRAY_BONES][i*4]) != rig.get_bone_name(bind) or data[Mesh.ARRAY_WEIGHTS][i*4] < .99999:
                    rigid = false
    check("rigid meshes", rigid and modules.size() == 46, [modules.size(), triangles])
    for id in IDS:
        var parent := rig.find_bone("Hull_Core")
        var valid := true
        for suffix in ["Coxa", "Femur", "Tibia", "Foot_Tip"]:
            var index := rig.find_bone("Leg_" + id + "_" + suffix)
            if index < 0 or rig.get_bone_parent(index) != parent:
                valid = false
            parent = index
        var sole := rig.get_bone_global_rest(parent).origin.y
        check("chain " + id, valid and absf(sole) < .0001, sole)
    for clip in tank.CLIPS:
        tank.play_clip(clip)
        var anim := player.get_animation(clip)
        var valid := player.is_playing()
        var planted := {}
        var worst := 0.0
        var min_support := 6
        var peak := 0.0
        var depth := 0.0
        var steps := roundi(anim.length * 60)
        for t in range(steps + 1):
            player.seek(anim.length * t / steps, true)
            var contacts := 0
            for i in IDS.size():
                var foot := rig.get_bone_global_pose(tip_ids[i]).origin
                if not foot.is_finite() or foot.y < -.001:
                    valid = false
                var sole_y := INF
                var points: PackedVector3Array = rig.get_bone_global_pose(claws[i][0]) * claws[i][1]
                for point in points:
                    sole_y = minf(sole_y, point.y)
                depth = maxf(depth, -sole_y)
                if absf(foot.y) < .001 and absf(sole_y) < .002:
                    contacts += 1
                if clip == &"walk":
                    var first := i < 3
                    if (first and t <= steps/2.0) or (not first and t >= steps/2.0):
                        if not planted.has(i):
                            planted[i] = foot
                        worst = maxf(worst, foot.distance_to(planted[i]))
                        if absf(foot.y) > .001:
                            valid = false
                    peak = maxf(peak, foot.y)
            min_support = mini(min_support, contacts)
            if clip == &"fire_cannon":
                var barrel := rig.find_bone("Cannon_Recoil")
                peak = maxf(peak, rig.get_bone_pose_position(barrel).z - rig.get_bone_rest(barrel).origin.z)
            if clip == &"turret_turn_check":
                peak = maxf(peak, rig.get_bone_pose_rotation(rig.find_bone("Turret_Yaw")).get_angle())
            if clip == &"death_slump":
                peak = maxf(peak, 1.31 - rig.get_bone_global_pose(rig.find_bone("Hull_Core")).origin.y)
        check(clip, valid and depth < .002 and worst < .001 and min_support >= 3 and (clip == &"idle" or peak > .29), [steps, min_support, worst, peak, depth])
    tank.play_clip(&"walk")
    player.seek(.434, true)
    tank.position = Vector3(12, 3, -6)
    tank.rotation.y = .79
    var poses := {}
    for entry in tank.parts:
        var bone := rig.find_bone(entry.bone)
        poses[entry.name] = rig.global_transform * rig.get_bone_global_pose(bone) * rig.get_bone_global_rest(bone).affine_inverse()
    tank.debris_lifetime = 1.0
    var bodies: Array[RigidBody3D] = tank.explode_into_parts(tank.global_position, 9.0)
    var matched := 0
    var start := []
    for body in bodies:
        var piece := body.get_child(1) as MeshInstance3D
        var pose: Transform3D = poses[body.name]
        if body.get_child(0).shape is ConvexPolygonShape3D and piece.global_transform.is_equal_approx(pose):
            matched += 1
        start.append(body.global_position)
    check("world pose on detachment", matched == 46 and not tank.get_node("Lowe").visible, matched)
    check("idempotent", tank.explode_into_parts(Vector3.ZERO, 9).is_empty(), bodies.size())
    for i in 8:
        await get_tree().physics_frame
    var flying := 0
    for i in bodies.size():
        if bodies[i].global_position.distance_to(start[i]) > .02 and bodies[i].angular_velocity.length() > .001:
            flying += 1
    check("ballistic debris", flying == 46, flying)
    await get_tree().create_timer(1.05).timeout
    check("cleanup", bodies.all(func(b): return not is_instance_valid(b)), "1 s lifetime")
    print("LOWE COMPLETE failures=", failures)
    await get_tree().create_timer(.6).timeout
    get_tree().quit(failures)
