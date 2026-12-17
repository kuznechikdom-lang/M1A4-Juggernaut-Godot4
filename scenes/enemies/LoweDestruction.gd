extends Node3D
## Rigid GLB parts carry one joint at full weight. The model-local manifest
## centres stay valid for arbitrary actor placement and for mid-clip breakage.

signal exploded(chunks: Array[RigidBody3D])
const MANIFEST := preload("res://models/lowe/lowe_parts_manifest.json")
const CLIPS := [&"idle", &"walk", &"fire_cannon", &"turret_turn_check", &"death_slump"]
@export_range(1.0, 60.0, 0.5) var debris_lifetime := 12.0
@export_flags_3d_physics var debris_mask := 1
@onready var rig: Skeleton3D = $Lowe/Rig_Lowe
@onready var player: AnimationPlayer = $Lowe/AnimationPlayer
var parts: Array
var destroyed := false

func _ready() -> void:
    parts = MANIFEST.data.parts
    _optic(&"Hull_Core", Vector3(0, 1.56, -2.94), .91, 1.25)
    _optic(&"Cannon_Pitch", Vector3(0, 2.12, -2.35), .43, .84)
    play_clip(&"idle")
    _standalone.call_deferred()

func _standalone() -> void:
    if get_tree().current_scene == self:
        add_child(preload("res://scenes/enemies/LoweShowcase.gd").new())

func _optic(bone: StringName, bind_position: Vector3, radius: float, power: float) -> void:
    var mount := BoneAttachment3D.new()
    rig.add_child(mount)
    mount.bone_name = bone
    var light := OmniLight3D.new()
    light.light_color = Color("#ff1a1a")
    light.light_energy = power
    light.omni_range = radius
    light.position = rig.get_bone_global_rest(rig.find_bone(bone)).affine_inverse() * bind_position
    mount.add_child(light)

func play_clip(clip: StringName) -> void:
    if destroyed or clip not in CLIPS:
        return
    player.stop()
    player.play(clip)
    player.advance(0.0)

func explode_into_parts(epicenter: Vector3, force: float) -> Array[RigidBody3D]:
    var chunks: Array[RigidBody3D] = []
    if destroyed:
        return chunks
    destroyed = true
    player.pause()
    var host := get_parent() if get_tree().current_scene != self else self
    for part in parts:
        var visual := rig.get_node(NodePath(part.name)) as MeshInstance3D
        var joint := rig.find_bone(part.bone)
        var pose := rig.global_transform * rig.get_bone_global_pose(joint) * rig.get_bone_global_rest(joint).affine_inverse()
        var c: Array = part.local_center
        var center := Vector3(c[0], c[1], c[2])
        var body := RigidBody3D.new()
        body.name = part.name
        body.mass = part.mass_kg
        body.collision_layer = 32
        body.collision_mask = debris_mask
        body.continuous_cd = true
        body.top_level = true
        var shell := CollisionShape3D.new()
        var hull := visual.mesh.create_convex_shape(true, false)
        hull.margin = .005
        shell.shape = hull
        shell.position = -center
        body.add_child(shell)
        var shard := MeshInstance3D.new()
        shard.skeleton = NodePath("")
        shard.mesh = visual.mesh
        shard.position = -center
        body.add_child(shard)
        host.add_child(body, true)
        body.global_transform = pose.translated_local(center)
        body.reset_physics_interpolation()
        var offset := body.global_position - epicenter
        var direction := (offset.normalized() + global_basis.y * .64).normalized()
        var speed := maxf(force, 0.0) * clampf(pow(350.0 / body.mass, .28), .4, 1.7)
        body.apply_central_impulse(direction * body.mass * speed / (1.0 + offset.length() * .11))
        body.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * minf(speed, 6.0)
        get_tree().create_timer(debris_lifetime).timeout.connect(body.queue_free)
        chunks.append(body)
    $Lowe.hide()
    exploded.emit(chunks)
    return chunks
