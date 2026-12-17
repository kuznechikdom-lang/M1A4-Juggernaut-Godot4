extends Node
## F6 in PolishChecks.tscn. Drive the production mech at 60 Hz with real input
## events, keeping tests repeatable even when the editor window loses focus.

var arena
var b
var legs
var fx
var fails := 0
var driven_ticks := 0
const DT := 1.0/60.0

func _ready():
    start.call_deferred()

func start():
    arena = load("res://TestArena.tscn").instantiate()
    b = arena.get_node("JuggernautController")
    legs = b.get_node("Legs")
    fx = b.get_node("TraversalFX")
    add_child(arena)
    b.set_physics_process(false)
    b.set_process_unhandled_key_input(false)
    b.set_process_input(false)
    await get_tree().physics_frame
    await drift_and_dash()
    await pair_catches()
    await ammunition()
    sound_bank()
    print("COMPLETE failures=", fails)
    await get_tree().create_timer(.92).timeout
    get_tree().quit(fails)

func check(title, passed, details):
    if not passed:
        fails += 1
    print("CHECK ", title, " ok=", passed, " ", details)

func place(pt:Vector3, rot:Basis = Basis.IDENTITY):
    b._unlock()
    b.global_transform = Transform3D(rot, pt)
    b.surface_normal = rot.y
    b.up_direction = rot.y
    b.boosted_flight = false
    b.spring = Vector3.ZERO
    b.spring_rate = Vector3.ZERO
    b.weight_offset = Vector3.ZERO
    b.air_motion = Vector2.ZERO
    b.air_manual = 0.0
    b.yaw_pending = 0.0
    b.pitch_goal = 0.0
    b.aim_pitch = 0.0
    b.planar = Vector3.ZERO
    b.velocity = Vector3.ZERO
    b.windup_left = 0.0
    b.hydro_dip = 0.0
    b.speed_blend = 0.0
    b.drift_load = 0.0
    b.is_drifting = false
    b.tip_angle = Vector2.ZERO
    b.roll_progress = 1.0
    b.imbalance = 0.0
    b.detach_time = 0.0
    b.edge_slide = Vector3.ZERO
    b.adhesion_active = true
    b.air_speed = 0.0
    b.turn_input = 0.0
    b.stance_height_ratio = 0.5
    b.stance_goal = 0.5
    b.touchdown = 0.0
    b.skeleton.reset_bone_poses()
    legs.reset_contacts()
    b._update_sensor()
    for i in 12:
        b.drive(DT, Vector3.ZERO, false)
        await get_tree().physics_frame

func tick(dir: Vector3 = Vector3.ZERO, sprint = false, turn = 0.0):
    driven_ticks += 1
    b.turn_input = turn
    b.drive(DT, b._move_vector(dir), sprint)
    await get_tree().physics_frame

func run(ticks, dir = Vector3.ZERO, fast = false, turn = 0.0):
    for i in ticks:
        await tick(dir, fast, turn)

func key(code, pressed = true):
    b.set_process_unhandled_key_input(true)
    var e = InputEventKey.new()
    e.physical_keycode = code
    e.keycode = code
    if code == KEY_CTRL:
        e.location = KEY_LOCATION_LEFT
    e.pressed = pressed
    Input.parse_input_event(e)
    Input.flush_buffered_events()
    b.set_process_unhandled_key_input(false)

func tap(code):
    key(code)
    key(code, false)

func click(button):
    b.set_process_input(true)
    var e = InputEventMouseButton.new()
    e.button_index = button
    e.pressed = true
    Input.parse_input_event(e)
    Input.flush_buffered_events()
    var off = e.duplicate()
    off.pressed = false
    Input.parse_input_event(off)
    Input.flush_buffered_events()
    b.set_process_input(false)

func drift_and_dash():
    await place(Vector3(115, 0, -3))
    tap(KEY_B)
    await run(62, Vector3.FORWARD, true)
    var entry = b.planar.length()
    key(KEY_CTRL)
    await tick()
    check("entry slip", b.is_drifting and b.planar.length()>entry*1.05, b.planar.length())
    var steps = 1
    for frame in 325:
        await tick()
        if not b.is_drifting:
            break
        steps += 1
        if steps == 60:
            check("glide", b.planar.length()>entry, b.planar.length())
    check("flat drift", steps >= 210 and steps <= 300, steps*DT)
    key(KEY_CTRL, false)
    await place(Vector3(115, 0, -3))
    await run(62, Vector3.FORWARD, true)
    key(KEY_CTRL)
    await run(10)
    var prior = b.planar.length()
    tap(KEY_SPACE)
    await tick()
    var fired_at := driven_ticks
    check("surge", b.planar.length()>prior+9 and b.planar.length() <= 29.01 and b.adhesion_active and b.dash_left>9.9, [b.planar, b.dash_left])
    await run(4)
    check("twin jets", fx.get_node("Thruster_L").emitting and fx.get_node("Thruster_R").emitting and fx.boost_left>0, fx.boost_left)
    await get_tree().process_frame
    check("visor pulse", b.optics.fov>82 and b.get_node("HUD/Visor").material.get_shader_parameter("dash_pulse")>.5, b.optics.fov)
    tap(KEY_SPACE)
    await run(8)
    check("cooldown block", fx.emissions.boost == 1 and b.dash_left<9.85 and b.adhesion_active, [b.dash_left, b.global_position])
    key(KEY_CTRL, false)
    tap(KEY_SPACE)
    await run(20)
    check("jump independent", not b.adhesion_active and b.velocity.y>0 and b.dash_left>9, [b.velocity, b.dash_left])
    await run(112)
    check("jump landing", b.adhesion_active and b.grounded_legs == 4, b.global_position)
    while b.dash_left>0.0 and driven_ticks-fired_at<610:
        await tick()
    var elapsed := driven_ticks-fired_at
    check("dash ready", elapsed == 600 and b.dash_left == 0.0, elapsed*DT)
    tap(KEY_B)

