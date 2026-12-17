extends Control
## Optical overlay. Read telemetry from the walker, never move the camera
## or change a contact from the display. Coordinates use a 1440 × 810 frame.
const CYAN := Color("#4EF2E8")
const AMBER := Color("#FFB84D")
const RED := Color("#FF4A4A")
const WHITE := Color("#DDFBFF")
const FAINT := Color("#95C6CE")
const INK := Color("#041823")
const DECK := Color(0.013,0.068,0.099,.85)
const TRIM := Color(.32,.90,.90,.54)
const LABELS := ["FL LEG","FR LEG","RL LEG","RR LEG"]
const RANGE_M := 600.0

@onready var walker := get_node_or_null("../..") as CharacterBody3D
@onready var layer := get_parent() as CanvasLayer
var camera: Camera3D
var legs: Node3D
var range_fx: Node
var station: Area3D
var structures: Array[PhysicsBody3D] = []
var locked: PhysicsBody3D
var lock_range := 0.0
var heading := 0.0
var pitch := 0.0
var bank := 0.0
var speed := 0.0
var scan_time := 0.0
var warning := ""
var warn_left := 0.0
var condition := [100,100,100,100]
var status := [CYAN,CYAN,CYAN,CYAN]
var font: Font
var bold := FontVariation.new()
var canvas := Vector2.ZERO
var scale_ui := 1.0

func _ready() -> void:
    # The HUD scene can also be previewed on its own without a controller.
    if not walker:
        hide()
        set_physics_process(false)
        return
    $"../Visor".material = $"../Visor".material.duplicate()
    camera = walker.get_node("OpticalSensor")
    legs = walker.get_node("Legs")
    range_fx = walker.get_node("RangeEffects")
    # Retain the project's logical height on wider monitors.
    if get_window().content_scale_mode==Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
        get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    font = get_theme_default_font()
    bold.base_font = font
    bold.variation_embolden = .55
    _index_arena.call_deferred()

func _index_arena() -> void:
    var scene := get_tree().current_scene
    if not scene:
        return
    station = get_tree().get_first_node_in_group("ammo_depot") as Area3D
    for node: PhysicsBody3D in scene.find_children("*","PhysicsBody3D",true,false):
        if node.is_in_group("radar_ignore"):
            continue
        var id := String(node.name)
        if node.get_parent().name=="Foundation" or "_Support" in id:
            continue
        if node!=walker and not walker.is_ancestor_of(node) and (node.collision_layer & 9):
            structures.append(node)

# Pick a visible arena marker in a narrow cone. The line check is only
# performed for plausible candidates, at ten samples per second.
func _scan() -> void:
    locked = null
    var best := cos(deg_to_rad(7.5)/float(walker.current_zoom))
    var eye := camera.global_position
    var front := -camera.global_basis.z
    for marker in structures:
        if not is_instance_valid(marker):
            continue
        var offset := marker.global_position-eye
        var distance := offset.length()
        if distance<1.6 or distance>RANGE_M:
            continue
        var alignment := offset.dot(front)/distance
        if alignment<=best:
            continue
        var query := PhysicsRayQueryParameters3D.create(eye,marker.global_position,9)
        var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
        if not hit.is_empty() and hit.collider!=marker:
            continue
        locked = marker
        lock_range = distance
        best = alignment

func _physics_process(dt: float) -> void:
    var visor := $"../Visor".material as ShaderMaterial
    visor.set_shader_parameter("dash_pulse",walker.dash_pulse if layer.visible else 0.0)
    visor.set_shader_parameter("speed_ratio",walker.optical_speed if layer.visible else 0.0)
    visor.set_shader_parameter("drift_intensity",walker.optical_slip if layer.visible else 0.0)
    if not layer.visible:
        scan_time = 0.0
        warn_left = 0.0
        return
    var up: Vector3 = walker.gravity_up
    var nose := -camera.global_basis.z
    var axis := camera.global_basis.x
    var ground_track := -walker.global_basis.z.slide(up)
    if ground_track.length_squared()>.001:
        heading = wrapf(rad_to_deg(atan2(ground_track.x,-ground_track.z)),0.0,360.0)
    pitch = rad_to_deg(asin(clampf(nose.dot(up),-1.0,1.0)))
    bank = atan2(axis.dot(up),camera.global_basis.y.dot(up))
    speed = walker.velocity.length()*3.6
    scan_time -= dt
    if scan_time<=0.0:
        _scan()
        scan_time = .10
    warn_left = maxf(0.0,warn_left-dt)
    var worst := .89
    for i in 4:
        var leg = legs.limbs[i]
        var foot: Vector3 = leg.foot.global_position
        var ratio: float = foot.distance_to(legs.hip_world(leg))/leg.span
        var loaded: bool = leg.grounded and walker.adhesion_active
        var strain := smoothstep(.67,.92,ratio)
        var high := strain>.32 or not loaded
        condition[i] = roundi(100.0-strain*43.0-(0.0 if loaded else 10.0))
        status[i] = AMBER if high else CYAN
        if ratio>.89 and walker.adhesion_active:
            status[i] = RED if sin(walker.clock*19.0)>.0 else Color("#FF9494")
            if ratio>worst:
                worst = ratio
                warning = "ACTUATOR STRAIN  /  "+LABELS[i]
                warn_left = .75
    if not walker.adhesion_active and (walker.last_surface_normal.dot(up)<.74 or not walker.edge_slide.is_zero_approx()):
        warning = "ADHESION LOST"
        warn_left = 1.0
    queue_redraw()

