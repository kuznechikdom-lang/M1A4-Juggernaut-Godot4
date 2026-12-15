@tool
extends Node3D
## East annex. Child geometry is generated in the editor and at runtime.
## Coordinates below are in arena metres. The old course ends at X = 44.
const GRID = preload("res://shaders/tactical_surface.gdshader")
const TEAL := Color("#4ce7d7")
const AMBER := Color("#ffb241")
const IVORY := Color("#e0eef0")
const NAVY := Color("#102938")
const CORAL := Color("#ff6352")
var solids := {}
var asphalt: ShaderMaterial
var concrete: ShaderMaterial

func _ready() -> void:
    # Open only the two east curb spans leading onto the new apron.
    for path in ["../Course/Foundation/CurbZ1_4","../Course/Foundation/CurbZ1_5"]:
        var curb := get_node_or_null(path) as StaticBody3D
        if curb:
            curb.visible = false
            curb.collision_layer = 0
            curb.collision_mask = 0
    asphalt = _grid(Color("#303b47"),.055,.15)
    concrete = _grid(Color("#8c9da1"),.20,.08)
    _entrance()
    _dunes()
    _skidpad()
    _ascent()
    _gallery()
    _perimeter()
    _motes()

func _grid(color: Color,weight: float,grain: float) -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    mat.shader = GRID
    mat.set_shader_parameter("paint",color)
    mat.set_shader_parameter("grid_weight",weight)
    mat.set_shader_parameter("grain",grain)
    return mat

func _paint(color: Color,lit: bool = false) -> StandardMaterial3D:
    var key := color.to_html()+str(lit)
    if not solids.has(key):
        var mat := StandardMaterial3D.new()
        mat.albedo_color = color
        mat.roughness = .61
        mat.emission_enabled = lit
        mat.emission = color
        mat.emission_energy_multiplier = 1.8
        solids[key] = mat
    return solids[key]

func _visual(parent: Node3D,mesh: Mesh,pos: Vector3,mat: Material) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.mesh = mesh
    node.material_override = mat
    node.position = pos
    parent.add_child(node)
    return node

func _block(parent: Node3D,pos: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
    var shape := BoxMesh.new()
    shape.size = size
    return _visual(parent,shape,pos,mat)

func _mark(pos: Vector3,size: Vector3,color: Color,heading: float = 0.0,lit: bool = false) -> MeshInstance3D:
    var mesh := _block(self,pos,size,_paint(color,lit))
    mesh.rotation.y = heading
    mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return mesh

func _collider(body: CollisionObject3D,shape: Shape3D) -> void:
    var col := CollisionShape3D.new()
    col.shape = shape
    body.add_child(col)

func _platform(id: String,pos: Vector3,size: Vector3,mat: Material,kind: String = "concrete",climbable: bool = false) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = id
    body.position = pos
    body.set_meta("surface_type",kind)
    body.add_to_group(kind)
    if climbable:
        body.add_to_group("climbable")
    else:
        body.add_to_group("radar_ignore")
    add_child(body)
    _block(body,Vector3.ZERO,size,mat)
    var box := BoxShape3D.new()
    box.size = size
    _collider(body,box)
    return body

func _label(words: String,pos: Vector3,meters: float,color: Color,flat: bool = true,heading: float = 0.0) -> void:
    var sign_node := Label3D.new()
    sign_node.text = words
    sign_node.font_size = 100
    sign_node.pixel_size = meters/100.0
    sign_node.modulate = color
    sign_node.outline_size = 0
    sign_node.double_sided = false
    sign_node.position = pos
    sign_node.basis = Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,-PI*.5 if flat else 0.0)
    add_child(sign_node)