func pair_catches():
    for i in 4:
        await place(Vector3(115, 0, -22))
        var rot = Basis(Vector3.RIGHT if i<2 else Vector3.BACK, deg_to_rad([46, -46, 46, -46][i]))
        b.global_transform = Transform3D(rot, Vector3(115, 4, -22)-rot*Vector3(0, .94, 0))
        b.surface_normal = rot.y
        b.up_direction = rot.y
        b.adhesion_active = false
        b.boosted_flight = false
        b.velocity = Vector3.ZERO
        b.air_manual = 1.5
        b.last_pair = []
        legs.reset_contacts()
        var duration = 0
        for t in 92:
            await tick()
            if b.collapse.busy():
                break
            if not b.pair_catch.is_empty():
                duration += 1
        check("pair "+str(i), b.last_pair == [[2, 3], [0, 1], [0, 2], [1, 3]][i] and b.grounded_legs == 4 and not b.collapse.busy() and duration >= 11 and duration <= 18, [b.last_pair, duration, b.grounded_legs, b.global_position, b.global_basis.y])
        if b.collapse.busy():
            return

func ammunition():
    var r = b.get_node("RangeEffects")
    await place(Vector3(115, 0, -12))
    var at = b.global_position
    var initial = r.ammo
    click(MOUSE_BUTTON_LEFT)
    await tick()
    var kick = b.planar.z
    var rise = b.aim_pitch
    var punch = b.spring_rate.x
    var bloom = r.spread
    check("recoil", kick>6 and rise>.075 and r.ammo == initial-1, [kick, rise, punch, bloom])
    check("eject", r.cases.size() == 1 and r.cases[0].linear_velocity.z>3 and r.port.position.z>2.65, r.port.position)
    check("wisps", fx.pool.has("wisp") and fx.pool.wisp[0].lifetime >= 1.5, fx.pool.keys())
    await run(33)
    check("backslide and spread", b.global_position.z-at.z>.4 and r.spread>.015, [b.global_position, r.spread])
    await run(50)
    check("case bounce", r.cases[0].clanged, r.cases[0].global_position)
    await place(Vector3(115, 0, -12))
    tap(KEY_X)
    await run(46)
    check("pitons", b.anchor_locked, b.grounded_legs)
    var fixed = b.global_transform
    r.ammo = 1
    click(MOUSE_BUTTON_LEFT)
    await tick()
    var ratio = b.aim_pitch/rise
    check("anchor absorbs", absf(b.spring_rate.x/punch-.17)<.005 and ratio>.145 and ratio<.205 and b.planar.is_zero_approx() and r.spread<bloom*.21, [ratio, b.shake, r.spread])
    var dropped = r.get_node_or_null("EmptyMagazine")
    if not dropped:
        check("magazine ejection", false, r.ammo)
        return
    check("drop", r.ammo == 0 and not r.magazine.visible and b.collapse.magazine_shape.disabled and dropped is RigidBody3D and dropped.linear_velocity.y<0, [r.ammo, dropped])
    await run(42)
    check("clank and fixed", dropped.clanged and b.global_transform.is_equal_approx(fixed), [dropped.global_position, b.global_position])
    if not b.first_person:
        tap(KEY_B)
    await run(132)
    click(MOUSE_BUTTON_LEFT)
    await tick()
    check("no reload / dry", r.ammo == 0 and r.dry_left>0.0 and r.cases.size() == 2, [r.dry_left, r.ammo, r.cases.size()])
    tap(KEY_X)
    var pad = arena.get_node("AmmoResupplyStation")
    await place(pad.global_position)
    check("radar and service", b.get_node("HUD/Instruments").station == pad and r.resupply_left>0 and r.ammo == 0, r.resupply_left)
    await place(Vector3(0, 0, 15))
    check("abort on exit", r.ammo == 0 and r.resupply_left == 0 and not r.magazine.visible, r.resupply_left)
    await place(pad.global_position)
    await run(49)
    check("service in progress", r.ammo == 0 and not r.magazine.visible and r.resupply_left>0, r.resupply_left)
    await run(25)
    check("fresh magazine", r.ammo == r.max_ammo and r.magazine.visible and not b.collapse.magazine_shape.disabled and r.resupply_left == 0, r.ammo)
    tap(KEY_B)
    await run(500)
    check("debris timeout", not is_instance_valid(dropped) and not r.cases[1].visible and r.cases[1].freeze and r.cases[1].collision_layer == 0, r.cases[1].remaining)
    click(MOUSE_BUTTON_LEFT)
    await tick()
    check("shell reused", r.cases.size() == 2 and r.cases[0].visible and r.cases[0].remaining>11, r.cases.size())

func sound_bank():
    var bank = b.get_node("MechanicalAudio").SAMPLES
    var loops = ["servo", "winch", "slide_metal", "slide_sand", "hydraulics"]
    var bad = []
    for id in bank:
        var stream = bank[id]
        if not stream is AudioStreamOggVorbis or stream.get_length() <= 0 or stream.loop != (id in loops):
            bad.append(id)
    check("23 samples / five loops", bad.is_empty() and bank.size() == 23, bad)
