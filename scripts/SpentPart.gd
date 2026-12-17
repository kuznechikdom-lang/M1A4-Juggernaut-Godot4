extends RigidBody3D
## Cosmetic debris has its own layer. Only the terrain receives the bounce.
const LIFETIME := 12.0
var remaining := 0.0
var clanged := false
var audio: Node3D
var is_magazine := false

func _ring(radius: float,length_m: float,offset: float,tint: Color) -> void:
    var geom := CylinderMesh.new()
    geom.top_radius = radius
    geom.bottom_radius = radius
    geom.height = length_m
    geom.radial_segments = 16
    geom.rings = 1
    var brass := StandardMaterial3D.new()
    brass.albedo_color = tint
    brass.metallic = .82
    brass.roughness = .29
    geom.material = brass
    var visual := MeshInstance3D.new()
    visual.mesh = geom
    visual.position.y = offset
    add_child(visual)

func build(sound: Node3D,box: Mesh = null) -> void:
    audio = sound
    top_level = true
    is_magazine = box!=null
    name = "EmptyMagazine" if is_magazine else "SpentCasing"
    var collider := CollisionShape3D.new()
    if is_magazine:
        var visual := MeshInstance3D.new()
        visual.skeleton = NodePath("")
        visual.mesh = box
        visual.position = -box.get_aabb().get_center()
        add_child(visual)
        var shape := BoxShape3D.new()
        shape.size = box.get_aabb().size
        collider.shape = shape
    else:
        _ring(.039,.25,0.0,Color("#d79a45"))
        _ring(.044,.014,-.119,Color("#ffd781"))
        _ring(.033,.003,.125,Color("#32221d"))
        var cylinder := CylinderShape3D.new()
        cylinder.radius = .043
        cylinder.height = .254
        collider.shape = cylinder
    add_child(collider)
    mass = 9.0 if is_magazine else .42
    physics_material_override = PhysicsMaterial.new()
    physics_material_override.bounce = .13 if is_magazine else .4
    physics_material_override.friction = .76 if is_magazine else .54
    continuous_cd = true
    contact_monitor = true
    max_contacts_reported = 3
    body_entered.connect(_clank)

func release(at: Transform3D,launch: Vector3,spin: Vector3) -> void:
    remaining = LIFETIME
    clanged = false
    global_transform = at
    reset_physics_interpolation()
    collision_layer = 32
    collision_mask = 1
    freeze = false
    sleeping = false
    linear_velocity = launch
    angular_velocity = spin
    visible = true
    set_physics_process(true)

func _clank(_body: Node) -> void:
    if clanged or remaining<=0.0:
        return
    clanged = true
    audio.strike("mag_drop" if is_magazine else "casing",global_position,-6.0 if is_magazine else -12.0)

func _physics_process(dt: float) -> void:
    remaining = maxf(0.0,remaining-dt)
    if remaining>0.0:
        return
    if is_magazine:
        queue_free()
        return
    visible = false
    collision_layer = 0
    collision_mask = 0
    freeze = true
    set_physics_process(false)