func _entrance() -> void:
    _platform("EastApron",Vector3(128,-.4,22),Vector3(168,.8,28),concrete)
    for z: float in [12.4,34.8]:
        _mark(Vector3(128,.012,z),Vector3(167,.02,.14),IVORY)
    for i in 28:
        _mark(Vector3(46+i*6,.018,29.1),Vector3(3.2,.018,.12),AMBER)
    _label("06 – 09    /    EAST    >>>",Vector3(13,.035,29.3),1.0,NAVY)
    for i in 6:
        for side: float in [-1,1]:
            _mark(Vector3(23+i*3,.025,29.3+side*.6),Vector3(1.6,.02,.19),NAVY,side*.8)
    for z: float in [21.5,35.5]:
        _platform("GatePost",Vector3(49,3.8,z),Vector3(.68,7.6,.76),_paint(NAVY))
        _mark(Vector3(48.65,4.0,z),Vector3(.07,6.0,.22),TEAL,0,true)
    _platform("EastGate",Vector3(49,7.55,28.5),Vector3(.78,1.92,14.76),_paint(NAVY))
    _mark(Vector3(48.57,6.7,28.5),Vector3(.04,.08,14.4),TEAL,0,true)
    _label("XM2    /    EAST PROVING GROUND",Vector3(48.54,7.66,28.5),.74,IVORY,false,-PI*.5)
    for row in [[62,"06   /   SAND",AMBER],[115,"07   /   DRIFT",TEAL],[166,"08   /   LAUNCH",CORAL],[197,"09   /   RANGE",IVORY]]:
        var x: float = row[0]
        _mark(Vector3(x,.018,9.95),Vector3(20,.03,3.4),NAVY)
        _mark(Vector3(x-9.2,.04,9.95),Vector3(.46,.02,3.2),row[2])
        _label(row[1],Vector3(x,.055,9.95),1.75,row[2])
        for i in 3:
            _mark(Vector3(x+8+i*.55,.047,9.95),Vector3(.2,.015,2.1),row[2],.32)
        _label("↑",Vector3(x,.028,13.8),2.65,NAVY)

func _sand_point(i: int,j: int) -> Vector3:
    var x := 44.0+i
    var z := 8.0-j
    var edge := smoothstep(0,4,min(i,36-i))*smoothstep(3,10,j)*smoothstep(0,5,104-j)
    var h := edge*(.34+.23*sin(z*.51+.9*sin(x*.32))+.105*cos(x*.59+z*.65))
    return Vector3(x,h,z)

func _dunes() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for j in 104:
        for i in 36:
            var a := _sand_point(i,j)
            var b := _sand_point(i+1,j)
            var c := _sand_point(i,j+1)
            var d := _sand_point(i+1,j+1)
            for v: Vector3 in [a,c,b,b,c,d]:
                st.add_vertex(v)
    st.index()
    st.generate_normals()
    var mesh := st.commit()
    var sand := StaticBody3D.new()
    sand.name = "SandDunes"
    sand.set_meta("surface_type","sand")
    sand.add_to_group("sand")
    sand.add_to_group("radar_ignore")
    add_child(sand)
    _visual(sand,mesh,Vector3.ZERO,_grid(Color("#cf9e5e"),.06,.22))
    _collider(sand,mesh.create_trimesh_shape())
    for i in 10:
        for x: float in [45,79]:
            var post := Vector3(x,.93,2-i*10)
            _platform("SandPost",post,Vector3(.34,2.1,.34),_paint(NAVY))
            _mark(post+Vector3.UP*.74,Vector3(.37,.27,.37),AMBER,0,true)
    _label("OFF-ROAD    //    100 M",Vector3(62,.03,5),1.28,NAVY)

func _ring(c: Vector3,r: float,dashes: int,tint: Color) -> void:
    # One draw batch per painted circle, including the dashed markings.
    var stripe := BoxMesh.new()
    stripe.size = Vector3(TAU*r/96+.035,.016,.155)
    stripe.material = _paint(tint)
    var batch := MultiMesh.new()
    batch.transform_format = MultiMesh.TRANSFORM_3D
    batch.mesh = stripe
    batch.instance_count = 96
    var index := 0
    for i in 96:
        if dashes>0 and i%dashes==0:
            continue
        var a := TAU*i/96.0
        batch.set_instance_transform(index,Transform3D(Basis(Vector3.UP,a),Vector3(sin(a),0,cos(a))*r))
        index += 1
    batch.visible_instance_count = index
    var paint := MultiMeshInstance3D.new()
    paint.multimesh = batch
    paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    paint.position = c
    add_child(paint)

