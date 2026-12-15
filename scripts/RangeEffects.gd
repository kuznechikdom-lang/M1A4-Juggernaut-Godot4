extends Node3D
## Traversal Lab arcade prop interactions. Integrate the visible game
## effects in physics time and draw all the streaks in one batch.
@export_range(.1,2.0,.01) var cooldown := .45
@export_range(1,8,.1) var reload_time := 2.4
@export_range(30,300,1) var effect_speed := 160.0
@export_range(0,20,.1) var effect_drop := 4.5
@export_range(0,45,1) var prop_impulse := 17.0
@onready var walker := get_parent() as CharacterBody3D
@onready var rig: Skeleton3D = $"../XM2/Rig_Juggernaut/Skeleton3D"
@onready var fx := $"../TraversalFX"
@onready var marker: Marker3D = $MuzzlePoint
var ammo := 14
const CAPACITY := 20
var reload_left := 0.0
var cooldown_left := 0.0
var pulse := 0.0
var recoil := 0.0
var rate := 0.0
var queued := false
var travel: Array[Dictionary] = []
var barrel: int
var housing: int
var marker_local := Transform3D.IDENTITY
var lines := ImmediateMesh.new()
var glow := ShaderMaterial.new()
var core := SphereMesh.new()
var hit_count := 0

func _ready() -> void:
    barrel = rig.find_bone("Barrel_Recoil")
    housing = rig.find_bone("Part_Cannon_57mm_Breech_Receiver")
    marker_local = rig.get_bone_global_rest(barrel).affine_inverse()*marker.transform
    var streaks := MeshInstance3D.new()
    add_child(streaks)
    streaks.top_level = true
    streaks.global_transform = Transform3D.IDENTITY
    streaks.mesh = lines
    streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    glow.shader = preload("res://shaders/energy_trail_glow.gdshader")
    glow.set_shader_parameter("energy",7.5)
    core.radius = .065
    core.height = .13
    core.radial_segments = 8
    core.rings = 4
    core.material = glow

func queue_shot() -> void:
    if ammo>0 and cooldown_left<=0.0 and reload_left<=0.0:
        queued = true

func _start_effect() -> void:
    var origin := marker.global_position
    var direction := -marker.global_basis.z
    var dot_mesh := MeshInstance3D.new()
    dot_mesh.mesh = core
    dot_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(dot_mesh)
    dot_mesh.top_level = true
    dot_mesh.global_position = origin
    travel.append({"node":dot_mesh,"v":direction*effect_speed,"age":0.0})
    fx.flash(origin,direction,false)
    cooldown_left = cooldown
    ammo -= 1
    if ammo==0:
        reload_left = reload_time
    pulse = 1.0
    rate = 9.0
    walker.spring_rate += Vector3(1.35,.83,0)
    walker.weight_offset.z += .074
    walker.shake = .093

func advance(dt: float) -> void:
    var mount := rig.get_bone_rest(barrel)
    var receiver := rig.get_bone_rest(housing)
    marker.global_transform = rig.global_transform*rig.get_bone_global_pose(barrel)*marker_local
    if queued and not walker.free_look:
        _start_effect()
    queued = false
    for i in 4:
        rate += (-520.0*recoil-34.0*rate)*dt*.25
        recoil = clampf(recoil+rate*dt*.25,0.0,.235)
    mount.origin.z += recoil
    receiver.origin.z += recoil*.38
    rig.set_bone_pose(barrel,mount)
    rig.set_bone_pose(housing,receiver)
    marker.global_transform = rig.global_transform*rig.get_bone_global_pose(barrel)*marker_local

func _physics_process(dt: float) -> void:
    cooldown_left = maxf(0.0,cooldown_left-dt)
    pulse = maxf(0.0,pulse-dt*4.5)
    if reload_left>0.0:
        reload_left = maxf(0.0,reload_left-dt)
        if reload_left==0.0:
            ammo = CAPACITY
    if travel.is_empty():
        return
    var space := get_world_3d().direct_space_state
    for i in range(travel.size()-1,-1,-1):
        var shot := travel[i]
        var start: Vector3 = shot.node.global_position
        var dv: Vector3 = -walker.gravity_up*effect_drop*dt
        var finish: Vector3 = start+(shot.v+dv*.5)*dt
        shot.v += dv
        shot.age += dt
        var ray := PhysicsRayQueryParameters3D.create(start,finish,1|8)
        ray.hit_from_inside = true
        var hit := space.intersect_ray(ray)
        if not hit.is_empty():
            var n: Vector3 = hit.normal
            if n.is_zero_approx():
                n = -shot.v.normalized()
            fx.flash(hit.position,n,true)
            if hit.collider is RigidBody3D:
                hit.collider.apply_central_impulse(shot.v.normalized()*prop_impulse)
            hit_count += 1
        if not hit.is_empty() or shot.age>3.5:
            shot.node.queue_free()
            travel.remove_at(i)
        else:
            shot.node.global_position = finish
    lines.clear_surfaces()
    if travel.is_empty():
        return
    lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES,glow)
    for shot in travel:
        var tip: Vector3 = shot.node.global_position
        var tail: Vector3 = tip-shot.v*minf(shot.age,.046)
        var cam := get_viewport().get_camera_3d()
        var axis := cam.global_basis.x if cam else Vector3.RIGHT
        for j in [0,1,2]:
            lines.surface_set_color(Color(1,1,1,.12 if j==2 else 1.0))
            lines.surface_add_vertex(tail if j==2 else tip+axis*(.048 if j==0 else -.048))
    lines.surface_end()
