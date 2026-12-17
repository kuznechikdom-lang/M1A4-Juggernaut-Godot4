extends Node3D
## Traversal Lab arcade prop interactions. Integrate the visible game
## effects in physics time and draw all the streaks in one batch.
@export_range(.1,2.0,.01) var cooldown := .45
@export_range(1.2,1.5,.05) var resupply_time := 1.35
@export_range(1,60) var max_ammo := 20
@export_range(30,300,1) var effect_speed := 160.0
@export_range(0,20,.1) var effect_drop := 4.5
@export_range(0,45,1) var prop_impulse := 17.0
@onready var walker := get_parent() as CharacterBody3D
@onready var rig: Skeleton3D = $"../XM2/Rig_Juggernaut/Skeleton3D"
@onready var fx := $"../TraversalFX"
@onready var marker: Marker3D = $MuzzlePoint
@onready var port: Marker3D = $ShellEjectPoint
@onready var sound := $"../MechanicalAudio"
@onready var magazine: MeshInstance3D = rig.get_node("Cannon_Ammo_Magazine")
const DEBRIS = preload("res://scripts/SpentPart.gd")
const CASE_LIMIT := 25
var cases: Array[DEBRIS] = []
var port_local: Transform3D
var magazine_bone: int
var ammo := 14
var dry_left := 0.0
var spread := 0.0
var depot: Area3D
var resupply_left := 0.0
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
    ammo = mini(ammo,max_ammo)
    magazine_bone = rig.find_bone("Part_Cannon_Ammo_Magazine")
    port_local = rig.get_bone_global_rest(housing).affine_inverse()*port.transform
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
    if ammo==0:
        if dry_left<=1.05:
            sound.strike("dry",walker.hull.global_position,-7.0)
        dry_left = 1.2
    elif cooldown_left<=0.0 and resupply_left<=0.0:
        queued = true

func enter_depot(zone: Area3D) -> void:
    if ammo<max_ammo:
        depot = zone

func leave_depot(zone: Area3D) -> void:
    if depot==zone:
        depot = null
        resupply_left = 0.0

func _service(dt: float) -> void:
    if not is_instance_valid(depot) or not walker.adhesion_active or walker.collapse.busy():
        resupply_left = 0.0
        return
    if resupply_left<=0.0:
        resupply_left = resupply_time
        queued = false
        sound.strike("resupply",port.global_position,-6.0)
    resupply_left = 0.0 if resupply_left<=dt+.000001 else resupply_left-dt
    if resupply_left<=0.0:
        ammo = max_ammo
        dry_left = 0.0
        _mount_magazine(true)
        depot = null
        sound.strike("dock",port.global_position,-9.0)

func _mount_magazine(attached: bool) -> void:
    magazine.visible = attached
    walker.collapse.magazine_shape.disabled = not attached

func _eject() -> void:
    var shell: DEBRIS
    for part in cases:
        if part.remaining<=0.0:
            shell = part
            break
    if not shell:
        if cases.size()<CASE_LIMIT:
            shell = DEBRIS.new()
            add_child(shell)
            shell.build(sound)
            cases.append(shell)
        else:
            shell = cases[0]
            for part in cases:
                if part.remaining<shell.remaining:
                    shell = part
    var rear := port.global_basis
    var toss := Vector3(randf_range(.65,1.6),2.35,5.5)
    shell.release(port.global_transform.rotated_local(Vector3.RIGHT,PI*.5),
        walker.velocity+rear*toss,rear*Vector3(10,4,randf_range(-9,9)))
    if ammo>0:
        return
    # The rigid magazine vertices are in model bind space, not bone space.
    var box := DEBRIS.new()
    add_child(box)
    box.build(sound,magazine.mesh)
    var skin_pose := rig.get_bone_global_pose(magazine_bone)*rig.get_bone_global_rest(magazine_bone).affine_inverse()
    var mount := rig.global_transform*skin_pose.translated_local(magazine.mesh.get_aabb().get_center())
    _mount_magazine(false)
    box.release(mount,walker.velocity-mount.basis.y*.9,mount.basis*Vector3(.32,.54,-.27))

func _start_effect() -> void:
    var origin := marker.global_position
    var direction := -marker.global_basis.z
    if spread>0.0:
        var offset := Vector2.from_angle(randf()*TAU)*sqrt(randf())*spread
        direction = (direction+marker.global_basis*Vector3(offset.x,offset.y,0)).normalized()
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
    _eject()
    pulse = 1.0
    rate = 9.0
    var gain: float = walker.apply_recoil(direction)
    spread = minf(.095,spread+.049*gain)

func advance(dt: float) -> void:
    var mount := rig.get_bone_rest(barrel)
    var receiver := rig.get_bone_rest(housing)
    marker.global_transform = rig.global_transform*rig.get_bone_global_pose(barrel)*marker_local
    port.global_transform = rig.global_transform*rig.get_bone_global_pose(housing)*port_local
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
    dry_left = maxf(0.0,dry_left-dt)
    spread = move_toward(spread,0.0,.042*dt)
    _service(dt)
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