func _skidpad() -> void:
    _platform("Skidpad",Vector3(115,-.41,-44),Vector3(70,.82,104),asphalt,"asphalt")
    for x: float in [81.5,148.5]:
        _mark(Vector3(x,.018,-44),Vector3(.18,.018,103),TEAL)
    for z: float in [-20,-68]:
        var at := Vector3(115,.012,z)
        _ring(at,15,0,IVORY)
        _ring(at,20,3,AMBER)
        _ring(at,24,0,TEAL)
        _ring(at,9,2,TEAL)
        _label("XM2",at+Vector3.UP*.008,4.1,IVORY)
        _label("SKIDPAD   /   60",at+Vector3(0,.008,3.9),1.04,TEAL)
    for i in 16:
        for x: float in [85,145]:
            _mark(Vector3(x,.015,4-i*6.2),Vector3(.14,.02,3),IVORY)
    for j in 16:
        _mark(Vector3(88+j*3.6,.02,-93),Vector3(3.6,.03,.64),IVORY if j%2==0 else CORAL)

func _slope(id: String,x: float,width: float,z: float,length: float,low: float,high: float,mat: Material) -> void:
    var angle := atan2(high-low,length)
    var normal := Vector3.UP.rotated(Vector3.RIGHT,angle)
    var p := Vector3(x,(low+high)*.5,z-length*.5)
    var platform := _platform(id,p-normal*.16,Vector3(width,.32,length/cos(angle)),mat)
    platform.rotation.x = angle
    for side: float in [-1,1]:
        _block(platform,Vector3(side*(width*.5-.4),.178,0),Vector3(.16,.024,length/cos(angle)),_paint(IVORY))

func _ascent() -> void:
    _platform("BoostFloor",Vector3(166,-.38,-44),Vector3(32,.76,104),concrete)
    var runway := _grid(Color("#2978aa"),.19,.06)
    for i in 12:
        var a := float(i)/12
        var b := float(i+1)/12
        _slope("LaunchCurve_%02d"%i,166,19,-8-i,1.0,2.4*a*a,2.4*b*b,runway)
    for i in 3:
        for side: float in [-1,1]:
            _mark(Vector3(166+side*1.65,.03,2-3*i),Vector3(4.0,.03,.35),CORAL,-side*.56)
    _platform("VerticalCatch",Vector3(166,8,-36.5),Vector3(28,16,1),_grid(Color("#214860"),.35,.05),"concrete",true)
    _platform("InvertedCatch",Vector3(166,8.35,-30),Vector3(26,.7,12),runway,"concrete",true)
    _label("08   /   ADHESION",Vector3(166,11.8,-35.96),1.85,IVORY,false)
    _label("INVERT",Vector3(166,8.34,-23.96),.62,IVORY,false)
    for side: float in [-1,1]:
        var x := 166+side*11.7
        _mark(Vector3(x,8.01,-29.97),Vector3(.18,.08,12.15),AMBER,0,true)
        _mark(Vector3(x,4,-35.99),Vector3(.18,8,.08),AMBER,0,true)
        _mark(Vector3(x,12.35,-35.99),Vector3(.18,7.3,.08),AMBER,0,true)
        for i in 7:
            _mark(Vector3(x-side*.58,i+1,-35.96),Vector3(1,.08,.07),IVORY)
    _mark(Vector3(166,8.12,-23.98),Vector3(26,.075,.05),CORAL,0,true)
    _platform("RunOut",Vector3(166,3,-90),Vector3(28,6,.82),_paint(NAVY))
    _label("RETURN",Vector3(166,3,-89.55),2.1,TEAL,false)