func _text(at: Vector2,copy: String,px: int,color: Color,center: bool = false,heavy: bool = false,outline: bool = false) -> void:
    var face: Font = bold if heavy else font
    if center:
        at.x -= face.get_string_size(copy,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
    at = at.round()
    if outline:
        draw_string_outline(face,at,copy,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,INK)
    draw_string(face,at,copy,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _line(a: Vector2,b: Vector2,tint: Color = CYAN,weight: float = 1.5) -> void:
    draw_line(a,b,tint,weight,true)

func _lit(a: Vector2,b: Vector2,weight: float = 1.7,tint: Color = CYAN) -> void:
    _line(a,b,Color(INK,.78),weight+2.6)
    _line(a,b,tint,weight)

func _plate(at: Vector2,w: float,h: float,tint: Color = TRIM,fill: Color = DECK) -> void:
    var pts := PackedVector2Array([at+Vector2(0,10),at+Vector2(10,0),at+Vector2(w,0),
            at+Vector2(w,h-10),at+Vector2(w-10,h),at+Vector2(0,h),at+Vector2(0,10)])
    draw_colored_polygon(pts,fill)
    draw_polyline(pts,tint,1.3,true)
    _line(at+Vector2(11,0),at+Vector2(39,0),tint,3.4)

func _bar(at: Vector2,w: float,h: float,amount: float,tint: Color,count: int = 20) -> void:
    var unit := w/count
    for i in count:
        draw_rect(Rect2(at+Vector2(unit*i,0),Vector2(unit-2,h)),tint if i<roundi(count*amount) else Color(FAINT,.24))

func _draw() -> void:
    if size.x<1.0 or size.y<1.0:
        return
    scale_ui = minf(size.x/1440.0,size.y/810.0)
    canvas = size/scale_ui
    draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_ui)
    draw_rect(Rect2(Vector2.ZERO,canvas),Color(.01,.08,.13,.09))
    _frame()
    _sight()
    _marker()
    _compass()
    _port()
    _starboard()
    var service: bool = range_fx.resupply_left>0.0
    if service or range_fx.dry_left>0.0:
        var origin := Vector2(canvas.x*.5-184,canvas.y-124)
        var tint := CYAN if service else AMBER
        _plate(origin,368,57,tint)
        _text(origin+Vector2(184,28),"RESUPPLYING 57MM MAG..." if service else "MAG EMPTY // RESUPPLY AT DEPOT",17,tint,true,true)
        _bar(origin+Vector2(17,39),334,6,1.0-range_fx.resupply_left/range_fx.resupply_time if service else range_fx.dry_left/1.2,tint)

func _frame() -> void:
    for side: float in [-1,1]:
        for end: float in [-1,1]:
            var corner := canvas*.5+(canvas*.5-Vector2(18,18))*Vector2(side,end)
            var dx := Vector2(-side,0)
            var dy := Vector2(0,-end)
            _lit(corner,corner+dx*54,2.4)
            _lit(corner,corner+dy*54,2.4)
            _line(corner+dx*54,corner+dx*267,TRIM)
            _line(corner+dy*54,corner+dy*(canvas.y*.43),TRIM)
            for i in 5:
                var p := corner+dx*(282+i*11)
                _line(p,p+dx*6+dy*9,TRIM,4.0)
    var at := Vector2(canvas.x*.5,canvas.y-34)
    for s: float in [-1,1]:
        _lit(at+Vector2(s*13,0),at+Vector2(s*60,0))
        _lit(at+Vector2(s*60,0),at+Vector2(s*72,12))
    draw_circle(at,3,CYAN)

func _compass() -> void:
    var cx := canvas.x*.5
    _plate(Vector2(cx-330,18),660,65,TRIM,Color(INK,.81))
    for tick in range(-39,40):
        var value := floori(heading/2)*2+tick*2
        var x := cx+(value-heading)*4.3
        if absf(x-cx)>312:
            continue
        var major := value%10==0
        _line(Vector2(x,26),Vector2(x,45 if major else 36),CYAN if major else FAINT,2.0 if major else 1.2)
        if value%20==0 and absf(x-cx)>68 and absf(x-cx)<303:
            _text(Vector2(x,68),"%03d°"%posmod(value,360),16,WHITE,true)
    _plate(Vector2(cx-43,34),86,43,CYAN,INK)
    _text(Vector2(cx,65),"%03d°"%posmod(roundi(heading),360),25,CYAN,true,true)
    draw_colored_polygon(PackedVector2Array([Vector2(cx-6,19),Vector2(cx+6,19),Vector2(cx,29)]),CYAN)
    var active := warn_left>0
    var tint := AMBER if active or walker.is_drifting else CYAN
    _plate(Vector2(cx-169,93),338,44,tint,Color(INK,.9))
    var system := "SYSTEM READY"
    if walker.anchor_locked or walker.lock_requested:
        system = "FOOT LOCK" if walker.anchor_locked else "SEATING"
    var banner := "COMBAT MODE  //  "+("CAUTION" if active else system)
    _text(Vector2(cx,118),"DRIFT SLIP // TRACTION LOSS" if walker.is_drifting else banner,17,tint,true,true)
    _bar(Vector2(cx-153,125),308,4,1.0,tint,36)
    if active:
        var at := Vector2(canvas.x-362,44)
        _plate(at,328,52,RED,Color(.25,.02,.025,.89))
        draw_colored_polygon(PackedVector2Array([at+Vector2(24,10),at+Vector2(9,39),at+Vector2(39,39)]),AMBER)
        _text(at+Vector2(24,35),"!",19,INK,true,true)
        _text(at+Vector2(51,21),"WARNING",14,RED,false,true)
        _text(at+Vector2(51,41),warning,16,WHITE,false,true)

func _port() -> void:
    var radar := Vector2(175,canvas.y-335)
    var speed_top := radar+Vector2(-63,-315)
    _plate(speed_top,171,161)
    _text(speed_top+Vector2(16,28),"DRIFT" if walker.is_drifting else "SPEED",16,AMBER if walker.is_drifting else FAINT,false,true)
    _text(speed_top+Vector2(15,86),"%02d"%roundi(speed),54,WHITE,false,true)
    _text(speed_top+Vector2(18,112),"km/h",18,CYAN)
    var v := clampf(speed/(float(walker.sprint_speed)*3.6),0.0,1.0)
    for i in 16:
        var tint := AMBER if i>12 else CYAN
        draw_rect(Rect2(speed_top+Vector2(115,142-i*8.5),Vector2(37,6)),tint if i<roundi(v*16) else Color(FAINT,.24))
    _bar(speed_top+Vector2(17,135),82,9,v,CYAN,10)
    _radar(radar)
    var lower := Vector2(40,canvas.y-162)
    for i in 2:
        var row := lower+Vector2(0,i*40)
        var state: String = walker.grapple.label(i)
        var deployed := state.begins_with("DEPLOYED")
        var tint := AMBER if deployed else CYAN
        _plate(row,400 if deployed else 285,34,tint if deployed else TRIM)
        _text(row+Vector2(14,23),"WIRE ANCHOR "+("L" if i==0 else "R"),15,CYAN)
        _text(row+Vector2(158,23),state,15,tint,false,true)
    lower.y += 80
    var ready_now: bool = walker.dash_left<=0.0
    var tone := CYAN if ready_now else AMBER
    _plate(lower,285,48)
    _text(lower+Vector2(14,22),"THRUST DASH:",15,WHITE)
    _text(lower+Vector2(184,22),"READY" if ready_now else "%.1f s"%walker.dash_left,16,tone,false,true)
    _bar(lower+Vector2(15,30),257,8,1.0-walker.dash_left/walker.drift_dash_cooldown,tone)

func _radar(c: Vector2) -> void:
    var r := 114.0
    draw_circle(c,r+5,Color(INK,.87),true,-1,true)
    for i in range(1,5):
        draw_arc(c,r*i/4,0,TAU,92,CYAN if i==4 else Color(TRIM,.58),1.6 if i==4 else 1.0,true)
    for i in 36:
        var v := Vector2.UP.rotated(i*TAU/36)
        _line(c+v*(r-5),c+v*(r+3),TRIM)
        if i%9==0:
            _line(c+v*9,c+v*(r+7),TRIM)
    var sector := PackedVector2Array([c])
    for i in range(-18,19):
        sector.append(c+Vector2.UP.rotated(i*.042)*r)
    draw_colored_polygon(sector,Color(CYAN,.12))
    var north := Vector2.UP.rotated(-deg_to_rad(heading))
    _text(c+north*(r-14)+Vector2(0,5),"N",14,WHITE,true,true,true)
    # A logarithmic scale separates nearby structures in the compact arena.
    var occupied := {}
    for marker in structures:
        if not is_instance_valid(marker):
            continue
        var world := marker.global_position-walker.global_position
        var delta := Vector2(world.x,world.z).rotated(-deg_to_rad(heading))
        var d := delta.length()
        if d<.6 or d>RANGE_M:
            continue
        var p := c+delta.normalized()*r*log(1.0+d)/log(1.0+RANGE_M)
        var cell := Vector2i((p-c)/8.0)
        if marker==locked:
            draw_arc(p,7,0,TAU,24,AMBER,2,true)
        elif occupied.has(cell):
            continue
        occupied[cell] = true
        draw_circle(p,3.8 if marker==locked else 2.45,AMBER if marker==locked else Color(CYAN,.84),true,-1,true)
    if is_instance_valid(station):
        var offset := station.global_position-walker.global_position
        var bearing := Vector2(offset.x,offset.z).rotated(-deg_to_rad(heading))
        var distance := clampf(r*log(1.0+bearing.length())/log(1.0+RANGE_M),22.0,r-10.0)
        var icon := c+(bearing.normalized() if bearing.length()>.1 else Vector2.RIGHT)*distance
        var diamond := PackedVector2Array([icon+Vector2.UP*11,icon+Vector2.RIGHT*11,icon+Vector2.DOWN*11,icon+Vector2.LEFT*11,icon+Vector2.UP*11])
        draw_colored_polygon(diamond.slice(0,4),INK)
        draw_polyline(diamond,AMBER,2.4,true)
        for col in [-3,0,3]:
            _line(icon+Vector2(col,3),icon+Vector2(col,-4),CYAN,1.8)
        _text(icon+Vector2(0,-15),"57",12,AMBER,true,true,true)
    draw_colored_polygon(PackedVector2Array([c+Vector2(0,-13),c+Vector2(10,11),c+Vector2(0,7),c+Vector2(-10,11)]),WHITE)
    _text(c+Vector2(0,55),"UNDERTAKER",14,WHITE,true,true,true)
    _text(c+Vector2(0,71),"(PLAYER)",13,CYAN,true,false,true)
    _text(c+Vector2(0,143),"RANGE  600 m",15,WHITE,true,true,true)

func _starboard() -> void:
    var x := canvas.x-331.0
    var top := Vector2(x,canvas.y-661)
    _plate(top,293,88)
    _text(top+Vector2(15,26),"PROCESSOR",14,FAINT)
    _text(top+Vector2(122,26),"UNDERTAKER",18,WHITE,false,true)
    _text(top+Vector2(15,50),"SPEARHEAD SQUADRON",16,WHITE)
    _text(top+Vector2(15,73),"COMMS  /  ENCRYPTED",15,CYAN)
    _line(top+Vector2(246,69),top+Vector2(246,65),CYAN,4)
    for i in 4:
        _line(top+Vector2(253+i*7,69),top+Vector2(253+i*7,62-i*3),CYAN,4)
    var center := top+Vector2(146,211)
    _plate(center-Vector2(146,111),293,222)
    _matrix(center)
    var base := Vector2(x,canvas.y-321)
    var charging: bool = range_fx.resupply_left>0.0
    var empty: bool = range_fx.ammo<=0
    var available: bool = not empty and not charging and range_fx.cooldown_left<=0.0
    var amount: float = 1.0-range_fx.resupply_left/range_fx.resupply_time if charging else (0.0 if empty else 1.0-range_fx.cooldown_left/range_fx.cooldown)
    _plate(base,293,110)
    _text(base+Vector2(14,27),"57mm L/75 SMOOTHBORE GUN",16,WHITE,false,true)
    _text(base+Vector2(15,52),"SHELL   /   APFSDS",15,FAINT)
    _text(base+Vector2(15,84),"AMMO",15,WHITE)
    _text(base+Vector2(84,86),"%02d"%range_fx.ammo,28,AMBER if charging or empty else CYAN,false,true)
    _text(base+Vector2(127,85),"/ %02d"%range_fx.max_ammo,18,WHITE)
    var dial := base+Vector2(249,70)
    draw_arc(dial,26,-PI*.5,PI*1.5,50,TRIM,2,true)
    draw_arc(dial,22,-PI*.5,-PI*.5+TAU*maxf(.001,amount),42,CYAN if available else AMBER,4,true)
    if available:
        _line(dial+Vector2(-8,0),dial+Vector2(-2,6),CYAN,3)
        _line(dial+Vector2(-2,6),dial+Vector2(10,-7),CYAN,3)
    else:
        _bar(base+Vector2(15,96),141,6,amount,AMBER,16)
    _text(base+Vector2(165,96),"READY" if available else ("FILL" if charging else ("EMPTY" if empty else "CYCLE")),13,CYAN if available else AMBER,false,true)
    base.y += 120
    for i in 2:
        var pos := base+Vector2(0,44*i)
        _plate(pos,293,37)
        _text(pos+Vector2(15,25),"7.62mm HMG" if i==0 else "HF BLADES",16,WHITE)
        _text(pos+Vector2(183,25),"320 / 500" if i==0 else "READY",16,CYAN,false,true)
    base.y += 91
    _plate(base,293,76)
    for i in 2:
        var row := base+Vector2(14,28+29*i)
        _text(row,"CHASSIS INTEGRITY" if i==0 else "BATTERY CELL",14,WHITE)
        _text(row+Vector2(148,0),"92%" if i==0 else "88%",14,CYAN,false,true)
        _bar(row+Vector2(186,-11),82,11,.92 if i==0 else .88,CYAN,12)

func _matrix(c: Vector2) -> void:
    # Paired outlines, hinge circles, segmented spine and optic.
    for i in 4:
        var sign_x := -1.0 if i%2==0 else 1.0
        var sign_y := -1.0 if i<2 else 1.0
        var axis := Vector2(sign_x,sign_y)
        var tint: Color = status[i]
        var hip := c+Vector2(16,19)*axis
        var knee := c+Vector2(46,39)*axis
        var pad := c+Vector2(65,81)*axis
        _line(hip,knee,tint,10)
        _line(hip,knee,INK,5)
        _line(knee,pad,tint,7)
        _line(knee,pad,INK,3)
        _line(knee+Vector2(4*sign_x,-2*sign_y),pad+Vector2(1,0),tint,1.4)
        for point: Vector2 in [hip,knee,pad]:
            draw_circle(point,6,INK,true,-1,true)
            draw_arc(point,5,0,TAU,20,tint,2,true)
            draw_circle(point,2,tint)
        _line(pad+Vector2(-6,3),pad+Vector2(6,-3),tint,3.4)
        var tag := c+Vector2(106*sign_x,75*sign_y)
        _text(tag-Vector2(0,3),LABELS[i],15,WHITE,true)
        _text(tag+Vector2(0,19),"%d%%"%condition[i],18,tint,true,true)
    var outline := PackedVector2Array()
    for p: Vector2 in [Vector2(0,-48),Vector2(12,-33),Vector2(20,-19),Vector2(20,25),Vector2(11,38),Vector2(-11,38),Vector2(-20,25),Vector2(-20,-19),Vector2(-12,-33),Vector2(0,-48)]:
        outline.append(c+p)
    draw_colored_polygon(outline,Color(CYAN,.18))
    draw_polyline(outline,CYAN,1.8,true)
    for side: float in [-1,1]:
        _line(c+Vector2(side*9,-31),c+Vector2(side*9,33),CYAN)
        _line(c+Vector2(side*14,-20),c+Vector2(side*14,22),TRIM,3.0)
    draw_rect(Rect2(c-Vector2(3,87),Vector2(6,103)),CYAN,false,1.7)
    draw_rect(Rect2(c-Vector2(8,15),Vector2(16,69)),CYAN,false,2.0)
    for s: float in [-1,1]:
        var shoulder := c+Vector2(s*30,-23)
        _line(shoulder,shoulder+Vector2(s*7,8),TRIM,3)
        _line(shoulder+Vector2(s*7,8),c+Vector2(s*36,18),TRIM,3)
        _line(c+Vector2(s*36,18),c+Vector2(s*24,26),TRIM,3)
        _line(c+Vector2(s*10,-34),c+Vector2(s*15,-69),CYAN,2)
    draw_circle(c-Vector2(0,44),4,AMBER)
    for i in 4:
        _line(c+Vector2(-6,22+i*6),c+Vector2(6,22+i*6),CYAN)

func _sight() -> void:
    var center := canvas*.5
    # The reference horizon rolls opposite the sensor. Clip the scrolling
    # scale to its two side windows, including on steep climbs and rolls.
    var half_height := minf(353.0,352*absf(sin(bank))+163*absf(cos(bank)))
    var clearance := minf(1.0,(center.y-152)/half_height)
    draw_set_transform(center*scale_ui,bank,Vector2.ONE*scale_ui*clearance)
    for side: float in [-1,1]:
        var x := 248.0*side
        for i in range(-90,91,2):
            var y := (pitch-i)*7.0
            if absf(y)>163.0:
                continue
            var big := (i%10)==0
            _lit(Vector2(x,y),Vector2(x+side*(20.0 if big else 9.0),y),1.6 if big else 1.0)
            if big:
                _text(Vector2(x+46*side,y+6),("%+d°"%i) if i!=0 else "0°",16,WHITE,true,false,true)
        var a := 0.0 if side>0.0 else PI
        for s: float in [-1,1]:
            var begin := a+s*.025
            var end := a+s*.46
            draw_arc(Vector2.ZERO,348.0,begin,end,30,Color(INK,.7),4,true)
            draw_arc(Vector2.ZERO,348.0,begin,end,30,TRIM,2,true)
        _lit(Vector2(x-side*9,0),Vector2(x-side*33,0),2.3)
    draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_ui)
    var zoom: float = walker.current_zoom
    var gap: float = 22.0*range_fx.pulse+range_fx.spread*180.0
    var title := center+Vector2(-86,194)
    _plate(title,172,35)
    _text(title+Vector2(86,24),"OPTICS  /  %.1fx"%zoom,16,CYAN,true,true)
    if zoom>1.03:
        var radius := 99.0-29.0*log(zoom)/log(30.0)
        for sx: float in [-1,1]:
            for sy: float in [-1,1]:
                var corner := center+Vector2(sx,sy)*radius
                _lit(corner,corner-Vector2(15*sx,0))
                _lit(corner,corner-Vector2(0,15*sy))
    for i in 4:
        var axis := Vector2.RIGHT.rotated(i*PI*.5)
        var cross := axis.orthogonal()
        var a := i*PI*.5
        draw_arc(center,54+gap,a+.16,a+PI*.5-.16,32,Color(INK,.82),4.5,true)
        draw_arc(center,54+gap,a+.16,a+PI*.5-.16,32,WHITE,1.8,true)
        _lit(center+axis*(16+gap),center+axis*(39+gap))
        _lit(center+axis*60,center+axis*149,1.5)
        for j in 7:
            var p := center+axis*(76+j*12)
            var half_tick := cross*(9 if j%3==0 else 4)
            _lit(p-half_tick,p+half_tick,1.4)
        var edge := center+axis*156
        _lit(edge-cross*15,edge+cross*15,2)
    draw_arc(center,11,0,TAU,32,INK,4,true)
    draw_arc(center,11,0,TAU,32,CYAN,1.7,true)
    draw_circle(center,3.8,INK)
    draw_circle(center,2.4,WHITE)

func _marker() -> void:
    if not is_instance_valid(locked) or camera.is_position_behind(locked.global_position):
        return
    var c := camera.unproject_position(locked.global_position)/scale_ui
    if c.distance_to(canvas*.5)>canvas.y*.15:
        return
    var extent := clampf(396.0/maxf(1,lock_range),26.0,48.0)
    for sx: float in [-1,1]:
        for sy: float in [-1,1]:
            var p := c+Vector2(sx,sy)*extent
            _lit(p,p-Vector2(sx*14,0),2.6,AMBER)
            _lit(p,p-Vector2(0,sy*14),2.6,AMBER)
    var label := c+Vector2(extent+14,-extent-12)
    if absf(label.y-canvas.y*.5)<64:
        label.y = canvas.y*.5-99
    _text(label,"LOCK  /  %s"%String(locked.name).replace("_"," ").to_upper(),14,AMBER,false,true,true)
    _text(label+Vector2(0,19),"%05.1f m"%lock_range,15,WHITE,false,true,true)
