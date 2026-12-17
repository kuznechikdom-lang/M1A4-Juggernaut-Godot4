extends Area3D
## Level paint and deck plates are visual only. Keep the existing floor as
## the single IK contact plane. Crates and the sign form the solid backstop.
const DECK := Color("#172939")
const RAIL := Color("#465767")
const GREEN := Color("#354746")
const WHITE := Color("#e8f4eb")
const GOLD := Color("#ffb12b")
const CYAN := Color("#41f8ef")
var finishes := {}
var lamp: OmniLight3D
var phase := 0.0

func _plate(at: Vector3,size: Vector3,tint: Color,angle := 0.0,lit := false) -> void:
    var tile := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    tile.mesh = box
    tile.position = at
    tile.rotation.y = angle
    var key := tint.to_html()+str(lit)
    if not finishes.has(key):
        var mat := StandardMaterial3D.new()
        mat.albedo_color = tint
        mat.metallic = .35
        mat.roughness = .48
        if lit:
            mat.emission_enabled = true
            mat.emission = tint
            mat.emission_energy_multiplier = 1.65
        finishes[key] = mat
    tile.material_override = finishes[key]
    if size.y<.03:
        tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(tile)

func _label(words: String,at: Vector3,pixel: float,tint: Color,on_floor := false) -> void:
    var label := Label3D.new()
    label.text = words
    label.font_size = 64
    label.pixel_size = pixel
    label.outline_size = 0
    label.modulate = tint
    label.position = at
    label.rotation = Vector3(-PI*.5 if on_floor else 0.0,PI*.5,0.0)
    add_child(label)

func _crate(at: Vector3) -> void:
    _plate(at,Vector3(.88,.56,1.52),GREEN)
    _plate(at+Vector3.UP*.205,Vector3(.925,.095,1.56),RAIL)
    for side in [-1,1]:
        _plate(at+Vector3(0,0,.54*side),Vector3(.94,.59,.092),DECK)
        _plate(at+Vector3(.476,.14,.54*side),Vector3(.024,.135,.091),GOLD)
        _plate(at+Vector3(0,0,.79*side),Vector3(.37,.08,.04),DECK)
    _label("57   //   XM2",at+Vector3(.451,-.037,0),.00235,WHITE)

func _solid(at: Vector3,size: Vector3) -> void:
    var rack := StaticBody3D.new()
    rack.add_to_group("radar_ignore")
    rack.position = at
    var c := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    c.shape = box
    rack.add_child(c)
    add_child(rack)

func _ready() -> void:
    body_entered.connect(_visit.bind(true))
    body_exited.connect(_visit.bind(false))
    _plate(Vector3.ZERO,Vector3(8,.022,7.6),DECK)
    for i in range(-2,3):
        _plate(Vector3(0,.012,i*1.27),Vector3(6.7,.005,1.245),RAIL)
    for side in [-1,1]:
        _plate(Vector3(0,.018,3.54*side),Vector3(7.86,.006,.15),GOLD)
        _plate(Vector3(0,.018,3.22*side),Vector3(6.7,.006,.043),CYAN,0,true)
        _plate(Vector3(3.83*side,.018,0),Vector3(.08,.006,6.94),CYAN,0,true)
        for i in range(-7,8):
            _plate(Vector3(3.56*side,.019,i*.422),Vector3(.29,.006,.145),GOLD,-.56)
        for x in [-2.7,2.7]:
            _plate(Vector3(x,.02,side*2.85),Vector3(.82,.006,.085),WHITE)
            _plate(Vector3(x+signf(x)*.37,.02,side*2.5),Vector3(.08,.006,.7),WHITE)
        for i in 3:
            _plate(Vector3(1.95+i*.43,.02,side*.44),Vector3(.17,.006,1.04),CYAN,.52*side,true)
        for row in 2:
            _crate(Vector3(-3.42,.321+.605*row,side*2.32))
        _solid(Vector3(-3.42,.62,side*2.32),Vector3(.94,1.24,1.58))
        _plate(Vector3(-3.7,1.32,side*1.25),Vector3(.22,2.64,.18),DECK)
        _plate(Vector3(-3.7,2.72,side*1.25),Vector3(.21,.17,.17),CYAN,0,true)
    _label("57",Vector3(-.72,.026,0),.032,GOLD,true)
    _label("A M M O    /    0 1",Vector3(.66,.026,0),.0064,WHITE,true)
    _plate(Vector3(-3.7,.71,0),Vector3(.19,1.42,2.60),DECK)
    for i in range(-2,3):
        _plate(Vector3(-3.59,.70,i*.46),Vector3(.04,1.15,.42),RAIL)
        _plate(Vector3(-3.56,1.10,i*.46),Vector3(.02,.047,.29),GOLD)
        _plate(Vector3(-3.56,.90,i*.46),Vector3(.02,.07,.17),DECK)
    _plate(Vector3(-3.7,1.98,0),Vector3(.19,1.14,2.67),DECK)
    _solid(Vector3(-3.7,1.35,0),Vector3(.22,2.7,2.68))
    _plate(Vector3(-3.58,2.46,0),Vector3(.04,.04,2.59),GOLD,0,true)
    _plate(Vector3(-3.58,1.5,0),Vector3(.04,.038,2.59),CYAN,0,true)
    _label("RESUPPLY",Vector3(-3.55,2.13,0),.0069,WHITE)
    _label("5 7   M M    /    A M M O",Vector3(-3.55,1.78,0),.0029,GOLD)
    lamp = OmniLight3D.new()
    lamp.position = Vector3(-2.87,2.4,0)
    lamp.omni_range = 5.0
    lamp.light_color = CYAN
    add_child(lamp)

func _process(dt: float) -> void:
    phase = fmod(phase+dt*3.4,TAU)
    lamp.light_energy = 2.8+1.6*sin(phase)

func _visit(body: Node3D,inside: bool) -> void:
    var ammo := body.get_node_or_null("RangeEffects")
    if ammo:
        if inside:
            ammo.enter_depot(self)
        else:
            ammo.leave_depot(self)