func _gallery() -> void:
    _platform("GalleryBase",Vector3(197,-.46,-106),Vector3(30,.92,228),concrete)
    _slope("GalleryRise",197,24,8,12,0,2,_paint(NAVY))
    _platform("ObservationDeck",Vector3(197,1,-11),Vector3(24,2,14),_grid(Color("#36475a"),.24,.1))
    _mark(Vector3(197,2.018,-10),Vector3(23,.025,.13),TEAL)
    _label("09    //    OPTICAL RANGE",Vector3(197,2.035,-14),1.15,IVORY)
    for x: float in [185.8,208.2]:
        for j in 5:
            var h := 3.5+j*.7
            var point := Vector3(x,h*.5,-22-7*j)
            _platform("LightColumn",point,Vector3(1.45,h,1.45),_grid(Color("#1e384b"),.35,.03))
            _mark(point+Vector3(0,0,.74),Vector3(.32,h*.8,.08),AMBER if j%2 else TEAL,0,true)
            _mark(point+Vector3.UP*(h*.5),Vector3(1.55,.18,1.55),IVORY,0,true)
    for i in 4:
        var dist := (i+1)*50
        var offset: float = [-8.0,8.0,-4.5,4.5][i]
        var z := -10.0-sqrt(float(dist*dist)-offset*offset)
        var at := Vector3(197+offset,2.62,z)
        var prop := RigidBody3D.new()
        prop.name = "Plate_%03d_m"%dist
        prop.position = at
        prop.mass = 2.8
        prop.collision_layer = 8
        prop.collision_mask = 1|4|8
        add_child(prop)
        prop.add_to_group("range_prop")
        var box := BoxShape3D.new()
        box.size = Vector3(4.8,5.2,.64)
        _collider(prop,box)
        _block(prop,Vector3.ZERO,box.size,_paint(NAVY))
        for ring in 4:
            var width := 4.12-ring*.98
            _block(prop,Vector3(0,0,.33+.018*ring),Vector3(width,width,.024),_paint(CORAL if ring%2==0 else IVORY))
        _mark(Vector3(at.x,.02,z+6),Vector3(6,.03,.24),CORAL)
        _label("%03d M"%dist,Vector3(at.x,.04,z+8),1.12,NAVY)
    _platform("Backdrop",Vector3(197,4,-218),Vector3(29,8,.8),_grid(Color("#304559"),.2,.1))
    _label("09    /    END",Vector3(197,6,-217.55),1.35,IVORY,false)
    for x: float in [183.2,210.8]:
        _mark(Vector3(x,.02,-118),Vector3(.21,.02,198),AMBER)

func _perimeter() -> void:
    # Protect the exposed edges of the extension during a long skid.
    var outline := [Vector2(44.2,-48),Vector2(44.2,-95.8),Vector2(182.2,-95.8),
        Vector2(182.2,-219.8),Vector2(211.8,-219.8),Vector2(211.8,35.8),Vector2(49.4,35.8)]
    for i in outline.size()-1:
        var a: Vector2 = outline[i]
        var b: Vector2 = outline[i+1]
        var center := (a+b)*.5
        var span := (a-b).abs()+Vector2.ONE*.38
        var rail := _platform("Rail_%02d"%i,Vector3(center.x,.53,center.y),Vector3(span.x,1.06,span.y),_paint(NAVY))
        _block(rail,Vector3.UP*.43,Vector3(span.x+.02,.11,span.y+.02),_paint(AMBER))

func _motes() -> void:
    var particles := GPUParticles3D.new()
    particles.name = "SuspendedDust"
    particles.amount = 1900
    particles.lifetime = 9.0
    particles.preprocess = 4.0
    particles.visibility_aabb = AABB(Vector3(-148,-8,-140),Vector3(296,32,280))
    particles.position = Vector3(81,4,-37)
    particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var m := ParticleProcessMaterial.new()
    m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    m.emission_box_extents = Vector3(127,4,91)
    m.gravity = Vector3(0,-.015,0)
    m.direction = Vector3(.9,.2,.3).normalized()
    m.initial_velocity_min = .16
    m.initial_velocity_max = .65
    m.scale_min = .4
    m.scale_max = 1.0
    particles.process_material = m
    var mote := QuadMesh.new()
    mote.size = Vector2(.022,.022)
    var mat := StandardMaterial3D.new()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    mat.albedo_color = Color(.96,.88,.68,.38)
    mote.material = mat
    particles.draw_pass_1 = mote
    add_child(particles)
