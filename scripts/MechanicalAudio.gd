extends Node3D
## Mono point sources. One-shots stay at the impact point, loops follow the rig.
const SAMPLES := {
    "step_steel": preload("res://audio/sfx/step_steel.ogg"),
    "step_sand": preload("res://audio/sfx/step_sand.ogg"),
    "blast": preload("res://audio/sfx/blast.ogg"),
    "impact": preload("res://audio/sfx/impact.ogg"),
    "recoil": preload("res://audio/sfx/recoil.ogg"),
    "armor": preload("res://audio/sfx/armor.ogg"),
    "lock": preload("res://audio/sfx/lock.ogg"),
    "boost": preload("res://audio/sfx/boost.ogg"),
    "dash": preload("res://audio/sfx/dash.ogg"),
    "launch": preload("res://audio/sfx/launch.ogg"),
    "dock": preload("res://audio/sfx/dock.ogg"),
    "embed": preload("res://audio/sfx/embed.ogg"),
    "servo": preload("res://audio/sfx/servo.ogg"),
    "winch": preload("res://audio/sfx/winch.ogg"),
    "slide_metal": preload("res://audio/sfx/slide_metal.ogg"),
    "slide_sand": preload("res://audio/sfx/slide_sand.ogg"),
    "hydraulics": preload("res://audio/sfx/hydraulics.ogg"),
    "casing": preload("res://audio/sfx/casing.ogg"),
    "mag_drop": preload("res://audio/sfx/mag_drop.ogg"),
    "dry": preload("res://audio/sfx/dry.ogg"),
    "resupply": preload("res://audio/sfx/resupply.ogg"),
    "kick": preload("res://audio/sfx/kick.ogg"),
    "optics": preload("res://audio/sfx/optics.ogg"),
}
@export_range(-35,0,1,"suffix:dB") var gain_db := -9.0
@onready var walker := get_parent() as CharacterBody3D
var voices: Array[AudioStreamPlayer3D] = []
var motors := {}
var last_tread := "metal"
var rng := RandomNumberGenerator.new()

func _player() -> AudioStreamPlayer3D:
    var player := AudioStreamPlayer3D.new()
    player.unit_size = 7.5
    player.max_db = gain_db
    player.max_distance = 145.0
    add_child(player)
    player.top_level = true
    return player

func strike(id: String,point: Vector3,level: float,pitch: float=1.0) -> void:
    var p: AudioStreamPlayer3D
    for voice in voices:
        if not voice.playing:
            p = voice
            break
    if not p:
        if voices.size()>=24:
            return
        p = _player()
        voices.append(p)
    p.stream = SAMPLES[id]
    p.pitch_scale = pitch*rng.randf_range(.94,1.06)
    p.volume_db = gain_db+level
    p.global_position = point
    p.play()

func _motor(id: String,point: Vector3,amount: float,pitch: float,dt: float) -> void:
    if amount==0.0 and not motors.has(id):
        return
    if not motors.has(id):
        var motor := _player()
        motor.stream = SAMPLES[id]
        motor.volume_db = -70
        motors[id] = motor
    var p: AudioStreamPlayer3D = motors[id]
    p.global_position = point
    p.pitch_scale = lerpf(p.pitch_scale,pitch,1.0-exp(-14.0*dt))
    var volume := lerpf(db_to_linear(p.volume_db),amount,1.0-exp(-18.0*dt))
    p.volume_db = linear_to_db(maxf(volume,.0001))
    if amount>0.0 and not p.playing:
        p.play()
    elif amount==0.0 and volume<.0005:
        p.stop()

func _physics_process(dt: float) -> void:
    var fall = walker.collapse
    var down: bool = fall.busy()
    var pos: Vector3 = fall.center_of_mass() if fall.down else walker.hull.global_position
    var rate := clampf(walker.planar.length()/walker.sprint_speed,0,1)
    var level := db_to_linear(gain_db)
    var powered: bool = walker.adhesion_active and not down
    var glide := rate*level if powered and walker.is_drifting else 0.0
    var walk := rate*level if powered and not walker.is_drifting else 0.0
    var reel: bool = walker.grapple.phase!=walker.grapple.Phase.STOWED
    var lifting: bool = fall.stage==fall.Stage.PUSH or fall.stage==fall.Stage.BRACE
    _motor("servo",pos,walk*.17,.78+rate*.57,dt)
    _motor("slide_metal",pos,glide*.48 if last_tread!="sand" else 0.0,.62+rate*.64,dt)
    _motor("slide_sand",pos,glide*.53 if last_tread=="sand" else 0.0,.70+rate*.43,dt)
    _motor("winch",pos,level*.27 if reel else 0.0,.87 if walker.grapple.pulling() else 1.24,dt)
    _motor("hydraulics",pos,level*.36 if lifting else 0.0,.74+minf(fall.avg_bone_speed,.95)*.4,dt)
